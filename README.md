# ExpiryX

ExpiryX is an Android-first Flutter expiry-tracking application backed by Supabase PostgreSQL, Supabase Authentication, Riverpod, GoRouter, local notifications, and Firebase Cloud Messaging (FCM).

See [docs/PROJECT_STRUCTURE.md](docs/PROJECT_STRUCTURE.md), [docs/FINAL_ARCHITECTURE.md](docs/FINAL_ARCHITECTURE.md), [M1_CRUD_Walkthrough.md](M1_CRUD_Walkthrough.md), [M3_Notification_Walkthrough.md](M3_Notification_Walkthrough.md), and [M4_QuickActions_Walkthrough.md](M4_QuickActions_Walkthrough.md).

## Running Locally (Android)

### 1. Apply Supabase Database Migrations
Run the SQL migrations in order in your Supabase SQL Editor (or via Supabase CLI):
1. [supabase/migrations/001_create_items_table.sql](supabase/migrations/001_create_items_table.sql)
2. [supabase/migrations/002_add_item_status_and_realtime.sql](supabase/migrations/002_add_item_status_and_realtime.sql)
3. [supabase/migrations/003_notifications_schema.sql](supabase/migrations/003_notifications_schema.sql)
4. [supabase/migrations/005_status_transitions_and_history.sql](supabase/migrations/005_status_transitions_and_history.sql)

### 2. Configure Runtime Environment
Copy [env.example.json](env.example.json) to `env.json` (git-ignored) and fill in your Supabase project URL and anon/publishable key (never use a service-role key in the Flutter client):
```json
{
  "SUPABASE_URL": "https://your-project-ref.supabase.co",
  "SUPABASE_ANON_KEY": "your-supabase-anon-or-publishable-key"
}
```

### 3. Optional Push Notification Setup (FCM + Edge Function)
- **Android FCM**: Add `google-services.json` under `android/app/` and apply the Google Services Gradle plugin if enabling live FCM push delivery. (Without it, local scheduled notifications still work and Firebase initialization degrades safely.)
- **Scheduled Edge Function**: Deploy [supabase/functions/expiry-checker/index.ts](supabase/functions/expiry-checker/index.ts), configure server secrets (`SUPABASE_URL`, `SUPABASE_SERVICE_ROLE_KEY`, `CRON_SECRET`, and `FCM_SERVICE_ACCOUNT_JSON` or `FIREBASE_PROJECT_ID` / `FIREBASE_CLIENT_EMAIL` / `FIREBASE_PRIVATE_KEY`), and optionally schedule hourly runs via [supabase/migrations/004_schedule_expiry_checker_cron.sql](supabase/migrations/004_schedule_expiry_checker_cron.sql).

### 4. Run on Android
```bash
flutter pub get
flutter run --dart-define-from-file=env.json
```

## Verification

```bash
flutter analyze
flutter test
```
