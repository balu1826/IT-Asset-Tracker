/**
 * The only way an asset's status changes.
 *
 * Every action is checked against the Asset_Transition__mdt rules, runs in bulk
 * (one query per object and one DML per object for the whole list), locks the
 * assets it changes, and writes one Asset_History__c row per change.
 * All requests in a call succeed together or fail together.
 */
public with sharing class AssetLifecycleService {
    public static final String STATUS_IN_PROCUREMENT = 'In Procurement';
    public static final String STATUS_AVAILABLE = 'Available';
    public static final String STATUS_ASSIGNED = 'Assigned';
    public static final String STATUS_IN_REPAIR = 'In Repair';
    public static final String STATUS_LOST = 'Lost';
    public static final String STATUS_RETIRED = 'Retired';
    public static final String STATUS_DISPOSED = 'Disposed';

    public static final String PERM_MANAGE = 'ITAT_Manage_Assets';
    public static final String PERM_DISPOSE = 'ITAT_Dispose_Assets';

    public enum Action {
        RECEIVE,
        ASSIGN,
        RETURN_ASSET,
        REPAIR,
        COMPLETE_REPAIR,
        REPORT_LOST,
        MARK_FOUND,
        RETIRE,
        DISPOSE
    }

    /** The Action__c value each action has in Asset_Transition__mdt. */
    public static final Map<Action, String> ACTION_LABELS = new Map<Action, String>{
        Action.RECEIVE => 'Receive',
        Action.ASSIGN => 'Assign',
        Action.RETURN_ASSET => 'Return',
        Action.REPAIR => 'Repair',
        Action.COMPLETE_REPAIR => 'Complete Repair',
        Action.REPORT_LOST => 'Report Lost',
        Action.MARK_FOUND => 'Mark Found',
        Action.RETIRE => 'Retire',
        Action.DISPOSE => 'Dispose'
    };

    /** One action on one asset. Only the fields the action needs are read. */
    public class LifecycleRequest {
        public Id assetId;
        public Action action;
        public Id employeeId; // ASSIGN
        public Date expectedReturnDate; // ASSIGN
        public Id requestId; // ASSIGN, optional: the approved request this fulfils
        public String condition; // optional: the asset's condition after the action
        public String note; // issue, return notes, where it was found...
        public Id vendorId; // REPAIR, optional
        public Decimal cost; // COMPLETE_REPAIR, optional
        public String disposalMethod; // DISPOSE

        public LifecycleRequest(Id assetId, Action action) {
            this.assetId = assetId;
            this.action = action;
        }
    }

    private static Integer runningDepth = 0;

    /** True while this service is changing assets; the asset trigger uses it to allow status changes. */
    public static Boolean isRunning() {
        return runningDepth > 0;
    }

    /** Allowed moves, keyed by "From Status|Action". */
    private static Map<String, Asset_Transition__mdt> transitionsCache;

    private static Map<String, Asset_Transition__mdt> transitions() {
        if (transitionsCache == null) {
            transitionsCache = new Map<String, Asset_Transition__mdt>();
            for (Asset_Transition__mdt rule : Asset_Transition__mdt.getAll().values()) {
                transitionsCache.put(ruleKey(rule.From_Status__c, rule.Action__c), rule);
            }
        }
        return transitionsCache;
    }

    private static String ruleKey(String fromStatus, String actionLabel) {
        return fromStatus + '|' + actionLabel;
    }

    /** The actions the running user may take on an asset in this status, for the UI. */
    public static List<String> availableActions(String currentStatus) {
        List<String> result = new List<String>();
        if (!FeatureManagement.checkPermission(PERM_MANAGE)) {
            return result;
        }
        Boolean canDispose = FeatureManagement.checkPermission(PERM_DISPOSE);
        for (Action candidate : Action.values()) {
            Asset_Transition__mdt rule = transitions().get(ruleKey(currentStatus, ACTION_LABELS.get(candidate)));
            if (rule != null && (!rule.System_Admin_Only__c || canDispose)) {
                result.add(candidate.name());
            }
        }
        return result;
    }

    /** Convenience wrapper for a single action. */
    public static IT_Asset__c execute(LifecycleRequest request) {
        return execute(new List<LifecycleRequest>{ request })[0];
    }

    public static List<IT_Asset__c> execute(List<LifecycleRequest> requests) {
        if (requests == null || requests.isEmpty()) {
            return new List<IT_Asset__c>();
        }
        if (!FeatureManagement.checkPermission(PERM_MANAGE)) {
            throw new AssetLifecycleException('You do not have permission to change asset status.');
        }
        Set<Id> assetIds = new Set<Id>();
        for (LifecycleRequest request : requests) {
            if (request == null || request.assetId == null || request.action == null) {
                throw new AssetLifecycleException('Each lifecycle action needs an asset and an action.');
            }
            if (!assetIds.add(request.assetId)) {
                throw new AssetLifecycleException('An asset can only appear once in a single lifecycle call.');
            }
        }

        Savepoint savepoint = Database.setSavepoint();
        runningDepth++;
        try {
            return apply(requests, assetIds);
        } catch (DmlException e) {
            Database.rollback(savepoint);
            throw new AssetLifecycleException(friendlyMessage(e));
        } catch (Exception e) {
            Database.rollback(savepoint);
            throw e;
        } finally {
            runningDepth--;
        }
    }

    private static List<IT_Asset__c> apply(List<LifecycleRequest> requests, Set<Id> assetIds) {
        // ---- read everything once ----
        Map<Id, IT_Asset__c> assets = AssetSelector.lockAssets(assetIds);
        Map<Id, Asset_Assignment__c> activeAssignments = AssetSelector.activeAssignmentsByAsset(assetIds);
        Map<Id, List<Maintenance_Record__c>> openMaintenance = AssetSelector.openMaintenanceByAsset(assetIds);
        Set<Id> employeeIds = new Set<Id>();
        Set<Id> requestIds = new Set<Id>();
        for (LifecycleRequest request : requests) {
            if (request.employeeId != null) {
                employeeIds.add(request.employeeId);
            }
            if (request.requestId != null) {
                requestIds.add(request.requestId);
            }
        }
        Map<Id, Employee__c> employees = AssetSelector.employeesById(employeeIds);
        Map<Id, Asset_Request__c> assetRequests = AssetSelector.requestsById(requestIds);
        Boolean canDispose = FeatureManagement.checkPermission(PERM_DISPOSE);
        Date today = Date.today();

        // ---- work out every change in memory ----
        List<IT_Asset__c> assetUpdates = new List<IT_Asset__c>();
        List<Asset_Assignment__c> closedAssignments = new List<Asset_Assignment__c>();
        Map<Id, Asset_Assignment__c> newAssignmentsByAsset = new Map<Id, Asset_Assignment__c>();
        List<Maintenance_Record__c> newMaintenance = new List<Maintenance_Record__c>();
        List<Maintenance_Record__c> updatedMaintenance = new List<Maintenance_Record__c>();
        List<Asset_Request__c> fulfilledRequests = new List<Asset_Request__c>();
        List<Asset_History__c> history = new List<Asset_History__c>();
        Map<Id, Id> shareAssetWithUser = new Map<Id, Id>();
        Set<Id> unshareAssets = new Set<Id>();

        for (LifecycleRequest request : requests) {
            IT_Asset__c asset = assets.get(request.assetId);
            if (asset == null) {
                throw new AssetLifecycleException('Asset not found, or you do not have access to it.');
            }
            String actionLabel = ACTION_LABELS.get(request.action);
            Asset_Transition__mdt rule = transitions().get(ruleKey(asset.Status__c, actionLabel));
            if (rule == null) {
                throw new AssetLifecycleException(
                    'You can\'t ' + actionLabel.toLowerCase() + ' ' + asset.Name + ' while it is ' + asset.Status__c + '.'
                );
            }
            if (rule.System_Admin_Only__c && !canDispose) {
                throw new AssetLifecycleException('Only a System Admin can ' + actionLabel.toLowerCase() + ' assets.');
            }

            IT_Asset__c assetUpdate = new IT_Asset__c(Id = asset.Id, Status__c = rule.To_Status__c);
            if (String.isNotBlank(request.condition)) {
                assetUpdate.Condition__c = request.condition;
            }
            Asset_History__c historyRow = AssetHistoryWriter.row(
                asset.Id,
                asset.Status__c,
                rule.To_Status__c,
                actionLabel,
                request.note
            );

            // Leaving Assigned (return, repair, lost) closes the current assignment.
            Asset_Assignment__c active = activeAssignments.get(asset.Id);
            if (asset.Status__c == STATUS_ASSIGNED && active != null) {
                closedAssignments.add(
                    new Asset_Assignment__c(
                        Id = active.Id,
                        Returned_Date__c = today,
                        Condition_On_Return__c = request.condition,
                        Return_Notes__c = request.note
                    )
                );
                assetUpdate.Current_Assignee__c = null;
                unshareAssets.add(asset.Id);
                historyRow.Employee__c = active.Employee__c;
                historyRow.Assignment__c = active.Id;
            }

            switch on request.action {
                when ASSIGN {
                    Employee__c employee = employees.get(request.employeeId);
                    if (employee == null) {
                        throw new AssetLifecycleException('Choose an employee to assign ' + asset.Name + ' to.');
                    }
                    if (!employee.Active__c) {
                        throw new AssetLifecycleException(employee.Name + ' is not an active employee.');
                    }
                    newAssignmentsByAsset.put(
                        asset.Id,
                        new Asset_Assignment__c(
                            Asset__c = asset.Id,
                            Employee__c = employee.Id,
                            Assigned_Date__c = today,
                            Expected_Return_Date__c = request.expectedReturnDate,
                            Asset_Request__c = request.requestId
                        )
                    );
                    assetUpdate.Current_Assignee__c = employee.Id;
                    historyRow.Employee__c = employee.Id;
                    if (employee.User__c != null) {
                        shareAssetWithUser.put(asset.Id, employee.User__c);
                    }
                    if (request.requestId != null) {
                        fulfilledRequests.add(fulfil(assetRequests.get(request.requestId), employee, asset));
                    }
                }
                when REPAIR {
                    List<Maintenance_Record__c> open = openMaintenance.get(asset.Id);
                    if (open == null) {
                        newMaintenance.add(
                            new Maintenance_Record__c(
                                Asset__c = asset.Id,
                                Type__c = 'Repair',
                                Status__c = 'In Progress',
                                Opened_Date__c = today,
                                Issue__c = request.note,
                                Vendor__c = request.vendorId
                            )
                        );
                    } else {
                        // An employee already reported the fault: pick up that record.
                        for (Maintenance_Record__c record : open) {
                            updatedMaintenance.add(
                                new Maintenance_Record__c(
                                    Id = record.Id,
                                    Status__c = 'In Progress',
                                    Vendor__c = request.vendorId != null ? request.vendorId : record.Vendor__c
                                )
                            );
                        }
                    }
                }
                when COMPLETE_REPAIR, RETIRE {
                    List<Maintenance_Record__c> open = openMaintenance.get(asset.Id);
                    if (open != null) {
                        Boolean first = true;
                        for (Maintenance_Record__c record : open) {
                            updatedMaintenance.add(
                                new Maintenance_Record__c(
                                    Id = record.Id,
                                    Status__c = 'Completed',
                                    Closed_Date__c = today,
                                    Cost__c = first && request.cost != null ? request.cost : record.Cost__c,
                                    Resolution__c = request.action == Action.RETIRE ? 'Asset retired.' : request.note
                                )
                            );
                            first = false;
                        }
                    }
                    if (request.action == Action.RETIRE) {
                        assetUpdate.Retired_Date__c = today;
                    }
                }
                when MARK_FOUND {
                    if (String.isBlank(request.note)) {
                        throw new AssetLifecycleException('Add a note saying where ' + asset.Name + ' was found.');
                    }
                }
                when DISPOSE {
                    if (String.isBlank(request.disposalMethod)) {
                        throw new AssetLifecycleException('Choose how ' + asset.Name + ' was disposed of.');
                    }
                    assetUpdate.Disposal_Method__c = request.disposalMethod;
                    assetUpdate.Disposal_Date__c = today;
                }
                when else {
                    // RECEIVE, RETURN_ASSET and REPORT_LOST need nothing beyond the status change.
                }
            }
            assetUpdates.add(assetUpdate);
            history.add(historyRow);
        }

        // ---- write: one DML per object, as the running user ----
        // Close old assignments first so the unique Active_Key__c is free for new ones.
        update as user closedAssignments;
        update as user assetUpdates;
        insert as user newAssignmentsByAsset.values();
        insert as user newMaintenance;
        update as user updatedMaintenance;
        update as user fulfilledRequests;

        for (Asset_History__c row : history) {
            Asset_Assignment__c created = newAssignmentsByAsset.get(row.Asset__c);
            if (created != null) {
                row.Assignment__c = created.Id;
            }
        }
        AssetHistoryWriter.write(history);
        AssetSharingService.unshareAssets(unshareAssets);
        AssetSharingService.shareAssets(shareAssetWithUser);
        return assetUpdates;
    }

    private static Asset_Request__c fulfil(Asset_Request__c request, Employee__c employee, IT_Asset__c asset) {
        if (request == null) {
            throw new AssetLifecycleException('The asset request was not found.');
        }
        if (request.Status__c != 'Approved') {
            throw new AssetLifecycleException(request.Name + ' must be approved before it can be fulfilled.');
        }
        if (request.Employee__c != employee.Id) {
            throw new AssetLifecycleException(request.Name + ' is for a different employee.');
        }
        return new Asset_Request__c(Id = request.Id, Status__c = 'Fulfilled', Fulfilled_Asset__c = asset.Id);
    }

    private static String friendlyMessage(DmlException e) {
        if (e.getDmlType(0) == StatusCode.DUPLICATE_VALUE) {
            return 'Someone else just assigned this asset. Refresh the page and try again.';
        }
        return e.getDmlMessage(0);
    }
}
