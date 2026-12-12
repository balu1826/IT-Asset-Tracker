@IsTest
private class ITAssetJobsTest {
    @TestSetup
    static void setup() {
        TestDataFactory.createRoleUsers();
        System.runAs(TestDataFactory.itAdmin()) {
            insert TestDataFactory.newEmployee('Riya Sharma', TestDataFactory.employeeUser().Id);
            List<IT_Asset__c> assets = TestDataFactory.newAssets(3, AssetLifecycleService.STATUS_AVAILABLE);
            assets[0].Warranty_End_Date__c = Date.today().addDays(WarrantyExpiryBatch.DAYS_AHEAD);
            assets[1].Warranty_End_Date__c = Date.today().addDays(WarrantyExpiryBatch.DAYS_AHEAD + 1);
            insert assets;
        }
    }

    @IsTest
    static void warrantyBatchRemindsOncePerAsset() {
        System.runAs(TestDataFactory.itAdmin()) {
            Test.startTest();
            Database.executeBatch(new WarrantyExpiryBatch());
            Test.stopTest();
        }
        List<Task> tasks = [SELECT Subject, OwnerId FROM Task];
        Assert.areEqual(1, tasks.size(), 'Only the asset ending in exactly 30 days');
        Assert.isTrue(tasks[0].Subject.startsWith('Warranty ends in 30 days'));
        Assert.areEqual(TestDataFactory.itAdmin().Id, tasks[0].OwnerId, 'Task goes to the asset owner');
    }

    @IsTest
    static void overdueBatchRemindsOnTheRightDays() {
        Assert.isFalse(OverdueReturnBatch.isReminderDay(Date.today(), Date.today()), 'Not overdue yet');
        Assert.isTrue(OverdueReturnBatch.isReminderDay(Date.today().addDays(-1), Date.today()), 'Day 1');
        Assert.isFalse(OverdueReturnBatch.isReminderDay(Date.today().addDays(-2), Date.today()), 'Day 2');
        Assert.isTrue(OverdueReturnBatch.isReminderDay(Date.today().addDays(-8), Date.today()), 'Day 8');
    }

    @IsTest
    static void overdueBatchCreatesTaskForLateReturn() {
        System.runAs(TestDataFactory.itAdmin()) {
            Id assetId = [SELECT Id FROM IT_Asset__c ORDER BY Name LIMIT 1].Id;
            AssetLifecycleService.LifecycleRequest request = TestDataFactory.assignRequest(
                assetId,
                [SELECT Id FROM Employee__c LIMIT 1].Id
            );
            AssetLifecycleService.execute(request);
            TestDataFactory.makeOverdue(assetId, 1);

            Test.startTest();
            Database.executeBatch(new OverdueReturnBatch());
            Test.stopTest();
        }
        List<Task> tasks = [SELECT Subject, Priority FROM Task WHERE Subject LIKE 'Overdue return%'];
        Assert.areEqual(1, tasks.size());
        Assert.areEqual('High', tasks[0].Priority);
    }

    @IsTest
    static void schedulerRunsBothBatchesAndSchedulesOnce() {
        Test.startTest();
        Id first = ITAssetDailyJobs.scheduleDaily();
        Id second = ITAssetDailyJobs.scheduleDaily();
        new ITAssetDailyJobs().execute(null);
        Test.stopTest();
        Assert.areEqual(first, second, 'Scheduling twice keeps one job');
        Assert.areEqual(
            1,
            [SELECT COUNT() FROM CronTrigger WHERE CronJobDetail.Name = :ITAssetDailyJobs.JOB_NAME]
        );
    }
}
