# ExpiryX — Milestone 3 Walkthrough: Expiry Reminder & Notification System

## 1. Scope & Guardrails Verification
Milestone 3 adds a dual local + server-side expiry notification pipeline on top of Milestones 1 and 2 while keeping all notification logic isolated in `lib/features/notifications/` and `supabase/functions/expiry-checker/`.

- **Preserved**: Milestone 1 auth & CRUD, Milestone 2 Dashboard classification, urgency sorting, category filters, search, and Supabase Realtime sync.
- **Guardrails Respected**: No barcode/OCR scanning, notification logic kept in dedicated services, zero server credentials in `lib/` or version control, and strict adherence to Milestone 3 scope.

---

## 2. Reminder Preferences & Timezone Architecture

### User Configuration (`NotificationPreferences` + `NotificationSettingsScreen`)
Accessible from the Dashboard AppBar bell icon (`/settings/notifications`), users can configure:
- `7 days before expiry` (`remind_7_days`)
- `3 days before expiry` (`remind_3_days`)
- `1 day before expiry` (`remind_1_day`)
- `On expiry day` (`remind_on_expiry_day`)
- `Expired-item alerts` (`remind_expired`)
- `Timezone` (IANA timezone identifier, e.g. `Asia/Kolkata`, `America/Los_Angeles`, `UTC`)
- `Daily Reminder Time` (`reminder_hour`, `reminder_minute`, default `09:00`)

Preferences are stored in `public.notification_preferences` (RLS-protected by `auth.uid() = user_id`) and cached locally via `SharedPreferences` in `SupabaseNotificationPreferencesRepository` so offline devices still evaluate schedules accurately.

### Remaining-Days & Schedule Calculation (`NotificationScheduleCalculator`)
- Converts current UTC instant into the user's configured IANA timezone via `timezone` (`tz.TZDateTime.from(now.toUtc(), location)`).
- Calculates remaining calendar days between `expiry_date` and the user's configured calendar today.
- Computes deterministic 32-bit local notification IDs per `(item_id, alert_type)` so rescheduling on `expiry_date` edits overwrites cleanly without orphan notifications.
- Generates informative, non-medical notification copy:
  - 3 days before: `"Your <name> expires in 3 days."`
  - 1 day before: `"Your <name> expires tomorrow."`
  - Expiry day: `"Your <name> expires today."`
  - Expired: `"An item in your inventory has expired."`

---

## 3. Local Notification Pipeline (`FlutterLocalNotificationService` & `NotificationCoordinator`)
- **Android Manifest & Build Config**:
  - Enabled Java core library desugaring in `android/app/build.gradle.kts`.
  - Added `POST_NOTIFICATIONS`, `RECEIVE_BOOT_COMPLETED`, and `SCHEDULE_EXACT_ALARM` permissions plus `ScheduledNotificationReceiver` and `ScheduledNotificationBootReceiver` in `android/app/src/main/AndroidManifest.xml` for device restart rescheduling.
  - Falls back cleanly to `AndroidScheduleMode.inexactAllowWhileIdle` if exact alarms are not granted on Android 14+.
- **Lifecycle Hooks (`NotificationCoordinator`)**:
  - Item creation -> schedules eligible alerts.
  - Item edit / updated `expiry_date` -> cancels prior IDs for the item and schedules updated dates/times.
  - Item marked **Used** or **Discarded** (`ItemDetailsScreen`) -> immediately cancels all 5 local alert IDs for that item.
  - Item deletion or user sign-out -> cancels item/all local alerts.
  - App resume / preference or timezone change -> recalculates and reschedules active inventory.

---

## 4. Server-Side Scheduled Checker & Push Integration

### Database Schema (`supabase/migrations/003_notifications_schema.sql`)
- `public.notification_preferences`: User lead-time toggles, configured IANA timezone, and reminder time (RLS enabled).
- `public.device_tokens`: User FCM/APNs registration tokens, platform, timezone, and `is_active` flag (RLS enabled).
- `public.sent_notifications`: Server audit ledger with `unique (idempotency_key)` (`<item_id>:<alert_type>:<expiry_date>`), `channel` (`fcm`, `apns`, `local`), `status` (`sent`, `skipped`, `failed`), and RLS `SELECT` for item owners.

### Edge Function (`supabase/functions/expiry-checker/`)
- `index.ts` + `scheduler_logic.ts`:
  - Verifies authorization against `CRON_SECRET` or `SUPABASE_SERVICE_ROLE_KEY`.
  - Queries eligible `active` items, loads user preferences and active `device_tokens`.
  - Evaluates remaining days in each user's configured timezone (`Intl.DateTimeFormat`) at/after their configured reminder time.
  - Checks `sent_notifications` by `idempotency_key` before dispatch, re-verifies `items.status === 'active'` right before sending, dispatches via **FCM HTTP v1** (Android + APNs payloads), deactivates `UNREGISTERED` tokens, and records every attempt in `sent_notifications`.
- Optional hourly cron trigger documented in `supabase/migrations/004_schedule_expiry_checker_cron.sql` using Supabase Vault secrets.

### Client Push & Deduplication (`PushNotificationService` & `DeliveredAlertStore`)
- Initializes `Firebase.initializeApp()` defensively (never crashes when `google-services.json` is absent in local/test builds).
- Registers FCM tokens into `device_tokens` and listens for `onTokenRefresh` and foreground/background messages.
- Uses `DeliveredAlertStore` (`SharedPreferences` idempotency keys) so duplicate local and foreground/delayed remote FCM alerts are suppressed.

---

## 5. Documented Test Evidence

Executed after all Milestone 3 edits:

### Static Analysis
```bash
flutter analyze --no-pub
```
Observed output:
```text
Analyzing ExpiryX...
No issues found! (ran in 16.2s)
```

### Automated Test Suite
```bash
flutter test --no-pub
```
Observed output: **44 / 44 tests passed (`All tests passed!`, 0 failed, 0 skipped)** in ~13s, including:
- `test/features/notifications/notification_schedule_calculator_test.dart` (8 tests): 7/3/1-day trigger timestamps, notification copy & non-medical assertions, disabled preference toggles, due expiry-day & expired-item alerts, `used`/`discarded` suppression, idempotency-key duplicate prevention, updated expiry-date recomputation, and `America/Los_Angeles` vs `Asia/Kolkata` timezone boundary calculations.
- `test/features/notifications/notification_coordinator_test.dart` (2 tests): lifecycle schedule/update/cancel/sign-out orchestration and `DeliveredAlertStore` persistence across sessions.
- `test/widget_test.dart` (4 tests): config missing fallback, Milestone 1 auth/validation/CRUD flow, Milestone 2 Dashboard classification/badges/filters/search, and Milestone 3 Reminder Settings save + `Mark Used` notification cancellation.
- Existing Milestone 1 & 2 unit/repository suites (`validators_test.dart`, `expiry_classifier_test.dart`, `item_model_test.dart`, `items_controller_test.dart`, `supabase_item_repository_test.dart`).
