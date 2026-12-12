/**
 * Backs the heldAssets component.
 *  - On the home page it lists the running user's own assets ("My assets").
 *  - On an Employee record page it lists what that employee holds (IT staff only).
 * Employees can also report a fault on an asset they hold.
 */
public with sharing class HeldAssetsController {
    public class HeldAsset {
        @AuraEnabled
        public Id assetId;
        @AuraEnabled
        public String assetTag;
        @AuraEnabled
        public String category;
        @AuraEnabled
        public String model;
        @AuraEnabled
        public String condition;
        @AuraEnabled
        public String warrantyStatus;
        @AuraEnabled
        public Date assignedDate;
        @AuraEnabled
        public Date expectedReturnDate;
        @AuraEnabled
        public Boolean overdue = false;
    }

    @AuraEnabled(cacheable=true)
    public static List<HeldAsset> getHeldAssets(Id employeeId) {
        Id holderId = employeeId;
        if (holderId == null) {
            Employee__c me = AssetSelector.currentEmployee();
            if (me == null) {
                return new List<HeldAsset>();
            }
            holderId = me.Id;
        } else if (!FeatureManagement.checkPermission(AssetLifecycleService.PERM_MANAGE)) {
            Employee__c me = AssetSelector.currentEmployee();
            if (me == null || me.Id != employeeId) {
                throw auraError('You can only see your own assets.');
            }
        }

        // Dates come from the open assignments. Employees have no access to the assignment
        // object, so this one query runs in system mode, limited to this holder's open rows.
        Map<Id, Asset_Assignment__c> assignmentByAsset = new Map<Id, Asset_Assignment__c>();
        for (Asset_Assignment__c assignment : [
            SELECT Asset__c, Assigned_Date__c, Expected_Return_Date__c
            FROM Asset_Assignment__c
            WHERE Employee__c = :holderId AND Returned_Date__c = NULL
            WITH SYSTEM_MODE
        ]) {
            assignmentByAsset.put(assignment.Asset__c, assignment);
        }

        List<HeldAsset> result = new List<HeldAsset>();
        for (IT_Asset__c asset : [
            SELECT Id, Name, Category__c, Manufacturer__c, Model__c, Condition__c, Warranty_Status__c
            FROM IT_Asset__c
            WHERE Current_Assignee__c = :holderId
            WITH USER_MODE
            ORDER BY Name
        ]) {
            HeldAsset held = new HeldAsset();
            held.assetId = asset.Id;
            held.assetTag = asset.Name;
            held.category = asset.Category__c;
            held.model = ((asset.Manufacturer__c == null ? '' : asset.Manufacturer__c) + ' ' + (asset.Model__c == null ? '' : asset.Model__c)).trim();
            held.condition = asset.Condition__c;
            held.warrantyStatus = asset.Warranty_Status__c;
            Asset_Assignment__c assignment = assignmentByAsset.get(asset.Id);
            if (assignment != null) {
                held.assignedDate = assignment.Assigned_Date__c;
                held.expectedReturnDate = assignment.Expected_Return_Date__c;
                held.overdue = assignment.Expected_Return_Date__c != null && assignment.Expected_Return_Date__c < Date.today();
            }
            result.add(held);
        }
        return result;
    }

    @AuraEnabled
    public static void reportIssue(Id assetId, String issue) {
        if (String.isBlank(issue)) {
            throw auraError('Describe the problem before sending.');
        }
        try {
            insert as user new Maintenance_Record__c(
                Asset__c = assetId,
                Issue__c = issue.trim(),
                Type__c = 'Repair',
                Status__c = 'Open',
                Opened_Date__c = Date.today()
            );
        } catch (DmlException e) {
            throw auraError(e.getDmlMessage(0));
        } catch (System.SecurityException e) {
            throw auraError('You can only report a problem with an asset you hold.');
        }
    }

    private static AuraHandledException auraError(String message) {
        AuraHandledException e = new AuraHandledException(message);
        e.setMessage(message);
        return e;
    }
}
