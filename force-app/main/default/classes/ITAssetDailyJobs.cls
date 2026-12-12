/**
 * Scheduler for the daily reminder batches. Schedule it once with
 * ITAssetDailyJobs.scheduleDaily(); the deploy workflow does this for you.
 */
public with sharing class ITAssetDailyJobs implements Schedulable {
    public static final String JOB_NAME = 'IT Asset Tracker daily reminders';
    public static final String CRON_7AM_DAILY = '0 0 7 * * ?';

    public void execute(SchedulableContext context) {
        Database.executeBatch(new WarrantyExpiryBatch(), 200);
        Database.executeBatch(new OverdueReturnBatch(), 200);
    }

    /** Schedules the job at 7 AM (org time zone) unless it is already scheduled. Returns the job Id. */
    public static Id scheduleDaily() {
        List<CronTrigger> existing = [
            SELECT Id
            FROM CronTrigger
            WHERE CronJobDetail.Name = :JOB_NAME AND State NOT IN ('DELETED', 'COMPLETE')
            LIMIT 1
        ];
        if (!existing.isEmpty()) {
            return existing[0].Id;
        }
        return System.schedule(JOB_NAME, CRON_7AM_DAILY, new ITAssetDailyJobs());
    }
}
