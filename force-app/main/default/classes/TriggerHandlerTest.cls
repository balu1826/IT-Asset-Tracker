@IsTest
private class TriggerHandlerTest {
    private class RecordingHandler extends TriggerHandler {
        public List<String> calls = new List<String>();
        public RecordingHandler() {
            super('RecordingHandler');
        }
        protected override void beforeInsert(List<SObject> newList) {
            calls.add('beforeInsert');
        }
        protected override void beforeUpdate(List<SObject> newList, Map<Id, SObject> oldMap) {
            calls.add('beforeUpdate');
        }
        protected override void beforeDelete(Map<Id, SObject> oldMap) {
            calls.add('beforeDelete');
        }
        protected override void afterInsert(List<SObject> newList) {
            calls.add('afterInsert');
        }
        protected override void afterUpdate(List<SObject> newList, Map<Id, SObject> oldMap) {
            calls.add('afterUpdate');
        }
        protected override void afterDelete(Map<Id, SObject> oldMap) {
            calls.add('afterDelete');
        }
        protected override void afterUndelete(List<SObject> newList) {
            calls.add('afterUndelete');
        }
    }

    @IsTest
    static void routesEachContextToItsMethod() {
        RecordingHandler handler = new RecordingHandler();
        for (System.TriggerOperation operation : System.TriggerOperation.values()) {
            handler.context = operation;
            handler.run();
        }
        Assert.areEqual(7, handler.calls.size());
    }

    @IsTest
    static void doesNothingOutsideATrigger() {
        RecordingHandler handler = new RecordingHandler();
        handler.run();
        Assert.areEqual(0, handler.calls.size());
    }

    @IsTest
    static void bypassedHandlerDoesNotRun() {
        RecordingHandler handler = new RecordingHandler();
        handler.context = System.TriggerOperation.BEFORE_INSERT;
        TriggerHandler.bypass('RecordingHandler');
        handler.run();
        Assert.isTrue(TriggerHandler.isBypassed('RecordingHandler'));
        Assert.areEqual(0, handler.calls.size());

        TriggerHandler.clearBypass('RecordingHandler');
        handler.run();
        Assert.areEqual(1, handler.calls.size());
    }

    @IsTest
    static void bypassAllowsBulkDataLoads() {
        TriggerHandler.bypass('ITAssetTriggerHandler');
        IT_Asset__c asset = TestDataFactory.newAssets(1, AssetLifecycleService.STATUS_RETIRED)[0];
        insert asset;
        Assert.areEqual(0, [SELECT COUNT() FROM Asset_History__c WHERE Asset__c = :asset.Id]);
    }
}
