/**
 * Daily job: finds assignments past their expected return date. On the first day
 * overdue, and every 7 days after, it creates a task for IT and emails the employee.
 * Email failures (for example, email turned off in the org) never stop the tasks.
 */
public with sharing class OverdueReturnBatch implements Database.Batchable<SObject> {
    public static final Integer REMIND_EVERY_DAYS = 7;

    public Database.QueryLocator start(Database.BatchableContext context) {
        return Database.getQueryLocator(
            [
                SELECT
                    Id,
                    Expected_Return_Date__c,
                    Asset__c,
                    Asset__r.Name,
                    Asset__r.OwnerId,
                    Employee__r.Name,
                    Employee__r.Email__c
                FROM Asset_Assignment__c
                WHERE Returned_Date__c = NULL AND Expected_Return_Date__c < TODAY
            ]
        );
    }

    public void execute(Database.BatchableContext context, List<Asset_Assignment__c> assignments) {
        List<Task> tasks = new List<Task>();
        List<Messaging.SingleEmailMessage> emails = new List<Messaging.SingleEmailMessage>();
        for (Asset_Assignment__c assignment : assignments) {
            if (!isReminderDay(assignment.Expected_Return_Date__c, Date.today())) {
                continue;
            }
            Integer daysLate = assignment.Expected_Return_Date__c.daysBetween(Date.today());
            tasks.add(
                new Task(
                    WhatId = assignment.Asset__c,
                    OwnerId = assignment.Asset__r.OwnerId,
                    Subject = 'Overdue return: ' + assignment.Asset__r.Name + ' (' + daysLate + ' days late)',
                    Description = assignment.Employee__r.Name +
                        ' was due to return this asset on ' +
                        assignment.Expected_Return_Date__c.format() +
                        '.',
                    ActivityDate = Date.today(),
                    Priority = 'High',
                    Status = 'Not Started'
                )
            );
            if (String.isNotBlank(assignment.Employee__r.Email__c)) {
                Messaging.SingleEmailMessage email = new Messaging.SingleEmailMessage();
                email.setToAddresses(new List<String>{ assignment.Employee__r.Email__c });
                email.setSubject('Please return ' + assignment.Asset__r.Name);
                email.setPlainTextBody(
                    'Hi ' +
                        assignment.Employee__r.Name +
                        ',\n\n' +
                        assignment.Asset__r.Name +
                        ' was due back on ' +
                        assignment.Expected_Return_Date__c.format() +
                        '. Please return it to IT, or ask IT to extend the date.\n\nIT team'
                );
                email.setSaveAsActivity(false);
                emails.add(email);
            }
        }
        insert tasks;
        sendQuietly(emails);
    }

    public void finish(Database.BatchableContext context) {
    }

    @TestVisible
    private static Boolean isReminderDay(Date dueDate, Date today) {
        Integer daysLate = dueDate.daysBetween(today);
        return daysLate >= 1 && Math.mod(daysLate - 1, REMIND_EVERY_DAYS) == 0;
    }

    private static void sendQuietly(List<Messaging.SingleEmailMessage> emails) {
        if (emails.isEmpty()) {
            return;
        }
        try {
            Messaging.sendEmail(emails, false);
        } catch (System.EmailException e) {
            System.debug(LoggingLevel.WARN, 'Overdue reminder emails not sent: ' + e.getMessage());
        }
    }
}
