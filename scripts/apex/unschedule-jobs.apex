// Stops the daily reminder job. The deploy workflow runs this before each
// deploy, because Salesforce refuses to deploy a schedulable class that has a
// pending job, then schedules it again afterwards with schedule-jobs.apex.
for (CronTrigger job : [
    SELECT Id FROM CronTrigger
    WHERE CronJobDetail.Name = 'IT Asset Tracker daily reminders' AND State NOT IN ('DELETED', 'COMPLETE')
]) {
    System.abortJob(job.Id);
}
