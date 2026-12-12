/**
 * Maintenance_Record__c trigger logic.
 *  - Opened Date defaults to today.
 *  - When an employee reports a fault, it is always an Open repair with no cost or
 *    vendor; IT fills those in.
 *  - A reported fault shows up in the asset's history.
 */
public with sharing class MaintenanceRecordTriggerHandler extends TriggerHandler {
    public MaintenanceRecordTriggerHandler() {
        super('MaintenanceRecordTriggerHandler');
    }

    protected override void beforeInsert(List<SObject> newList) {
        Boolean isItStaff = FeatureManagement.checkPermission(AssetLifecycleService.PERM_MANAGE);
        for (Maintenance_Record__c record : (List<Maintenance_Record__c>) newList) {
            if (record.Opened_Date__c == null) {
                record.Opened_Date__c = Date.today();
            }
            if (!isItStaff) {
                record.Type__c = 'Repair';
                record.Status__c = 'Open';
                record.Opened_Date__c = Date.today();
                record.Closed_Date__c = null;
                record.Cost__c = null;
                record.Vendor__c = null;
                record.Resolution__c = null;
            }
        }
    }

    protected override void afterInsert(List<SObject> newList) {
        if (AssetLifecycleService.isRunning()) {
            return; // the lifecycle service writes its own history row
        }
        List<Asset_History__c> rows = new List<Asset_History__c>();
        for (Maintenance_Record__c record : (List<Maintenance_Record__c>) newList) {
            rows.add(AssetHistoryWriter.row(record.Asset__c, null, null, 'Issue Reported', record.Issue__c));
        }
        AssetHistoryWriter.write(rows);
    }
}
