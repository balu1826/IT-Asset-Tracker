# Connecting GitHub to the Salesforce org (JWT)

GitHub Actions logs in to the org with its own key instead of a password.
This is a one-time setup of about 10 minutes. Everything works from a phone
browser: open Salesforce, tap the browser menu and choose "Desktop site".

## How it works

1. A key pair is created: `server.key` (private, secret) and `server.crt`
   (a public certificate that can only check signatures).
2. Salesforce gets the certificate, inside an External Client App.
3. GitHub gets the private key, as a repository secret.
4. On each run, GitHub signs a short login request with the private key.
   Salesforce checks the signature with the certificate and returns a
   session that lasts only for that run.

No password is stored. Deleting the External Client App cuts GitHub off.

## Step 1: Create the External Client App in Salesforce

1. Setup > Quick Find: **App Manager** > **New External Client App**.
2. Name: `GitHub Deploy`. Contact email: yours.
3. Under **API (Enable OAuth Settings)**, tick **Enable OAuth**.
4. Callback URL: `http://localhost:1717/OauthRedirect` (required but unused).
5. OAuth scopes: **Manage user data via APIs (api)**,
   **Manage user data via Web browsers (web)**,
   **Perform requests at any time (refresh_token, offline_access)**.
6. Under **Flow Enablement**, tick **Enable JWT Bearer Flow** and upload
   `server.crt`.
7. Click **Create**, then **Edit**.
8. **Policies** tab > **OAuth Policies** > Permitted Users:
   **Admin approved users are pre-authorized**.
9. Under **App Policies**, select the **System Administrator** profile.
10. Save.

## Step 2: Copy the Consumer Key

1. Quick Find: **External Client App Manager** > `GitHub Deploy`.
2. **Settings** tab > **OAuth Settings** > **Consumer Key and Secret**.
3. Enter the code Salesforce emails you, then copy the **Consumer Key**.

## Step 3: Add three secrets in GitHub

Repo > Settings > Secrets and variables > Actions > New repository secret:

| Name | Value |
| --- | --- |
| `SF_CONSUMER_KEY` | The Consumer Key from step 2 |
| `SF_USERNAME` | Your Salesforce username (looks like an email) |
| `SF_JWT_KEY` | The full contents of `server.key`, including the BEGIN and END lines |

Then open the Actions tab, pick **Deploy**, and tap **Run workflow**.

## Revoking access

Delete or disable `GitHub Deploy` in External Client App Manager, and delete
the three secrets.
