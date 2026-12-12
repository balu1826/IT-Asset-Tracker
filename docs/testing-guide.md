# Testing by hand with the three logins

## One-time setup (all from GitHub on your phone)

1. Finish [org-connection.md](org-connection.md) and merge the PRs, so the deploy runs.
2. In the repo, open **Actions**, pick **Load sample data**, and tap **Run workflow**.
3. Then run **Create test users** the same way. You get three logins:

   | Login | Role |
   | --- | --- |
   | Balu SysAdmin | Everything, including approvals and disposal |
   | Balu ITAdmin | Day-to-day IT work |
   | Balu Employee | Sees only the assets they hold |

   Three welcome emails arrive at your org admin's email address. Each has a
   link to set that user's password. The usernames are in the workflow log and
   look like `balu.employee.xxxxx@itat-demo.example.com`.

Developer Edition has 3 Salesforce Platform licenses, which these users use.

## What to try

**As Balu Employee**
- The **IT Asset Tracker** app home shows **My assets**: a new laptop and a used monitor.
- Tap **History** on the monitor. The **Asset Timeline** shows it was bought two years ago and
  had an earlier owner. The laptop's timeline shows it is brand new.
- Tap **Report a problem** on an asset. IT gets a repair record.
- Raise an asset request. Try to approve it yourself: you can't, only cancel it.
- Try to open an asset you don't hold (paste its URL): access is refused.

**As Balu ITAdmin**
- The home page shows the dashboard and all requests.
- On an asset, the lifecycle panel shows only the moves allowed from its
  current status. Assign, return, send to repair, mark lost.
- **Dispose** does not appear: only System Admins can dispose.
- Open a request and use **Review Request**. Approving is refused, because
  approval needs the System Admin permission.

**As Balu SysAdmin**
- Approve the employee's request with **Review Request**, then assign them an
  asset. The employee gets an email.
- Retire an asset, then dispose of it.
- Open **Reports** > **IT Asset Reports**, and the **IT Operations** dashboard.

## Automated tests

- Apex: 6 test classes run on every deploy (`RunLocalTests`). They include
  bulk tests (200 records), role tests that run as each test user with
  `System.runAs`, and sharing tests.
- LWC: `npm run test:unit` runs the Jest tests.
