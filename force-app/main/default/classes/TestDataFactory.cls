/**
 * Test data for the IT Asset Tracker tests.
 *
 * createRoleUsers() makes one user per role with the matching permission set
 * (and IT Staff group membership for the two admin roles). Call it from
 * @TestSetup; it wraps setup-object DML in runAs to avoid mixed DML errors.
 */
@IsTest
public class TestDataFactory {
    public static final String SYS_ADMIN_LAST_NAME = 'ITAT SysAdmin';
    public static final String IT_ADMIN_LAST_NAME = 'ITAT ITAdmin';
    public static final String EMPLOYEE_LAST_NAME = 'ITAT Employee';

    public static void createRoleUsers() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            User sysAdmin = newUser('itatsa', SYS_ADMIN_LAST_NAME);
            User itAdmin = newUser('itatit', IT_ADMIN_LAST_NAME);
            User employee = newUser('itatemp', EMPLOYEE_LAST_NAME);
            insert new List<User>{ sysAdmin, itAdmin, employee };

            Map<String, Id> permSets = new Map<String, Id>();
            for (PermissionSet ps : [
                SELECT Id, Name
                FROM PermissionSet
                WHERE Name IN ('ITAT_System_Admin', 'ITAT_IT_Admin', 'ITAT_Employee')
            ]) {
                permSets.put(ps.Name, ps.Id);
            }
            insert new List<PermissionSetAssignment>{
                new PermissionSetAssignment(AssigneeId = sysAdmin.Id, PermissionSetId = permSets.get('ITAT_System_Admin')),
                new PermissionSetAssignment(AssigneeId = itAdmin.Id, PermissionSetId = permSets.get('ITAT_IT_Admin')),
                new PermissionSetAssignment(AssigneeId = employee.Id, PermissionSetId = permSets.get('ITAT_Employee'))
            };

            Id itStaff = [SELECT Id FROM Group WHERE DeveloperName = 'IT_Staff' LIMIT 1].Id;
            insert new List<GroupMember>{
                new GroupMember(GroupId = itStaff, UserOrGroupId = sysAdmin.Id),
                new GroupMember(GroupId = itStaff, UserOrGroupId = itAdmin.Id)
            };
        }
    }

    public static User sysAdmin() {
        return userByLastName(SYS_ADMIN_LAST_NAME);
    }

    public static User itAdmin() {
        return userByLastName(IT_ADMIN_LAST_NAME);
    }

    public static User employeeUser() {
        return userByLastName(EMPLOYEE_LAST_NAME);
    }

    public static Employee__c newEmployee(String name, Id userId) {
        return new Employee__c(
            Name = name,
            Employee_Id__c = 'E' + name.replaceAll('[^A-Za-z0-9]', '').left(6) + Math.mod(Math.abs(Crypto.getRandomInteger()), 1000000),
            Email__c = name.replaceAll('[^A-Za-z0-9]', '').toLowerCase() + '@example.com',
            Department__c = 'Engineering',
            Active__c = true,
            User__c = userId
        );
    }

    public static List<IT_Asset__c> newAssets(Integer count, String status) {
        List<IT_Asset__c> assets = new List<IT_Asset__c>();
        for (Integer i = 0; i < count; i++) {
            assets.add(
                new IT_Asset__c(
                    Serial_Number__c = 'SN-' + i + '-' + Crypto.getRandomInteger(),
                    Category__c = 'Laptop',
                    Manufacturer__c = 'Dell',
                    Model__c = 'Latitude 7450',
                    Status__c = status,
                    Purchase_Date__c = Date.today().addMonths(-6),
                    Purchase_Cost__c = 1200,
                    Warranty_End_Date__c = Date.today().addYears(2)
                )
            );
        }
        return assets;
    }

    public static AssetLifecycleService.LifecycleRequest request(Id assetId, AssetLifecycleService.Action action) {
        return new AssetLifecycleService.LifecycleRequest(assetId, action);
    }

    public static AssetLifecycleService.LifecycleRequest assignRequest(Id assetId, Id employeeId) {
        AssetLifecycleService.LifecycleRequest request = request(assetId, AssetLifecycleService.Action.ASSIGN);
        request.employeeId = employeeId;
        request.expectedReturnDate = Date.today().addMonths(12);
        return request;
    }

    /**
     * Back-dates the open assignment of an asset so it is overdue by the given number of days.
     * (Validation stops an expected return date before the assigned date, so tests move both.)
     */
    public static void makeOverdue(Id assetId, Integer daysLate) {
        Asset_Assignment__c open = [
            SELECT Id
            FROM Asset_Assignment__c
            WHERE Asset__c = :assetId AND Returned_Date__c = NULL
            LIMIT 1
        ];
        open.Assigned_Date__c = Date.today().addDays(-daysLate - 30);
        open.Expected_Return_Date__c = Date.today().addDays(-daysLate);
        update open;
    }

    private static User newUser(String alias, String lastName) {
        Id profileId = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1].Id;
        String unique = alias + Crypto.getRandomInteger();
        return new User(
            Alias = alias,
            LastName = lastName,
            Email = alias + '@example.com',
            Username = unique + '@itat-test.example.com',
            ProfileId = profileId,
            // same time zone as the user running the tests, so Date.today() agrees inside and outside runAs
            TimeZoneSidKey = UserInfo.getTimeZone().getID(),
            LocaleSidKey = 'en_US',
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US'
        );
    }

    private static User userByLastName(String lastName) {
        return [SELECT Id FROM User WHERE LastName = :lastName AND Username LIKE '%@itat-test.example.com' LIMIT 1];
    }
}
