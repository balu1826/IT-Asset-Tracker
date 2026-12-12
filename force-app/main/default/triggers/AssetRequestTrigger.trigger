trigger AssetRequestTrigger on Asset_Request__c (before insert) {
    new AssetRequestTriggerHandler().run();
}
