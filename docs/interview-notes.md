# Talking about this project in an interview

## The 30-second pitch

> I built an IT asset lifecycle app on Salesforce. It tracks every laptop,
> phone and licence from purchase to disposal: who holds it, its repairs, its
> warranty and its book value. There are three roles, and an employee can open
> any asset they hold and see its full history, so they know if it is new or
> used. All status changes go through one Apex service driven by custom
> metadata, it is fully bulkified and tested, and GitHub Actions deploys it to
> the org with JWT auth.

## Questions you are likely to get, and where the answer is in the code

**How do you stop two admins assigning the same laptop at once?**
`AssetSelector.lockAssets` uses `SELECT ... FOR UPDATE`, so the second
transaction waits. As a backstop, `Asset_Assignment__c.Active_Key__c` is a
unique field holding the asset Id while the assignment is open, so the database
itself refuses a second active assignment. `AssetLifecycleService.friendlyMessage`
turns that `DUPLICATE_VALUE` error into a readable message.

**How is it bulkified?**
`AssetLifecycleService.execute` takes a list of requests and does one query per
object and one DML per object, whatever the list size. `AssetLifecycleServiceTest.bulkAssignOf200AssetsUsesFewQueries`
assigns 200 assets and checks the query count.

**Why custom metadata for the lifecycle?**
`Asset_Transition__mdt` holds the allowed moves (for example `Assigned|Return`
goes to `Available`). Admins can change the lifecycle without code, the LWC
reads the same rules to decide which buttons to show, and the rules deploy with
the code.

**How did you implement role-based access?**
Profiles stay minimal and permission sets carry access. Org-wide defaults are
Private. IT staff see everything through a public group and sharing rules;
employees see an asset only while they hold it, through Apex managed sharing
that `AssetSharingService` adds on assign and removes on return. Sensitive
actions are custom permissions checked in Apex, validation rules and the LWC.
The UI only hides; the server always checks again.

**`with sharing` vs `without sharing`?**
Controllers are `with sharing` and use `WITH USER_MODE` / `as user` DML.
Only `AssetHistoryWriter` and `AssetSharingService` are `without sharing`,
because an employee must never be able to write audit rows or share records,
but the system must do it on their behalf.

**Why a trigger framework?**
One logic-free trigger per object calls a handler that extends `TriggerHandler`.
It fixes the order of operations, prevents recursion, and allows a bypass for
data loads and tests (`TriggerHandlerTest`).

**Why not a standard approval process?**
It locks the record, so the employee could not cancel their own request. A
screen flow (`Review_Asset_Request`) plus a validation rule that needs the
`ITAT_Approve_Requests` permission gives the same control without the lock.

**What happens if email is turned off?**
Record-triggered flows have fault paths, and the batch jobs wrap
`Messaging.sendEmail` in try/catch and always create a Task for IT, so a mail
failure never rolls back business data.

**How do you test security?**
`TestDataFactory.createRoleUsers` creates one user per permission set, and
`AssetSecurityTest` uses `System.runAs` to prove an employee cannot see an
asset they don't hold, cannot approve, and that IT admins cannot dispose.

**How is it deployed?**
Every PR runs a validation deploy (`validate.yml`), every merge to `main`
deploys with `RunLocalTests` (`deploy.yml`). Auth uses the JWT bearer flow:
GitHub holds a private key, Salesforce holds the matching certificate in an
External Client App, so no password is stored anywhere.

## Numbers worth remembering

- 7 custom objects, 12 lifecycle rules, 3 permission sets, 3 custom permissions
- 19 Apex classes, 5 triggers, 6 test classes plus a test data factory, 6 LWCs plus a shared utils module
- 4 flows, 2 quick actions, 4 reports, 1 dashboard, 2 scheduled batch jobs
