/**
 * Asset_Assignment__c trigger logic.
 *  - Assignments are created and closed only by AssetLifecycleService.
 *  - Active_Key__c holds the asset Id while the assignment is open. It is a unique
 *    field, so the database itself rejects a second open assignment for an asset.
 */
public with sharing class AssetAssignmentTriggerHandler extends TriggerHandler {
    public AssetAssignmentTriggerHandler() {
        super('AssetAssignmentTriggerHandler');
    }

    protected override void beforeInsert(List<SObject> newList) {
        for (Asset_Assignment__c assignment : (List<Asset_Assignment__c>) newList) {
            if (!AssetLifecycleService.isRunning()) {
                assignment.addError('Use the Assign action on the asset to create an assignment.');
            }
            setActiveKey(assignment);
        }
    }

    protected override void beforeUpdate(List<SObject> newList, Map<Id, SObject> oldMap) {
        for (Asset_Assignment__c assignment : (List<Asset_Assignment__c>) newList) {
            Asset_Assignment__c old = (Asset_Assignment__c) oldMap.get(assignment.Id);
            Boolean lifecycleFieldChanged =
                assignment.Returned_Date__c != old.Returned_Date__c ||
                assignment.Employee__c != old.Employee__c;
            if (lifecycleFieldChanged && !AssetLifecycleService.isRunning()) {
                assignment.addError('Use the Return action on the asset to close an assignment.');
            }
            setActiveKey(assignment);
        }
    }

    private static void setActiveKey(Asset_Assignment__c assignment) {
        assignment.Active_Key__c = assignment.Returned_Date__c == null ? String.valueOf(assignment.Asset__c) : null;
    }
}
