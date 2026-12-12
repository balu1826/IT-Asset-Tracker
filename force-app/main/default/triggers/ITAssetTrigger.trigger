trigger ITAssetTrigger on IT_Asset__c (before insert, before update, after insert) {
    new ITAssetTriggerHandler().run();
}
