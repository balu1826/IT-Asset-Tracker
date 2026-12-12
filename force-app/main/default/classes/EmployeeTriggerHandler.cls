/**
 * Employee__c trigger logic.
 *  - A login can be linked to only one employee.
 *  - The linked user gets read access to their own employee record.
 *  - If the link changes, assets the employee holds are re-shared with the new user.
 */
public with sharing class EmployeeTriggerHandler extends TriggerHandler {
    public EmployeeTriggerHandler() {
        super('EmployeeTriggerHandler');
    }

    protected override void beforeInsert(List<SObject> newList) {
        checkUniqueUsers((List<Employee__c>) newList);
    }

    protected override void beforeUpdate(List<SObject> newList, Map<Id, SObject> oldMap) {
        List<Employee__c> changed = new List<Employee__c>();
        for (Employee__c employee : (List<Employee__c>) newList) {
            if (employee.User__c != ((Employee__c) oldMap.get(employee.Id)).User__c) {
                changed.add(employee);
            }
        }
        checkUniqueUsers(changed);
    }

    protected override void afterInsert(List<SObject> newList) {
        Map<Id, Id> userByEmployee = new Map<Id, Id>();
        for (Employee__c employee : (List<Employee__c>) newList) {
            if (employee.User__c != null) {
                userByEmployee.put(employee.Id, employee.User__c);
            }
        }
        AssetSharingService.shareEmployees(userByEmployee);
    }

    protected override void afterUpdate(List<SObject> newList, Map<Id, SObject> oldMap) {
        Map<Id, Id> userByEmployee = new Map<Id, Id>();
        Set<Id> relinked = new Set<Id>();
        for (Employee__c employee : (List<Employee__c>) newList) {
            if (employee.User__c != ((Employee__c) oldMap.get(employee.Id)).User__c) {
                relinked.add(employee.Id);
                if (employee.User__c != null) {
                    userByEmployee.put(employee.Id, employee.User__c);
                }
            }
        }
        if (relinked.isEmpty()) {
            return;
        }
        AssetSharingService.unshareEmployees(relinked);
        AssetSharingService.shareEmployees(userByEmployee);

        Map<Id, Id> userByAsset = new Map<Id, Id>();
        Set<Id> heldAssets = new Set<Id>();
        for (IT_Asset__c asset : AssetSelector.assetsHeldBy(relinked)) {
            heldAssets.add(asset.Id);
            Id userId = userByEmployee.get(asset.Current_Assignee__c);
            if (userId != null) {
                userByAsset.put(asset.Id, userId);
            }
        }
        AssetSharingService.unshareAssets(heldAssets);
        AssetSharingService.shareAssets(userByAsset);
    }

    private static void checkUniqueUsers(List<Employee__c> employees) {
        Map<Id, Employee__c> byUser = new Map<Id, Employee__c>();
        Set<Id> ownIds = new Set<Id>();
        for (Employee__c employee : employees) {
            if (employee.Id != null) {
                ownIds.add(employee.Id);
            }
            if (employee.User__c == null) {
                continue;
            }
            if (byUser.containsKey(employee.User__c)) {
                employee.User__c.addError('This login is linked to another employee in the same save.');
            } else {
                byUser.put(employee.User__c, employee);
            }
        }
        if (byUser.isEmpty()) {
            return;
        }
        for (Employee__c existing : AssetSelector.employeesLinkedTo(byUser.keySet())) {
            if (!ownIds.contains(existing.Id)) {
                byUser.get(existing.User__c).User__c.addError('This login is already linked to ' + existing.Name + '.');
            }
        }
    }
}
