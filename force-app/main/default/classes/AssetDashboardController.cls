/**
 * Backs the assetDashboard component on the app home page. IT staff only.
 */
public with sharing class AssetDashboardController {
    public class StatusCount {
        @AuraEnabled
        public String status;
        @AuraEnabled
        public Integer total;
    }

    public class Summary {
        @AuraEnabled
        public List<StatusCount> byStatus = new List<StatusCount>();
        @AuraEnabled
        public Integer totalAssets = 0;
        @AuraEnabled
        public Integer warrantyExpiringSoon = 0;
        @AuraEnabled
        public Integer overdueReturns = 0;
        @AuraEnabled
        public Integer openRequests = 0;
        @AuraEnabled
        public Integer openRepairs = 0;
    }

    private static final List<String> STATUS_ORDER = new List<String>{
        AssetLifecycleService.STATUS_IN_PROCUREMENT,
        AssetLifecycleService.STATUS_AVAILABLE,
        AssetLifecycleService.STATUS_ASSIGNED,
        AssetLifecycleService.STATUS_IN_REPAIR,
        AssetLifecycleService.STATUS_LOST,
        AssetLifecycleService.STATUS_RETIRED,
        AssetLifecycleService.STATUS_DISPOSED
    };
    private static final List<String> OUT_OF_SERVICE = new List<String>{
        AssetLifecycleService.STATUS_RETIRED,
        AssetLifecycleService.STATUS_DISPOSED
    };
    private static final List<String> OPEN_REQUESTS = new List<String>{ 'Submitted', 'Approved' };

    @AuraEnabled(cacheable=true)
    public static Summary getSummary() {
        if (!FeatureManagement.checkPermission(AssetLifecycleService.PERM_MANAGE)) {
            AuraHandledException e = new AuraHandledException('Only IT staff can see the asset dashboard.');
            e.setMessage('Only IT staff can see the asset dashboard.');
            throw e;
        }
        Summary summary = new Summary();
        Map<String, Integer> counts = new Map<String, Integer>();
        for (AggregateResult row : [
            SELECT Status__c status, COUNT(Id) total
            FROM IT_Asset__c
            WITH USER_MODE
            GROUP BY Status__c
        ]) {
            counts.put((String) row.get('status'), (Integer) row.get('total'));
        }
        for (String status : STATUS_ORDER) {
            StatusCount count = new StatusCount();
            count.status = status;
            count.total = counts.containsKey(status) ? counts.get(status) : 0;
            summary.byStatus.add(count);
            summary.totalAssets += count.total;
        }
        Date in30Days = Date.today().addDays(30);
        summary.warrantyExpiringSoon = [
            SELECT COUNT()
            FROM IT_Asset__c
            WHERE Warranty_End_Date__c >= TODAY AND Warranty_End_Date__c <= :in30Days AND Status__c NOT IN :OUT_OF_SERVICE
            WITH USER_MODE
        ];
        summary.overdueReturns = [
            SELECT COUNT()
            FROM Asset_Assignment__c
            WHERE Returned_Date__c = NULL AND Expected_Return_Date__c < TODAY
            WITH USER_MODE
        ];
        summary.openRequests = [SELECT COUNT() FROM Asset_Request__c WHERE Status__c IN :OPEN_REQUESTS WITH USER_MODE];
        summary.openRepairs = [
            SELECT COUNT()
            FROM Maintenance_Record__c
            WHERE Status__c IN :AssetSelector.OPEN_MAINTENANCE
            WITH USER_MODE
        ];
        return summary;
    }
}
