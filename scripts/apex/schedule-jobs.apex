// Schedules the daily warranty and overdue-return reminder emails (7 AM, org time).
// Safe to run again: scheduleDaily() returns the existing job if it is already scheduled.
//   sf apex run --file scripts/apex/schedule-jobs.apex --target-org <alias>
System.debug(LoggingLevel.INFO, 'Scheduled job id: ' + ITAssetDailyJobs.scheduleDaily());
