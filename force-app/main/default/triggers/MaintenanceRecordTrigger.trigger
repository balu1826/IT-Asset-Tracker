trigger MaintenanceRecordTrigger on Maintenance_Record__c (before insert, after insert) {
    new MaintenanceRecordTriggerHandler().run();
}
