/**
 * Tests for the Flow-facing pieces: the invocable action, the request decision
 * rules and the record-triggered notification flows.
 */
@IsTest
private class AssetFlowsTest {
    @TestSetup
    static void setup() {
        TestDataFactory.createRoleUsers();
        System.runAs(TestDataFactory.itAdmin()) {
            insert TestDataFactory.newEmployee('Riya Sharma', TestDataFactory.employeeUser().Id);
            insert TestDataFactory.newAssets(1, AssetLifecycleService.STATUS_AVAILABLE);
        }
    }

    private static Id assetId() {
        return [SELECT Id FROM IT_Asset__c LIMIT 1].Id;
    }

    private static AssetLifecycleInvocable.Request invocableRequest(String action) {
        AssetLifecycleInvocable.Request request = new AssetLifecycleInvocable.Request();
        request.assetId = assetId();
        request.action = action;
        return request;
    }

    @IsTest
    static void invocableAssignsAndReturns() {
        System.runAs(TestDataFactory.itAdmin()) {
            AssetLifecycleInvocable.Request assign = invocableRequest('ASSIGN');
            assign.employeeId = [SELECT Id FROM Employee__c LIMIT 1].Id;
            assign.expectedReturnDate = Date.today().addDays(90);

            Test.startTest();
            List<AssetLifecycleInvocable.Result> results = AssetLifecycleInvocable.run(
                new List<AssetLifecycleInvocable.Request>{ assign }
            );
            Test.stopTest();
            Assert.isTrue(results[0].success, results[0].message);

            AssetLifecycleInvocable.Request giveBack = invocableRequest('RETURN_ASSET');
            giveBack.condition = 'Fair';
            giveBack.note = 'Scratched lid';
            Assert.isTrue(AssetLifecycleInvocable.run(new List<AssetLifecycleInvocable.Request>{ giveBack })[0].success);
        }
        Assert.areEqual('Available', [SELECT Status__c FROM IT_Asset__c WHERE Id = :assetId()].Status__c);
    }

    @IsTest
    static void invocableReportsWhyAnActionFailed() {
        System.runAs(TestDataFactory.itAdmin()) {
            List<AssetLifecycleInvocable.Result> results = AssetLifecycleInvocable.run(
                new List<AssetLifecycleInvocable.Request>{ invocableRequest('RETURN_ASSET') }
            );
            Assert.isFalse(results[0].success);
            Assert.isTrue(results[0].message.contains('while it is Available'), results[0].message);

            results = AssetLifecycleInvocable.run(new List<AssetLifecycleInvocable.Request>{ invocableRequest('JUMP') });
            Assert.isFalse(results[0].success);
            Assert.isTrue(results[0].message.contains('Unknown action'));
        }
    }

    @IsTest
    static void onlySystemAdminCanApproveOrReject() {
        Asset_Request__c request = new Asset_Request__c(Category_Needed__c = 'Laptop', Justification__c = 'New joiner');
        System.runAs(TestDataFactory.employeeUser()) {
            insert request;
        }
        System.runAs(TestDataFactory.itAdmin()) {
            try {
                update new Asset_Request__c(Id = request.Id, Status__c = 'Approved');
                Assert.fail('IT Admins cannot approve');
            } catch (DmlException e) {
                Assert.isTrue(e.getMessage().contains('Only a System Admin'));
            }
        }
        System.runAs(TestDataFactory.sysAdmin()) {
            Test.startTest();
            update new Asset_Request__c(Id = request.Id, Status__c = 'Rejected', Decision_Notes__c = 'Use a spare');
            Test.stopTest();
        }
        Assert.areEqual('Rejected', [SELECT Status__c FROM Asset_Request__c WHERE Id = :request.Id].Status__c);
    }

    @IsTest
    static void assignmentStillSucceedsWhateverHappensToTheEmail() {
        // The Notify Employee flow sends an email after each assignment. Its fault path
        // swallows email errors so an org with email turned off can still assign assets.
        System.runAs(TestDataFactory.itAdmin()) {
            AssetLifecycleService.execute(
                TestDataFactory.assignRequest(assetId(), [SELECT Id FROM Employee__c LIMIT 1].Id)
            );
        }
        Assert.areEqual('Assigned', [SELECT Status__c FROM IT_Asset__c WHERE Id = :assetId()].Status__c);
    }
}
