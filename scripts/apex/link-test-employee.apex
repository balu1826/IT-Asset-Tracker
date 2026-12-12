// Step 2 of 2 (after create-test-users.apex): gives the Balu Employee login an
// Employee record, so it can see its own assets, and assigns it two sample
// assets if the sample data is loaded. Safe to run again.
String orgSuffix = UserInfo.getOrganizationId().substring(10, 15).toLowerCase();
List<User> users = [SELECT Id FROM User WHERE Username = :('balu.employee.' + orgSuffix + '@itat-demo.example.com') LIMIT 1];
if (users.isEmpty()) {
    throw new IllegalArgumentException('Run create-test-users.apex first.');
}
Id userId = users[0].Id;

List<Employee__c> found = [SELECT Id FROM Employee__c WHERE User__c = :userId LIMIT 1];
Employee__c employee;
if (found.isEmpty()) {
    employee = new Employee__c(
        Name = 'Balu (Employee login)',
        Employee_Id__c = 'TEST-E001',
        Email__c = UserInfo.getUserEmail(),
        Department__c = 'Engineering',
        Location__c = 'Hyderabad',
        Active__c = true,
        User__c = userId
    );
    insert employee;
} else {
    employee = found[0];
}

if ([SELECT COUNT() FROM Asset_Assignment__c WHERE Employee__c = :employee.Id] == 0) {
    // one brand new laptop, and one monitor that someone else used for two
    // years, so the timeline shows the difference between a new and a used asset
    List<AssetLifecycleService.LifecycleRequest> step = new List<AssetLifecycleService.LifecycleRequest>();
    for (IT_Asset__c asset : [
        SELECT Id FROM IT_Asset__c
        WHERE Status__c = 'Available' AND Serial_Number__c IN ('SAMPLE-1025', 'SAMPLE-1013')
    ]) {
        AssetLifecycleService.LifecycleRequest req =
            new AssetLifecycleService.LifecycleRequest(asset.Id, AssetLifecycleService.Action.ASSIGN);
        req.employeeId = employee.Id;
        req.note = 'Issued to the test employee';
        step.add(req);
    }
    if (!step.isEmpty()) {
        AssetLifecycleService.execute(step);
    }
}
System.debug(LoggingLevel.INFO, 'Employee record ready: ' + employee.Id);
