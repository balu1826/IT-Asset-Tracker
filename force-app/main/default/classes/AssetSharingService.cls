/**
 * Apex managed sharing.
 *
 * Assets, employees and requests are Private. An employee gets read access to:
 *   - an asset while they hold it (row cause Assigned_Employee__c), and
 *   - their own Employee__c record (row cause Linked_User__c).
 *
 * Runs without sharing because only system-mode Apex may write shares with an
 * Apex sharing reason.
 */
public without sharing class AssetSharingService {
    private static final String READ = 'Read';

    public static void shareAssets(Map<Id, Id> userIdByAssetId) {
        Set<Id> activeUsers = activeUserIds(userIdByAssetId.values());
        List<IT_Asset__Share> shares = new List<IT_Asset__Share>();
        for (Id assetId : userIdByAssetId.keySet()) {
            Id userId = userIdByAssetId.get(assetId);
            if (activeUsers.contains(userId)) {
                shares.add(
                    new IT_Asset__Share(
                        ParentId = assetId,
                        UserOrGroupId = userId,
                        AccessLevel = READ,
                        RowCause = Schema.IT_Asset__Share.RowCause.Assigned_Employee__c
                    )
                );
            }
        }
        if (!shares.isEmpty()) {
            insert shares;
        }
    }

    public static void unshareAssets(Set<Id> assetIds) {
        if (assetIds.isEmpty()) {
            return;
        }
        List<IT_Asset__Share> shares = [
            SELECT Id
            FROM IT_Asset__Share
            WHERE ParentId IN :assetIds AND RowCause = :Schema.IT_Asset__Share.RowCause.Assigned_Employee__c
        ];
        if (!shares.isEmpty()) {
            delete shares;
        }
    }

    public static void shareEmployees(Map<Id, Id> userIdByEmployeeId) {
        Set<Id> activeUsers = activeUserIds(userIdByEmployeeId.values());
        List<Employee__Share> shares = new List<Employee__Share>();
        for (Id employeeId : userIdByEmployeeId.keySet()) {
            Id userId = userIdByEmployeeId.get(employeeId);
            if (activeUsers.contains(userId)) {
                shares.add(
                    new Employee__Share(
                        ParentId = employeeId,
                        UserOrGroupId = userId,
                        AccessLevel = READ,
                        RowCause = Schema.Employee__Share.RowCause.Linked_User__c
                    )
                );
            }
        }
        // allOrNone false: if the linked user already owns the record, no share is needed
        if (!shares.isEmpty()) {
            Database.insert(shares, false);
        }
    }

    public static void unshareEmployees(Set<Id> employeeIds) {
        if (employeeIds.isEmpty()) {
            return;
        }
        List<Employee__Share> shares = [
            SELECT Id
            FROM Employee__Share
            WHERE ParentId IN :employeeIds AND RowCause = :Schema.Employee__Share.RowCause.Linked_User__c
        ];
        if (!shares.isEmpty()) {
            delete shares;
        }
    }

    private static Set<Id> activeUserIds(List<Id> userIds) {
        Set<Id> ids = new Set<Id>(userIds);
        ids.remove(null);
        if (ids.isEmpty()) {
            return ids;
        }
        return new Map<Id, User>([SELECT Id FROM User WHERE Id IN :ids AND IsActive = TRUE]).keySet();
    }
}
