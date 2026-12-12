@IsTest
private class AssetLifecycleServiceTest {
    private static final AssetLifecycleService.Action RECEIVE = AssetLifecycleService.Action.RECEIVE;
    private static final AssetLifecycleService.Action RETURN_ASSET = AssetLifecycleService.Action.RETURN_ASSET;
    private static final AssetLifecycleService.Action REPAIR = AssetLifecycleService.Action.REPAIR;
    private static final AssetLifecycleService.Action COMPLETE_REPAIR = AssetLifecycleService.Action.COMPLETE_REPAIR;
    private static final AssetLifecycleService.Action REPORT_LOST = AssetLifecycleService.Action.REPORT_LOST;
    private static final AssetLifecycleService.Action MARK_FOUND = AssetLifecycleService.Action.MARK_FOUND;
    private static final AssetLifecycleService.Action RETIRE = AssetLifecycleService.Action.RETIRE;
    private static final AssetLifecycleService.Action DISPOSE = AssetLifecycleService.Action.DISPOSE;

    @TestSetup
    static void setup() {
        TestDataFactory.createRoleUsers();
        System.runAs(TestDataFactory.itAdmin()) {
            insert TestDataFactory.newEmployee('Riya Sharma', TestDataFactory.employeeUser().Id);
            insert TestDataFactory.newAssets(1, AssetLifecycleService.STATUS_IN_PROCUREMENT);
        }
    }

    private static IT_Asset__c theAsset() {
        return [
            SELECT Id, Name, Status__c, Current_Assignee__c, Condition__c, Retired_Date__c, Disposal_Date__c
            FROM IT_Asset__c
            LIMIT 1
        ];
    }

    private static Employee__c theEmployee() {
        return [SELECT Id FROM Employee__c LIMIT 1];
    }

    private static void run(Id assetId, AssetLifecycleService.Action action) {
        AssetLifecycleService.execute(TestDataFactory.request(assetId, action));
    }

    private static void expectFailure(AssetLifecycleService.LifecycleRequest request, String messagePart) {
        try {
            AssetLifecycleService.execute(request);
            Assert.fail('Expected an AssetLifecycleException containing: ' + messagePart);
        } catch (AssetLifecycleException e) {
            Assert.isTrue(e.getMessage().contains(messagePart), 'Unexpected message: ' + e.getMessage());
        }
    }

    @IsTest
    static void receiveAssignAndReturnKeepsFullHistory() {
        Id assetId = theAsset().Id;
        Id employeeId = theEmployee().Id;

        System.runAs(TestDataFactory.itAdmin()) {
            Test.startTest();
            run(assetId, RECEIVE);
            AssetLifecycleService.execute(TestDataFactory.assignRequest(assetId, employeeId));
            Assert.areEqual(AssetLifecycleService.STATUS_ASSIGNED, theAsset().Status__c);
            Assert.areEqual(employeeId, theAsset().Current_Assignee__c);

            AssetLifecycleService.LifecycleRequest giveBack = TestDataFactory.request(assetId, RETURN_ASSET);
            giveBack.condition = 'Good';
            giveBack.note = 'Returned at end of project';
            AssetLifecycleService.execute(giveBack);
            Test.stopTest();
        }

        IT_Asset__c asset = theAsset();
        Assert.areEqual(AssetLifecycleService.STATUS_AVAILABLE, asset.Status__c);
        Assert.isNull(asset.Current_Assignee__c, 'Assignee is cleared on return');
        Assert.areEqual('Good', asset.Condition__c);

        Asset_Assignment__c assignment = [
            SELECT Returned_Date__c, Condition_On_Return__c, Active_Key__c
            FROM Asset_Assignment__c
            WHERE Asset__c = :assetId
        ];
        Assert.areEqual(Date.today(), assignment.Returned_Date__c);
        Assert.areEqual('Good', assignment.Condition_On_Return__c);
        Assert.isNull(assignment.Active_Key__c, 'A closed assignment frees the active key');

        List<Asset_History__c> history = [
            SELECT Action__c, From_Status__c, To_Status__c, Changed_By__c
            FROM Asset_History__c
            WHERE Asset__c = :assetId
            ORDER BY CreatedDate, Name
        ];
        Assert.areEqual(4, history.size(), 'Created, Receive, Assign, Return');
        Assert.areEqual('Created', history[0].Action__c);
        Assert.areEqual('Return', history[3].Action__c);
        Assert.areEqual(AssetLifecycleService.STATUS_ASSIGNED, history[3].From_Status__c);
        Assert.areEqual(TestDataFactory.itAdmin().Id, history[3].Changed_By__c);
    }

    @IsTest
    static void assignSharesAssetWithEmployeeAndReturnRemovesIt() {
        Id assetId = theAsset().Id;
        System.runAs(TestDataFactory.itAdmin()) {
            run(assetId, RECEIVE);
            AssetLifecycleService.execute(TestDataFactory.assignRequest(assetId, theEmployee().Id));
        }
        System.runAs(TestDataFactory.employeeUser()) {
            Assert.areEqual(1, [SELECT COUNT() FROM IT_Asset__c WHERE Id = :assetId], 'Employee sees the asset they hold');
            Assert.isTrue(
                [SELECT COUNT() FROM Asset_History__c WHERE Asset__c = :assetId] >= 3,
                'Employee sees the asset lifecycle'
            );
        }

        System.runAs(TestDataFactory.itAdmin()) {
            run(assetId, RETURN_ASSET);
        }
        System.runAs(TestDataFactory.employeeUser()) {
            Assert.areEqual(0, [SELECT COUNT() FROM IT_Asset__c WHERE Id = :assetId], 'Access ends on return');
        }
    }

    @IsTest
    static void disallowedMoveIsRejected() {
        Id assetId = theAsset().Id;
        System.runAs(TestDataFactory.sysAdmin()) {
            expectFailure(TestDataFactory.assignRequest(assetId, theEmployee().Id), 'while it is In Procurement');
        }
        Assert.areEqual(AssetLifecycleService.STATUS_IN_PROCUREMENT, theAsset().Status__c);
    }

    @IsTest
    static void onlySystemAdminCanDispose() {
        Id assetId = theAsset().Id;
        System.runAs(TestDataFactory.itAdmin()) {
            run(assetId, RECEIVE);
            run(assetId, RETIRE);
            AssetLifecycleService.LifecycleRequest disposeRequest = TestDataFactory.request(assetId, DISPOSE);
            disposeRequest.disposalMethod = 'Recycled';
            expectFailure(disposeRequest, 'Only a System Admin');
        }

        System.runAs(TestDataFactory.sysAdmin()) {
            expectFailure(TestDataFactory.request(assetId, DISPOSE), 'Choose how');

            AssetLifecycleService.LifecycleRequest disposeRequest = TestDataFactory.request(assetId, DISPOSE);
            disposeRequest.disposalMethod = 'Recycled';
            AssetLifecycleService.execute(disposeRequest);
        }
        IT_Asset__c asset = theAsset();
        Assert.areEqual(AssetLifecycleService.STATUS_DISPOSED, asset.Status__c);
        Assert.areEqual(Date.today(), asset.Retired_Date__c);
        Assert.areEqual(Date.today(), asset.Disposal_Date__c);
    }

    @IsTest
    static void cannotAssignAnAssetTwice() {
        Id assetId = theAsset().Id;
        Id employeeId = theEmployee().Id;
        System.runAs(TestDataFactory.itAdmin()) {
            run(assetId, RECEIVE);
            AssetLifecycleService.execute(TestDataFactory.assignRequest(assetId, employeeId));
            expectFailure(TestDataFactory.assignRequest(assetId, employeeId), 'while it is Assigned');
        }
        Assert.areEqual(1, [SELECT COUNT() FROM Asset_Assignment__c WHERE Asset__c = :assetId]);
    }

    @IsTest
    static void databaseRejectsTwoOpenAssignments() {
        Id assetId = theAsset().Id;
        Id employeeId = theEmployee().Id;
        TriggerHandler.bypass('AssetAssignmentTriggerHandler');
        insert new Asset_Assignment__c(
            Asset__c = assetId,
            Employee__c = employeeId,
            Assigned_Date__c = Date.today(),
            Active_Key__c = assetId
        );
        try {
            insert new Asset_Assignment__c(
                Asset__c = assetId,
                Employee__c = employeeId,
                Assigned_Date__c = Date.today(),
                Active_Key__c = assetId
            );
            Assert.fail('The unique Active_Key__c should reject a second open assignment');
        } catch (DmlException e) {
            Assert.areEqual(StatusCode.DUPLICATE_VALUE, e.getDmlType(0));
        }
    }

    @IsTest
    static void repairFromAssignedClosesAssignmentAndTracksCost() {
        Id assetId = theAsset().Id;
        System.runAs(TestDataFactory.itAdmin()) {
            run(assetId, RECEIVE);
            AssetLifecycleService.execute(TestDataFactory.assignRequest(assetId, theEmployee().Id));

            AssetLifecycleService.LifecycleRequest repairRequest = TestDataFactory.request(assetId, REPAIR);
            repairRequest.note = 'Screen flickers';
            AssetLifecycleService.execute(repairRequest);
            Assert.areEqual(AssetLifecycleService.STATUS_IN_REPAIR, theAsset().Status__c);
            Assert.isNull(theAsset().Current_Assignee__c);

            AssetLifecycleService.LifecycleRequest done = TestDataFactory.request(assetId, COMPLETE_REPAIR);
            done.cost = 150;
            done.note = 'Replaced display cable';
            AssetLifecycleService.execute(done);
        }
        Assert.areEqual(AssetLifecycleService.STATUS_AVAILABLE, theAsset().Status__c);
        Maintenance_Record__c record = [
            SELECT Status__c, Cost__c, Issue__c, Resolution__c, Closed_Date__c
            FROM Maintenance_Record__c
            WHERE Asset__c = :assetId
        ];
        Assert.areEqual('Completed', record.Status__c);
        Assert.areEqual(150, record.Cost__c);
        Assert.areEqual('Screen flickers', record.Issue__c);
        Assert.areEqual(Date.today(), record.Closed_Date__c);
        Assert.areEqual(
            0,
            [SELECT COUNT() FROM Asset_Assignment__c WHERE Asset__c = :assetId AND Returned_Date__c = NULL]
        );
    }

    @IsTest
    static void lostAssetNeedsANoteWhenFound() {
        Id assetId = theAsset().Id;
        System.runAs(TestDataFactory.itAdmin()) {
            run(assetId, RECEIVE);
            AssetLifecycleService.execute(TestDataFactory.assignRequest(assetId, theEmployee().Id));
            run(assetId, REPORT_LOST);
            expectFailure(TestDataFactory.request(assetId, MARK_FOUND), 'Add a note');

            AssetLifecycleService.LifecycleRequest found = TestDataFactory.request(assetId, MARK_FOUND);
            found.note = 'Found in meeting room 4';
            AssetLifecycleService.execute(found);
        }
        Assert.areEqual(AssetLifecycleService.STATUS_AVAILABLE, theAsset().Status__c);
    }

    @IsTest
    static void inactiveEmployeeCannotBeAssigned() {
        Id assetId = theAsset().Id;
        Employee__c employee = theEmployee();
        System.runAs(TestDataFactory.itAdmin()) {
            employee.Active__c = false;
            update employee;
            run(assetId, RECEIVE);
            expectFailure(TestDataFactory.assignRequest(assetId, employee.Id), 'not an active employee');
            expectFailure(TestDataFactory.assignRequest(assetId, null), 'Choose an employee');
        }
    }

    @IsTest
    static void employeeCannotRunLifecycleActions() {
        Id assetId = theAsset().Id;
        System.runAs(TestDataFactory.employeeUser()) {
            expectFailure(TestDataFactory.request(assetId, RECEIVE), 'do not have permission');
        }
    }

    @IsTest
    static void invalidInputIsRejected() {
        Id assetId = theAsset().Id;
        System.runAs(TestDataFactory.itAdmin()) {
            expectFailure(TestDataFactory.request(null, RECEIVE), 'needs an asset');
            try {
                AssetLifecycleService.execute(
                    new List<AssetLifecycleService.LifecycleRequest>{
                        TestDataFactory.request(assetId, RECEIVE),
                        TestDataFactory.request(assetId, RECEIVE)
                    }
                );
                Assert.fail('Duplicate assets should be rejected');
            } catch (AssetLifecycleException e) {
                Assert.isTrue(e.getMessage().contains('only appear once'));
            }
            Assert.areEqual(0, AssetLifecycleService.execute(new List<AssetLifecycleService.LifecycleRequest>()).size());
        }
    }

    @IsTest
    static void assigningFulfilsAnApprovedRequest() {
        Id assetId = theAsset().Id;
        Id employeeId = theEmployee().Id;
        Asset_Request__c request;
        System.runAs(TestDataFactory.employeeUser()) {
            request = new Asset_Request__c(Category_Needed__c = 'Laptop', Justification__c = 'New joiner');
            insert request;
        }
        System.runAs(TestDataFactory.itAdmin()) {
            run(assetId, RECEIVE);
            AssetLifecycleService.LifecycleRequest assign = TestDataFactory.assignRequest(assetId, employeeId);
            assign.requestId = request.Id;
            expectFailure(assign, 'must be approved');
        }
        System.runAs(TestDataFactory.sysAdmin()) {
            update new Asset_Request__c(Id = request.Id, Status__c = 'Approved');
        }
        System.runAs(TestDataFactory.itAdmin()) {
            AssetLifecycleService.LifecycleRequest assign = TestDataFactory.assignRequest(assetId, employeeId);
            assign.requestId = request.Id;
            AssetLifecycleService.execute(assign);
        }
        Asset_Request__c fulfilled = [SELECT Status__c, Fulfilled_Asset__c FROM Asset_Request__c WHERE Id = :request.Id];
        Assert.areEqual('Fulfilled', fulfilled.Status__c);
        Assert.areEqual(assetId, fulfilled.Fulfilled_Asset__c);
    }

    @IsTest
    static void bulkAssignOf200AssetsUsesFewQueries() {
        Id employeeId = theEmployee().Id;
        List<AssetLifecycleService.LifecycleRequest> requests = new List<AssetLifecycleService.LifecycleRequest>();
        System.runAs(TestDataFactory.itAdmin()) {
            List<IT_Asset__c> assets = TestDataFactory.newAssets(200, AssetLifecycleService.STATUS_AVAILABLE);
            insert assets;
            for (IT_Asset__c asset : assets) {
                requests.add(TestDataFactory.assignRequest(asset.Id, employeeId));
            }
            Test.startTest();
            AssetLifecycleService.execute(requests);
            Integer queriesUsed = Limits.getQueries();
            Test.stopTest();
            Assert.isTrue(queriesUsed < 20, 'Bulk assign should not query per record, used ' + queriesUsed);
        }
        Assert.areEqual(200, [SELECT COUNT() FROM Asset_Assignment__c WHERE Returned_Date__c = NULL]);
        Assert.areEqual(
            200,
            [SELECT COUNT() FROM IT_Asset__c WHERE Status__c = :AssetLifecycleService.STATUS_ASSIGNED]
        );
    }

    @IsTest
    static void availableActionsFollowStatusAndRole() {
        System.runAs(TestDataFactory.itAdmin()) {
            List<String> actions = AssetLifecycleService.availableActions(AssetLifecycleService.STATUS_AVAILABLE);
            Assert.isTrue(actions.contains('ASSIGN'));
            Assert.isTrue(actions.contains('REPAIR'));
            Assert.isTrue(actions.contains('RETIRE'));
            Assert.isFalse(actions.contains('COMPLETE_REPAIR'));
            Assert.isFalse(
                AssetLifecycleService.availableActions(AssetLifecycleService.STATUS_RETIRED).contains('DISPOSE'),
                'IT Admin cannot dispose'
            );
        }
        System.runAs(TestDataFactory.sysAdmin()) {
            Assert.isTrue(AssetLifecycleService.availableActions(AssetLifecycleService.STATUS_RETIRED).contains('DISPOSE'));
        }
        System.runAs(TestDataFactory.employeeUser()) {
            Assert.isTrue(AssetLifecycleService.availableActions(AssetLifecycleService.STATUS_AVAILABLE).isEmpty());
        }
    }
}
