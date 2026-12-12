/**
 * Daily job: creates a task for IT when an asset's warranty ends in exactly
 * 30 days, so each asset gets one reminder. Assets already retired or disposed
 * are skipped.
 */
public with sharing class WarrantyExpiryBatch implements Database.Batchable<SObject> {
    public static final Integer DAYS_AHEAD = 30;

    private final Date targetDate;

    public WarrantyExpiryBatch() {
        this(Date.today().addDays(DAYS_AHEAD));
    }

    @TestVisible
    private WarrantyExpiryBatch(Date targetDate) {
        this.targetDate = targetDate;
    }

    public Database.QueryLocator start(Database.BatchableContext context) {
        List<String> outOfService = new List<String>{
            AssetLifecycleService.STATUS_RETIRED,
            AssetLifecycleService.STATUS_DISPOSED
        };
        Date target = targetDate;
        return Database.getQueryLocator(
            [
                SELECT Id, Name, OwnerId, Warranty_End_Date__c, Vendor__r.Name
                FROM IT_Asset__c
                WHERE Warranty_End_Date__c = :target AND Status__c NOT IN :outOfService
            ]
        );
    }

    public void execute(Database.BatchableContext context, List<IT_Asset__c> assets) {
        List<Task> tasks = new List<Task>();
        for (IT_Asset__c asset : assets) {
            tasks.add(
                new Task(
                    WhatId = asset.Id,
                    OwnerId = asset.OwnerId,
                    Subject = 'Warranty ends in ' + DAYS_AHEAD + ' days: ' + asset.Name,
                    Description = 'Warranty ends on ' +
                        asset.Warranty_End_Date__c.format() +
                        (asset.Vendor__r == null ? '.' : '. Vendor: ' + asset.Vendor__r.Name + '.') +
                        ' Decide whether to extend it or plan a replacement.',
                    ActivityDate = asset.Warranty_End_Date__c,
                    Priority = 'Normal',
                    Status = 'Not Started'
                )
            );
        }
        insert tasks;
    }

    public void finish(Database.BatchableContext context) {
    }
}
