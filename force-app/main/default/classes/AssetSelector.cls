/**
 * All SOQL for the lifecycle logic lives here. Queries run WITH USER_MODE so the
 * caller's object, field and record access is enforced, except where noted.
 */
public inherited sharing class AssetSelector {
    public static final List<String> OPEN_MAINTENANCE = new List<String>{ 'Open', 'In Progress' };

    /**
     * Reads and row-locks the assets. A second user acting on the same asset waits here
     * until the first transaction commits, then sees the new status. FOR UPDATE is used
     * without USER_MODE; the calling class runs with sharing and checks permissions first.
     */
    public static Map<Id, IT_Asset__c> lockAssets(Set<Id> assetIds) {
        return new Map<Id, IT_Asset__c>(
            [SELECT Id, Name, Status__c, Current_Assignee__c FROM IT_Asset__c WHERE Id IN :assetIds FOR UPDATE]
        );
    }

    public static Map<Id, Asset_Assignment__c> activeAssignmentsByAsset(Set<Id> assetIds) {
        Map<Id, Asset_Assignment__c> result = new Map<Id, Asset_Assignment__c>();
        for (Asset_Assignment__c assignment : [
            SELECT Id, Asset__c, Employee__c
            FROM Asset_Assignment__c
            WHERE Asset__c IN :assetIds AND Returned_Date__c = NULL
            WITH USER_MODE
        ]) {
            result.put(assignment.Asset__c, assignment);
        }
        return result;
    }

    public static Map<Id, List<Maintenance_Record__c>> openMaintenanceByAsset(Set<Id> assetIds) {
        Map<Id, List<Maintenance_Record__c>> result = new Map<Id, List<Maintenance_Record__c>>();
        for (Maintenance_Record__c record : [
            SELECT Id, Asset__c, Vendor__c, Cost__c
            FROM Maintenance_Record__c
            WHERE Asset__c IN :assetIds AND Status__c IN :OPEN_MAINTENANCE
            WITH USER_MODE
            ORDER BY Opened_Date__c
        ]) {
            if (!result.containsKey(record.Asset__c)) {
                result.put(record.Asset__c, new List<Maintenance_Record__c>());
            }
            result.get(record.Asset__c).add(record);
        }
        return result;
    }

    public static Map<Id, Employee__c> employeesById(Set<Id> employeeIds) {
        return new Map<Id, Employee__c>(
            [SELECT Id, Name, Active__c, User__c FROM Employee__c WHERE Id IN :employeeIds WITH USER_MODE]
        );
    }

    public static Map<Id, Asset_Request__c> requestsById(Set<Id> requestIds) {
        return new Map<Id, Asset_Request__c>(
            [SELECT Id, Name, Status__c, Employee__c FROM Asset_Request__c WHERE Id IN :requestIds WITH USER_MODE]
        );
    }

    /**
     * The Employee__c record linked to the running user, or null.
     * System mode: employees cannot read the User__c field, and the filter is
     * always the running user's own Id, so this never reveals anyone else's record.
     */
    public static Employee__c currentEmployee() {
        List<Employee__c> employees = [
            SELECT Id, Name
            FROM Employee__c
            WHERE User__c = :UserInfo.getUserId()
            WITH SYSTEM_MODE
            LIMIT 1
        ];
        return employees.isEmpty() ? null : employees[0];
    }

    /** Employees already linked to any of these users (system mode, used for a uniqueness check). */
    public static List<Employee__c> employeesLinkedTo(Set<Id> userIds) {
        return [SELECT Id, Name, User__c FROM Employee__c WHERE User__c IN :userIds WITH SYSTEM_MODE];
    }

    /** Assets currently held by these employees (system mode, used to move shares). */
    public static List<IT_Asset__c> assetsHeldBy(Set<Id> employeeIds) {
        return [SELECT Id, Current_Assignee__c FROM IT_Asset__c WHERE Current_Assignee__c IN :employeeIds WITH SYSTEM_MODE];
    }
}
