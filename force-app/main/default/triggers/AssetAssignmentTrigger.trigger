trigger AssetAssignmentTrigger on Asset_Assignment__c (before insert, before update) {
    new AssetAssignmentTriggerHandler().run();
}
