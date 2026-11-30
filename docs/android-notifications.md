# EnableWork+ Android notification delivery

Supabase owns the app accounts, invitations, applications and private notification inbox. The bell works independently of Android notification permission. The Android app uses Firebase Cloud Messaging (FCM) to show a generic notification while it is in the background or closed. Tapping it opens the signed-in recipient's inbox. Each phone opts in separately.

## Configure delivery

1. In a project controlled by the EnableWork+ team, register an Android application with package `com.enableworkplus.enablework_plus`. Download the Android client configuration to `mobile/android/app/google-services.json`. The existing Flutter build applies the Google Services plugin when that file is present. Rebuild and install the app after adding it.
2. Enable the Firebase Cloud Messaging HTTP v1 API. Provide the sender with the permission to send FCM messages in that project. Store its service account JSON in the Supabase Edge Function secret `FCM_SERVICE_ACCOUNT_JSON`. Store a random high-entropy bearer secret in `PUSH_DISPATCH_SECRET`. Keep the service account JSON and dispatcher secret in server-side secret storage.
3. After the project’s deployment approval, apply the ordered migrations to the existing Supabase project and deploy `deliver-android-notifications`. The function uses the Supabase-provided URL and service-role key for the delivery queue.
4. In Supabase Cron, schedule an HTTP POST every minute to `https://<project-ref>.supabase.co/functions/v1/deliver-android-notifications`. Set the Authorization header to `Bearer <PUSH_DISPATCH_SECRET>` using a Vault-backed secret. Use a request timeout of at least 40 seconds. Each run handles up to 20 phone deliveries. HTTP 503 indicates that a delivery needs retry or the sender configuration is unavailable.
5. On the signed-in Android device, open Notifications → Enable phone alerts and allow the Android permission. Send a test invitation to this account while the app is open and check the bell. Background the app, send a second invitation for another job, and tap the notification from the Android tray. Confirm it opens the recipient’s inbox. Repeat with an application status update and verify the corresponding application opens.

Queue entries are created in the same transaction as inbox updates, for phones already registered at the time. The dispatcher checks current account status, read state and invitation status before leasing a batch. It retries temporary failures and removes tokens reported unregistered. Notifications older than seven days expire from the delivery queue. Android can defer delivery; after a force-stop in Android Settings, open the app again.

[Firebase Android message handling](https://firebase.google.com/docs/cloud-messaging/flutter/receive-messages) · [Firebase HTTP v1](https://firebase.google.com/docs/cloud-messaging/send/v1-api) · [Supabase scheduled functions](https://supabase.com/docs/guides/functions/schedule-functions)
