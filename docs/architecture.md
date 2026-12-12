# Architecture

## Layers

```mermaid
flowchart TB
    subgraph UI["User interface"]
        LWC["LWC: assetLifecycleActions, assetTimeline,<br/>heldAssets, assetDashboard"]
        SF["Screen flows: Review Asset Request,<br/>Return Asset (quick actions)"]
        STD["Standard record pages, list views,<br/>reports and dashboard"]
    end
    subgraph CTRL["Entry points (with sharing)"]
        C["AuraEnabled controllers"]
        INV["AssetLifecycleInvocable<br/>(called by flows)"]
        JOBS["ITAssetDailyJobs (Schedulable)<br/>WarrantyExpiryBatch, OverdueReturnBatch"]
    end
    subgraph SVC["Business logic"]
        LS["AssetLifecycleService<br/>(every status change)"]
        RULES[("Asset_Transition__mdt<br/>allowed moves")]
        SEL["AssetSelector<br/>(SOQL, FOR UPDATE)"]
    end
    subgraph TRG["Triggers (one per object, no logic)"]
        TH["TriggerHandler base class<br/>+ 5 handlers"]
        HW["AssetHistoryWriter<br/>(audit rows)"]
        SH["AssetSharingService<br/>(Apex managed sharing)"]
    end
    subgraph DATA["Custom objects"]
        O["IT_Asset__c, Employee__c, Asset_Assignment__c,<br/>Asset_Request__c, Maintenance_Record__c,<br/>Vendor__c, Asset_History__c"]
    end
    LWC --> C
    SF --> INV
    C --> LS
    INV --> LS
    LS --> RULES
    LS --> SEL
    LS --> O
    O --> TH
    TH --> HW
    TH --> SH
    JOBS --> O
    STD --> O
```

## How one lifecycle action flows through the code

Example: IT assigns a laptop to an employee from the asset page.

1. `assetLifecycleActions` asks `AssetLifecycleController.getAssetActions` which
   buttons to show. The answer comes from `Asset_Transition__mdt` for the
   asset's current status, filtered by the user's custom permissions.
2. The user picks **Assign**. `lifecycleActionModal` collects the employee and
   expected return date, then calls `AssetLifecycleController.runAction`.
3. `AssetLifecycleService.execute`:
   - checks the `ITAT_Manage_Assets` custom permission
   - sets a savepoint
   - locks the asset rows with `SELECT ... FOR UPDATE` so two admins cannot
     assign the same laptop at the same moment
   - checks the move is allowed by the metadata rules
   - creates the `Asset_Assignment__c` and updates the asset with user-mode DML
     (`insert as user` / `update as user`), so field and object security apply
   - rolls everything back if any part fails
4. Triggers fire:
   - `ITAssetTriggerHandler` writes an `Asset_History__c` row and refuses status
     changes that did not come through the service
   - `AssetAssignmentTriggerHandler` shares the asset with the employee's
     login (Apex managed sharing, reason `Assigned_Employee__c`)
5. The record-triggered flow `Notify_Employee_On_Assignment` emails the
   employee. Its fault path means a mail failure never blocks the assignment.
6. The LWC calls `notifyRecordUpdateAvailable` and `refreshApex`, so the page
   and the timeline update without a reload.

## Security model

| Layer | What it does |
| --- | --- |
| Org-wide defaults | Assets, employees and requests are Private. Assignments, repairs and history follow their asset. Vendors are public read/write. |
| Permission sets | `ITAT_Employee`, `ITAT_IT_Admin`, `ITAT_System_Admin` grant object and field access, Apex classes, tabs and the app. |
| Custom permissions | `ITAT_Manage_Assets`, `ITAT_Approve_Requests`, `ITAT_Dispose_Assets`. Checked in Apex (`FeatureManagement.checkPermission`), in validation rules (`$Permission`) and in LWC (`@salesforce/customPermission`) to hide buttons. |
| Sharing | IT staff see all records through the `IT_Staff` public group and sharing rules. Employees see an asset only while they hold it (Apex managed sharing, removed on return) and their own Employee record. |
| Apex | Controllers are `with sharing` and query `WITH USER_MODE`. Only the history writer and sharing service run `without sharing`, because employees must not be able to write audit rows or share records themselves. |

The UI only hides things. Every rule is enforced again on the server, so a
user calling the API directly gets the same answer.

## Why these choices

| Decision | Reason |
| --- | --- |
| Transitions in custom metadata | Admins can change the lifecycle without a code deploy, and the rules deploy with the code. |
| One service for all status changes | The LWC, flows, and batch jobs all go through the same checks, so there is one place to test. |
| Screen flow + validation rule for approvals, not a classic approval process | An approval process locks the record, which would stop the employee cancelling their own request. |
| Unique `Active_Key__c` on assignments | A database-level backstop: even if two transactions get past the lock, only one active assignment per asset can exist. |
| Trigger handler with bypass | Keeps triggers logic-free, makes the order of operations clear, and lets tests and data loads switch handlers off. |
| Batch jobs create tasks, not just emails | Emails can be turned off in an org; tasks always show up in IT's to-do list. |
