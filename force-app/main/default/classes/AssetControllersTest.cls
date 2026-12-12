/**
 * Tests for the Apex controllers behind the Lightning Web Components.
 */
@IsTest
private class AssetControllersTest {
    @TestSetup
    static void setup() {
        TestDataFactory.createRoleUsers();
        System.runAs(TestDataFactory.itAdmin()) {
            insert TestDataFactory.newEmployee('Riya Sharma', TestDataFactory.employeeUser().Id);
            List<IT_Asset__c> assets = TestDataFactory.newAssets(2, AssetLifecycleService.STATUS_AVAILABLE);
            assets[0].Warranty_End_Date__c = Date.today().addDays(10);
            insert assets;
        }
    }

    private static List<IT_Asset__c> assets() {
        return [SELECT Id, Name FROM IT_Asset__c ORDER BY Name];
    }

    private static Employee__c riya() {
        return [SELECT Id FROM Employee__c WHERE Name = 'Riya Sharma'];
    }

    private static void assignFirstAssetToRiya(Date expectedReturn) {
        Boolean overdue = expectedReturn != null && expectedReturn < Date.today();
        System.runAs(TestDataFactory.itAdmin()) {
            AssetLifecycleController.runAction(
                assets()[0].Id,
                'ASSIGN',
                new Map<String, Object>{
                    'employeeId' => String.valueOf(riya().Id),
                    'expectedReturnDate' => overdue || expectedReturn == null ? null : String.valueOf(expectedReturn),
                    'note' => '  '
                }
            );
            if (overdue) {
                TestDataFactory.makeOverdue(assets()[0].Id, expectedReturn.daysBetween(Date.today()));
            }
        }
    }

    @IsTest
    static void lifecycleControllerListsAndRunsActions() {
        Id assetId = assets()[0].Id;
        System.runAs(TestDataFactory.itAdmin()) {
            AssetLifecycleController.AssetActions actions = AssetLifecycleController.getAssetActions(assetId);
            Assert.areEqual('Available', actions.status);
            Assert.isTrue(actions.actions.contains('ASSIGN'));
        }
        assignFirstAssetToRiya(Date.today().addDays(30));
        System.runAs(TestDataFactory.itAdmin()) {
            AssetLifecycleController.runAction(
                assetId,
                'REPAIR',
                new Map<String, Object>{ 'note' => 'Keyboard broken' }
            );
            AssetLifecycleController.runAction(
                assetId,
                'COMPLETE_REPAIR',
                new Map<String, Object>{ 'cost' => 80.5, 'condition' => 'Good' }
            );
        }
        Assert.areEqual(80.5, [SELECT Cost__c FROM Maintenance_Record__c WHERE Asset__c = :assetId].Cost__c);
        Assert.areEqual('Available', [SELECT Status__c FROM IT_Asset__c WHERE Id = :assetId].Status__c);
    }

    @IsTest
    static void lifecycleControllerTurnsErrorsIntoMessages() {
        Id assetId = assets()[0].Id;
        System.runAs(TestDataFactory.itAdmin()) {
            try {
                AssetLifecycleController.runAction(assetId, 'DISPOSE', null);
                Assert.fail('Disposing an available asset is not allowed');
            } catch (AuraHandledException e) {
                Assert.isTrue(e.getMessage().contains('while it is Available'), e.getMessage());
            }
            try {
                AssetLifecycleController.runAction(assetId, 'FLY_AWAY', null);
                Assert.fail('Unknown actions are rejected');
            } catch (AuraHandledException e) {
                Assert.isTrue(e.getMessage().contains('Unknown action'));
            }
        }
        System.runAs(TestDataFactory.employeeUser()) {
            try {
                AssetLifecycleController.getAssetActions(assetId);
                Assert.fail('Employees cannot see an asset they do not hold');
            } catch (AuraHandledException e) {
                Assert.isTrue(e.getMessage().contains('not found'));
            }
        }
    }

    @IsTest
    static void timelineTellsEmployeeWhetherAssetIsNew() {
        Id assetId = assets()[0].Id;
        assignFirstAssetToRiya(null);
        System.runAs(TestDataFactory.employeeUser()) {
            AssetTimelineController.Timeline timeline = AssetTimelineController.getTimeline(assetId);
            Assert.areEqual(0, timeline.previousAssignments, 'Her own assignment does not count as used before');
            Assert.areEqual(0, timeline.repairs);
            Assert.areEqual(2, timeline.events.size(), 'Created and Assign');
            Assert.isFalse(
                timeline.events[0].isSet('Employee__c'),
                'Employees cannot see who held the asset'
            );
        }
        System.runAs(TestDataFactory.itAdmin()) {
            AssetLifecycleController.runAction(assetId, 'RETURN_ASSET', null);
            AssetTimelineController.Timeline timeline = AssetTimelineController.getTimeline(assetId);
            Assert.areEqual(1, timeline.previousAssignments, 'Back in stock after one holder');
            Assert.isTrue(timeline.events[0].isSet('Employee__c'), 'IT can see who held the asset');
        }
    }

    @IsTest
    static void timelineRejectsAssetsTheUserCannotSee() {
        Id assetId = assets()[1].Id;
        System.runAs(TestDataFactory.employeeUser()) {
            try {
                AssetTimelineController.getTimeline(assetId);
                Assert.fail('Expected no access');
            } catch (AuraHandledException e) {
                Assert.isTrue(e.getMessage().contains('not found'));
            }
        }
    }

    @IsTest
    static void dashboardCountsForItOnly() {
        assignFirstAssetToRiya(Date.today().addDays(-1));
        System.runAs(TestDataFactory.itAdmin()) {
            AssetDashboardController.Summary summary = AssetDashboardController.getSummary();
            Assert.areEqual(2, summary.totalAssets);
            Assert.areEqual(7, summary.byStatus.size());
            Assert.areEqual(1, summary.warrantyExpiringSoon);
            Assert.areEqual(1, summary.overdueReturns);
            Assert.areEqual(0, summary.openRepairs);
        }
        System.runAs(TestDataFactory.employeeUser()) {
            try {
                AssetDashboardController.getSummary();
                Assert.fail('Employees cannot see the dashboard');
            } catch (AuraHandledException e) {
                Assert.isTrue(e.getMessage().contains('Only IT staff'));
            }
        }
    }

    @IsTest
    static void heldAssetsShowsMyAssetsAndLetsMeReportAProblem() {
        assignFirstAssetToRiya(Date.today().addDays(-2));
        Id assetId = assets()[0].Id;
        System.runAs(TestDataFactory.employeeUser()) {
            List<HeldAssetsController.HeldAsset> mine = HeldAssetsController.getHeldAssets(null);
            Assert.areEqual(1, mine.size());
            Assert.areEqual(assetId, mine[0].assetId);
            Assert.isTrue(mine[0].overdue);
            Assert.areEqual('Dell Latitude 7450', mine[0].model);

            HeldAssetsController.reportIssue(assetId, 'Fan is loud');
            try {
                HeldAssetsController.reportIssue(assetId, ' ');
                Assert.fail('Blank reports are rejected');
            } catch (AuraHandledException e) {
                Assert.isTrue(e.getMessage().contains('Describe the problem'));
            }
        }
        Assert.areEqual(1, [SELECT COUNT() FROM Maintenance_Record__c WHERE Asset__c = :assetId AND Status__c = 'Open']);

        System.runAs(TestDataFactory.itAdmin()) {
            Assert.areEqual(1, HeldAssetsController.getHeldAssets(riya().Id).size(), 'IT sees what Riya holds');
        }
    }

    @IsTest
    static void heldAssetsIsEmptyForAnUnlinkedLogin() {
        System.runAs(TestDataFactory.sysAdmin()) {
            Assert.isTrue(HeldAssetsController.getHeldAssets(null).isEmpty());
        }
    }

    @IsTest
    static void employeeCannotSeeSomeoneElsesAssets() {
        Id otherEmployee;
        System.runAs(TestDataFactory.itAdmin()) {
            Employee__c other = TestDataFactory.newEmployee('Arjun Rao', null);
            insert other;
            otherEmployee = other.Id;
        }
        System.runAs(TestDataFactory.employeeUser()) {
            try {
                HeldAssetsController.getHeldAssets(otherEmployee);
                Assert.fail('Expected a refusal');
            } catch (AuraHandledException e) {
                Assert.isTrue(e.getMessage().contains('your own'));
            }
        }
    }
}
