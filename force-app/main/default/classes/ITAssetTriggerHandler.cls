/**
 * IT_Asset__c trigger logic.
 *  - New assets start as In Procurement or Available, unassigned.
 *  - Status and assignee change only through AssetLifecycleService.
 *  - Every new asset gets a "Created" history row.
 */
public with sharing class ITAssetTriggerHandler extends TriggerHandler {
    public ITAssetTriggerHandler() {
        super('ITAssetTriggerHandler');
    }

    protected override void beforeInsert(List<SObject> newList) {
        for (IT_Asset__c asset : (List<IT_Asset__c>) newList) {
            if (String.isBlank(asset.Status__c)) {
                asset.Status__c = AssetLifecycleService.STATUS_IN_PROCUREMENT;
            }
            if (
                asset.Status__c != AssetLifecycleService.STATUS_IN_PROCUREMENT &&
                asset.Status__c != AssetLifecycleService.STATUS_AVAILABLE
            ) {
                asset.Status__c.addError('A new asset must start as In Procurement or Available.');
            }
            if (asset.Current_Assignee__c != null) {
                asset.Current_Assignee__c.addError('Create the asset first, then use the Assign action.');
            }
        }
    }

    protected override void beforeUpdate(List<SObject> newList, Map<Id, SObject> oldMap) {
        if (AssetLifecycleService.isRunning()) {
            return;
        }
        for (IT_Asset__c asset : (List<IT_Asset__c>) newList) {
            IT_Asset__c old = (IT_Asset__c) oldMap.get(asset.Id);
            if (asset.Status__c != old.Status__c) {
                asset.Status__c.addError('Change the status with the lifecycle actions on the asset page.');
            }
            if (asset.Current_Assignee__c != old.Current_Assignee__c) {
                asset.Current_Assignee__c.addError('Use the Assign and Return actions to change who holds the asset.');
            }
        }
    }

    protected override void afterInsert(List<SObject> newList) {
        List<Asset_History__c> rows = new List<Asset_History__c>();
        for (IT_Asset__c asset : (List<IT_Asset__c>) newList) {
            rows.add(AssetHistoryWriter.row(asset.Id, null, asset.Status__c, 'Created', null));
        }
        AssetHistoryWriter.write(rows);
    }
}
