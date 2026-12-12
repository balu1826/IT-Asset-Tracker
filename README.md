# IT Asset Tracker

IT asset lifecycle management on the Salesforce platform: track every asset
from purchase to disposal, who holds it, its repairs and its warranty.

Built with custom objects, Apex (trigger handler pattern, bulkified, tested),
Lightning Web Components, Flows, SOQL and DML. Deployed to the org by GitHub
Actions.

## Lifecycle

```
In Procurement -> Available <-> Assigned
                  Available/Assigned -> In Repair -> Available
                  Assigned -> Lost -> Available
                  Available/In Repair/Lost -> Retired -> Disposed
```

The allowed moves live in the `Asset_Transition__mdt` custom metadata type,
so they can change without code.

## Data model

| Object | One record is |
| --- | --- |
| `IT_Asset__c` | One physical or software asset |
| `Employee__c` | A person who can hold assets, linked to their login |
| `Asset_Assignment__c` | One period an employee held an asset |
| `Asset_Request__c` | A request for an asset, logged by IT |
| `Maintenance_Record__c` | One repair, upgrade or inspection |
| `Vendor__c` | A supplier or repair shop |
| `Asset_History__c` | Audit row for every status change |

## Roles

| Permission set | For |
| --- | --- |
| `ITAT_Employee` | Employees: see the assets they hold and each one's history, raise and cancel their own requests, report a fault |
| `ITAT_IT_Admin` | Day-to-day IT work: assets, employees, requests, repairs |
| `ITAT_System_Admin` | Everything, plus approvals, disposal and deletes |

Assets, employees and requests are Private. Employees see a request because
they own it, and an asset because Apex shares it with them while they hold it.
IT and System Admins see everything through View All. Approvals, disposal and
lifecycle actions are custom permissions that Apex checks.

## Deploying

- Every pull request runs `.github/workflows/validate.yml`.
- Every merge to `main` runs `.github/workflows/deploy.yml`.
- One-time org connection setup: [docs/org-connection.md](docs/org-connection.md).
- After the first deploy, run **Load sample data** from the Actions tab to get
  25 demo assets spread across every status (`scripts/apex/sample-data.apex`).
- The deploy also schedules the daily reminder job (7 AM org time). It creates
  a task for IT when a warranty ends in 30 days, and for an overdue loan it
  creates a task and emails the employee (on day 1, then every 7 days).

## Project layout

Standard SFDX project. Metadata lives in `force-app/main/default`.
