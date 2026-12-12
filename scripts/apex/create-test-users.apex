// Step 1 of 2: creates one login per role so each role can be tested by hand.
//   Balu SysAdmin -> ITAT_System_Admin
//   Balu ITAdmin  -> ITAT_IT_Admin (and the IT Staff group)
//   Balu Employee -> ITAT_Employee
// Each user gets a welcome email, sent to the email address of the user running
// this script, with a link to set a password. Run step 2
// (link-test-employee.apex) afterwards: Salesforce does not allow user setup
// and normal records in one transaction.
//
// Uses the Salesforce Platform license (Developer Edition has 3) and falls
// back to the Salesforce license. Safe to run again: existing users are skipped.

String orgSuffix = UserInfo.getOrganizationId().substring(10, 15).toLowerCase();
String inbox = UserInfo.getUserEmail();

List<Profile> profiles = [SELECT Id, Name FROM Profile WHERE Name IN ('Standard Platform User', 'Standard User')];
Id profileId;
for (Profile p : profiles) {
    if (p.Name == 'Standard Platform User' || profileId == null) {
        profileId = p.Id;
    }
}
if (profileId == null) {
    throw new IllegalArgumentException('No Standard Platform User or Standard User profile in this org.');
}

// alias => { last name, permission set }
Map<String, List<String>> roles = new Map<String, List<String>>{
    'bsysadm' => new List<String>{ 'SysAdmin', 'ITAT_System_Admin' },
    'bitadm' => new List<String>{ 'ITAdmin', 'ITAT_IT_Admin' },
    'bemp' => new List<String>{ 'Employee', 'ITAT_Employee' }
};

Map<String, String> usernameByAlias = new Map<String, String>();
for (String alias : roles.keySet()) {
    usernameByAlias.put(alias, 'balu.' + roles.get(alias)[0].toLowerCase() + '.' + orgSuffix + '@itat-demo.example.com');
}
Set<String> existing = new Set<String>();
for (User u : [SELECT Username FROM User WHERE Username IN :usernameByAlias.values()]) {
    existing.add(u.Username);
}

Database.DMLOptions options = new Database.DMLOptions();
options.EmailHeader.triggerUserEmail = true; // welcome email with a set-password link

List<User> newUsers = new List<User>();
for (String alias : roles.keySet()) {
    String username = usernameByAlias.get(alias);
    if (existing.contains(username)) {
        continue;
    }
    User u = new User(
        FirstName = 'Balu',
        LastName = roles.get(alias)[0],
        Alias = alias,
        Username = username,
        Email = inbox,
        ProfileId = profileId,
        TimeZoneSidKey = UserInfo.getTimeZone().getID(),
        LocaleSidKey = UserInfo.getLocale(),
        LanguageLocaleKey = 'en_US',
        EmailEncodingKey = 'UTF-8'
    );
    u.setOptions(options);
    newUsers.add(u);
}
insert newUsers;

// permission sets and group membership (both setup objects, so same transaction is fine)
Map<String, Id> permSetIds = new Map<String, Id>();
for (PermissionSet ps : [SELECT Id, Name FROM PermissionSet WHERE Name LIKE 'ITAT_%']) {
    permSetIds.put(ps.Name, ps.Id);
}
Map<String, Id> userIds = new Map<String, Id>();
for (User u : [SELECT Id, Alias, Username FROM User WHERE Username IN :usernameByAlias.values()]) {
    userIds.put(u.Alias, u.Id);
}
Set<String> assigned = new Set<String>();
for (PermissionSetAssignment psa : [
    SELECT AssigneeId, PermissionSetId FROM PermissionSetAssignment
    WHERE AssigneeId IN :userIds.values() AND PermissionSetId IN :permSetIds.values()
]) {
    assigned.add(psa.AssigneeId + '|' + psa.PermissionSetId);
}
List<PermissionSetAssignment> assignments = new List<PermissionSetAssignment>();
for (String alias : userIds.keySet()) {
    Id permSetId = permSetIds.get(roles.get(alias)[1]);
    if (!assigned.contains(userIds.get(alias) + '|' + permSetId)) {
        assignments.add(new PermissionSetAssignment(AssigneeId = userIds.get(alias), PermissionSetId = permSetId));
    }
}
insert assignments;

Id itStaff = [SELECT Id FROM Group WHERE DeveloperName = 'IT_Staff' LIMIT 1].Id;
List<GroupMember> members = new List<GroupMember>();
for (String alias : new List<String>{ 'bsysadm', 'bitadm' }) {
    if ([SELECT COUNT() FROM GroupMember WHERE GroupId = :itStaff AND UserOrGroupId = :userIds.get(alias)] == 0) {
        members.add(new GroupMember(GroupId = itStaff, UserOrGroupId = userIds.get(alias)));
    }
}
insert members;

for (String alias : roles.keySet()) {
    System.debug(LoggingLevel.INFO, roles.get(alias)[1] + ' login: ' + usernameByAlias.get(alias));
}
