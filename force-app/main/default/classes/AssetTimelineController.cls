/**
 * Backs the assetTimeline component: an asset's usage summary and its full
 * lifecycle history. Employees see the assets they hold; fields they may not read
 * (cost, who held it before, who made each change) are removed by stripInaccessible.
 */
public with sharing class AssetTimelineController {
    public class Timeline {
        @AuraEnabled
        public IT_Asset__c asset;
        @AuraEnabled
        public List<Asset_History__c> events;
        @AuraEnabled
        public Integer previousAssignments;
        @AuraEnabled
        public Integer repairs;
    }

    @AuraEnabled(cacheable=true)
    public static Timeline getTimeline(Id assetId) {
        // Record access follows sharing (with sharing class); field access is applied below.
        List<IT_Asset__c> assets = Security.stripInaccessible(
                AccessType.READABLE,
                [
                    SELECT
                        Id,
                        Name,
                        Status__c,
                        Condition__c,
                        Category__c,
                        Purchase_Date__c,
                        Warranty_End_Date__c,
                        Warranty_Status__c,
                        Times_Assigned__c,
                        Repair_Count__c
                    FROM IT_Asset__c
                    WHERE Id = :assetId
                ]
            )
            .getRecords();
        if (assets.isEmpty()) {
            AuraHandledException e = new AuraHandledException('Asset not found, or you do not have access to it.');
            e.setMessage('Asset not found, or you do not have access to it.');
            throw e;
        }
        IT_Asset__c asset = assets[0];

        Timeline result = new Timeline();
        result.asset = asset;
        result.events = Security.stripInaccessible(
                AccessType.READABLE,
                [
                    SELECT
                        Id,
                        Name,
                        Action__c,
                        From_Status__c,
                        To_Status__c,
                        Changed_At__c,
                        Note__c,
                        Employee__c,
                        Employee__r.Name,
                        Changed_By__c,
                        Changed_By__r.Name
                    FROM Asset_History__c
                    WHERE Asset__c = :assetId
                    ORDER BY Changed_At__c DESC, Name DESC
                    LIMIT 200
                ]
            )
            .getRecords();

        Integer timesAssigned = asset.Times_Assigned__c == null ? 0 : asset.Times_Assigned__c.intValue();
        // The current holder's own assignment doesn't count as "used before".
        Boolean heldNow = asset.Status__c == AssetLifecycleService.STATUS_ASSIGNED;
        result.previousAssignments = Math.max(0, timesAssigned - (heldNow ? 1 : 0));
        result.repairs = asset.Repair_Count__c == null ? 0 : asset.Repair_Count__c.intValue();
        return result;
    }
}
