/**
 * Tests for the record-level rules: who sees what, and what each role may change.
 */
@IsTest
private class AssetSecurityTest {
    @TestSetup
    static void setup() {
        TestDataFactory.createRoleUsers();
        System.runAs(TestDataFactory.itAdmin()) {
            insert TestDataFactory.newEmployee('Riya Sharma', TestDataFactory.employeeUser().Id);
            insert TestDataFactory.newEmployee('Arjun Rao', null);
            insert TestDataFactory.newAssets(3, AssetLifecycleService.STATUS_AVAILABLE);
        }
    }

    private static Employee__c riya() {
        return [SELECT Id, User__c FROM Employee__c WHERE Name = 'Riya Sharma'];
    }

    private static Id assignOneAssetToRiya() {
        Id assetId = [SELECT Id FROM IT_Asset__c ORDER BY Name LIMIT 1].Id;
        System.runAs(TestDataFactory.itAdmin()) {
            AssetLifecycleService.execute(TestDataFactory.assignRequest(assetId, riya().Id));
        }
        return assetId;
    }

    @IsTest
    static void employeeSeesOnlyTheirOwnRecordAndAssets() {
        Id assetId = assignOneAssetToRiya();
        System.runAs(TestDataFactory.employeeUser()) {
            List<IT_Asset__c> visible = [SELECT Id FROM IT_Asset__c];
            Assert.areEqual(1, visible.size(), 'Only the asset Riya holds');
            Assert.areEqual(assetId, visible[0].Id);

            List<Employee__c> employees = [SELECT Name FROM Employee__c];
            Assert.areEqual(1, employees.size(), 'Only her own employee record');
            Assert.areEqual('Riya Sharma', employees[0].Name);
        }
    }

    @IsTest
    static void itStaffSeeEverything() {
        System.runAs(TestDataFactory.itAdmin()) {
            Assert.areEqual(3, [SELECT COUNT() FROM IT_Asset__c]);
            Assert.areEqual(2, [SELECT COUNT() FROM Employee__c]);
        }
        System.runAs(TestDataFactory.sysAdmin()) {
            Assert.areEqual(3, [SELECT COUNT() FROM IT_Asset__c]);
        }
    }

    @IsTest
    static void employeeRequestIsAlwaysForThemselves() {
        Employee__c arjun = [SELECT Id FROM Employee__c WHERE Name = 'Arjun Rao'];
        Asset_Request__c request = new Asset_Request__c(
            Category_Needed__c = 'Monitor',
            Justification__c = 'Second screen',
            Employee__c = arjun.Id,
            Status__c = 'Approved'
        );
        System.runAs(TestDataFactory.employeeUser()) {
            insert request;
        }
        Asset_Request__c saved = [SELECT Employee__c, Status__c FROM Asset_Request__c WHERE Id = :request.Id];
        Assert.areEqual(riya().Id, saved.Employee__c, 'Employee is forced to the requester');
        Assert.areEqual('Submitted', saved.Status__c, 'Employees cannot self-approve');
    }

    @IsTest
    static void employeeCanCancelButNotApprove() {
        Asset_Request__c request = new Asset_Request__c(Category_Needed__c = 'Laptop', Justification__c = 'Old one broke');
        System.runAs(TestDataFactory.employeeUser()) {
            insert request;
            try {
                update new Asset_Request__c(Id = request.Id, Status__c = 'Approved');
                Assert.fail('An employee must not approve their own request');
            } catch (DmlException e) {
                Assert.isTrue(e.getMessage().contains('only cancel'));
            }
            update new Asset_Request__c(Id = request.Id, Status__c = 'Cancelled');
        }
        Assert.areEqual('Cancelled', [SELECT Status__c FROM Asset_Request__c WHERE Id = :request.Id].Status__c);
    }

    @IsTest
    static void unlinkedLoginCannotRaiseRequest() {
        Asset_Request__c request = new Asset_Request__c(Category_Needed__c = 'Laptop', Justification__c = 'x');
        Employee__c employee = riya();
        System.runAs(TestDataFactory.itAdmin()) {
            employee.User__c = null;
            update employee;
        }
        System.runAs(TestDataFactory.employeeUser()) {
            try {
                insert request;
                Assert.fail('Expected an error for an unlinked login');
            } catch (DmlException e) {
                Assert.isTrue(e.getMessage().contains('not linked'));
            }
        }
    }

    @IsTest
    static void itLogsRequestForThemselvesWhenEmployeeBlank() {
        System.runAs(TestDataFactory.itAdmin()) {
            Employee__c me = TestDataFactory.newEmployee('IT Person', TestDataFactory.itAdmin().Id);
            insert me;
            Asset_Request__c request = new Asset_Request__c(Category_Needed__c = 'Tablet', Justification__c = 'Testing');
            insert request;
            Assert.areEqual(me.Id, [SELECT Employee__c FROM Asset_Request__c WHERE Id = :request.Id].Employee__c);
        }
    }

    @IsTest
    static void employeeReportedFaultIsOpenAndInHistory() {
        Id assetId = assignOneAssetToRiya();
        Maintenance_Record__c report = new Maintenance_Record__c(
            Asset__c = assetId,
            Issue__c = 'Battery drains in an hour',
            Status__c = 'Completed',
            Type__c = 'Upgrade',
            Cost__c = 999,
            Opened_Date__c = Date.today().addDays(-30)
        );
        System.runAs(TestDataFactory.employeeUser()) {
            insert report;
        }
        Maintenance_Record__c saved = [
            SELECT Status__c, Type__c, Cost__c, Opened_Date__c
            FROM Maintenance_Record__c
            WHERE Id = :report.Id
        ];
        Assert.areEqual('Open', saved.Status__c);
        Assert.areEqual('Repair', saved.Type__c);
        Assert.isNull(saved.Cost__c);
        Assert.areEqual(Date.today(), saved.Opened_Date__c);
        Assert.areEqual(
            1,
            [SELECT COUNT() FROM Asset_History__c WHERE Asset__c = :assetId AND Action__c = 'Issue Reported']
        );

        // IT then picks up the same record when sending the asset to repair.
        System.runAs(TestDataFactory.itAdmin()) {
            AssetLifecycleService.execute(TestDataFactory.request(assetId, AssetLifecycleService.Action.REPAIR));
        }
        Assert.areEqual(1, [SELECT COUNT() FROM Maintenance_Record__c WHERE Asset__c = :assetId]);
        Assert.areEqual('In Progress', [SELECT Status__c FROM Maintenance_Record__c WHERE Id = :report.Id].Status__c);
    }

    @IsTest
    static void statusCannotBeEditedDirectly() {
        IT_Asset__c asset = [SELECT Id FROM IT_Asset__c LIMIT 1];
        System.runAs(TestDataFactory.sysAdmin()) {
            try {
                update new IT_Asset__c(Id = asset.Id, Status__c = AssetLifecycleService.STATUS_DISPOSED);
                Assert.fail('Status must only change through the lifecycle actions');
            } catch (DmlException e) {
                Assert.isTrue(e.getMessage().contains('lifecycle actions'));
            }
            try {
                update new IT_Asset__c(Id = asset.Id, Current_Assignee__c = riya().Id);
                Assert.fail('Assignee must only change through Assign and Return');
            } catch (DmlException e) {
                Assert.isTrue(e.getMessage().contains('Assign and Return'));
            }
        }
    }

    @IsTest
    static void newAssetMustStartAtTheBeginning() {
        System.runAs(TestDataFactory.itAdmin()) {
            IT_Asset__c asset = TestDataFactory.newAssets(1, AssetLifecycleService.STATUS_ASSIGNED)[0];
            asset.Current_Assignee__c = riya().Id;
            Database.SaveResult result = Database.insert(asset, false);
            Assert.isFalse(result.isSuccess());
            Assert.areEqual(2, result.getErrors().size(), 'Both the status and the assignee are rejected');
        }
    }

    @IsTest
    static void assignmentsCannotBeCreatedOrClosedDirectly() {
        Id assetId = assignOneAssetToRiya();
        Asset_Assignment__c open = [SELECT Id FROM Asset_Assignment__c WHERE Asset__c = :assetId];
        System.runAs(TestDataFactory.sysAdmin()) {
            try {
                update new Asset_Assignment__c(Id = open.Id, Returned_Date__c = Date.today());
                Assert.fail('Closing an assignment directly is blocked');
            } catch (DmlException e) {
                Assert.isTrue(e.getMessage().contains('Return action'));
            }
            try {
                insert new Asset_Assignment__c(Asset__c = assetId, Employee__c = riya().Id, Assigned_Date__c = Date.today());
                Assert.fail('Creating an assignment directly is blocked');
            } catch (DmlException e) {
                Assert.isTrue(e.getMessage().contains('Assign action'));
            }
        }
    }

    @IsTest
    static void oneLoginPerEmployee() {
        System.runAs(TestDataFactory.itAdmin()) {
            Employee__c duplicate = TestDataFactory.newEmployee('Riya Again', TestDataFactory.employeeUser().Id);
            Database.SaveResult result = Database.insert(duplicate, false);
            Assert.isFalse(result.isSuccess());
            Assert.isTrue(result.getErrors()[0].getMessage().contains('already linked'));

            List<Employee__c> twins = new List<Employee__c>{
                TestDataFactory.newEmployee('Twin One', TestDataFactory.sysAdmin().Id),
                TestDataFactory.newEmployee('Twin Two', TestDataFactory.sysAdmin().Id)
            };
            List<Database.SaveResult> results = Database.insert(twins, false);
            Assert.isFalse(results[1].isSuccess(), 'Second record in the same save is rejected');
        }
    }

    @IsTest
    static void relinkingMovesAssetAccessToTheNewLogin() {
        Id assetId = assignOneAssetToRiya();
        Employee__c employee = riya();
        System.runAs(TestDataFactory.itAdmin()) {
            employee.User__c = null;
            update employee;
        }
        System.runAs(TestDataFactory.employeeUser()) {
            Assert.areEqual(0, [SELECT COUNT() FROM IT_Asset__c WHERE Id = :assetId], 'Access removed with the link');
        }
        System.runAs(TestDataFactory.itAdmin()) {
            employee.User__c = TestDataFactory.employeeUser().Id;
            update employee;
        }
        System.runAs(TestDataFactory.employeeUser()) {
            Assert.areEqual(1, [SELECT COUNT() FROM IT_Asset__c WHERE Id = :assetId], 'Access restored with the link');
        }
    }
}
