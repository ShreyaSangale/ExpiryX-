# ExpiryX Final Architecture Documentation

## 1. Overview
ExpiryX is an Android-focused Flutter expiry-tracking application engineered with a **feature-first layered repository architecture** backed by **Supabase** (PostgreSQL, Auth, Row Level Security, Realtime, and Edge Functions), **Riverpod** state management, **GoRouter** navigation, **flutter_local_notifications** + **timezone**, and **Firebase Cloud Messaging (FCM)**.

---

## 2. Layered Architecture

```text
Presentation (Screens, Widgets, Riverpod Notifiers)
        │
        ▼
Domain (Immutable Entities, Classifiers, Status State Machine, Pure Calculators)
        │
        ▼
Data (Abstract Repository Contracts -> Supabase / Local Cached Implementations)
        │
        ▼
Infrastructure (SupabaseClient, Local Notifications, FCM, SharedPreferences, Future Scanning)
```

### Core Infrastructure (`lib/core/`)
- **Config (`app_config.dart`)**: Reads `SUPABASE_URL` and `SUPABASE_PUBLISHABLE_KEY` / `SUPABASE_ANON_KEY` via `--dart-define` / `--dart-define-from-file`. Zero hardcoded secrets or service-role keys.
- **Routing (`app_router.dart`)**: `GoRouter` with reactive auth/configuration redirects (`/config-required`, `/auth`, `/items`, `/items/add`, `/items/:id`, `/items/:id/edit`, `/settings/notifications`).
- **Errors (`app_exception.dart`)**: Maps Supabase `AuthException`, `PostgrestException` (including RLS `42501` and constraint `23514`), and domain errors into safe user messages.
- **Validation & Formatting (`validators.dart`, `date_formatter.dart`)**: Strict `YYYY-MM-DD` calendar validation, required-field checks, and DST-safe date normalization.

### Feature Modules (`lib/features/`)
1. **Auth (`lib/features/auth/`)**
   - `AuthRepository` / `SupabaseAuthRepository` + `AuthController` managing sign-in, registration, session stream, and sign-out cleanup.
2. **Items & Dashboard (`lib/features/items/`)**
   - **CRUD & Sync**: `ItemRepository` / `SupabaseItemRepository` + `ItemsController` with Supabase Realtime (`postgres_changes` filtered by `user_id`) and automatic notification coordination.
   - **Expiry Classification**: `ExpiryClassifier` computes calendar-day differences in the user's timezone, classifies active items into `Expiring Soon` (`0d` Expires Today, `1..3d` High Urgency, `4..7d` Upcoming), `Active` (`>7d`), and `Expired` (`<0d`), sorts nearest expiry first, and hides `used`/`discarded` items.
   - **Status Lifecycle**: `ItemStatus` (`active`, `used`, `expired`, `discarded`) + `ItemStatusTransitionValidator` enforced identically in UI quick actions, repository calls, and PostgreSQL triggers.
3. **Notifications (`lib/features/notifications/`)**
   - **Pure Schedule Engine**: `NotificationScheduleCalculator` computes 7/3/1-day, expiry-day, and expired triggers in the user's configured IANA timezone with deterministic 32-bit notification IDs and shared `<item_id>:<alert_type>:<expiry_date>` idempotency keys.
   - **Local & Push Services**: `FlutterLocalNotificationService`, `PushNotificationService` (FCM with safe unconfigured fallback), `DeliveredAlertStore`, and `NotificationCoordinator`.
   - **Backend Checker (`supabase/functions/expiry-checker/`)**: Server-side scheduled Edge Function using `SUPABASE_SERVICE_ROLE_KEY` and FCM HTTP v1 credentials strictly in server environment variables, with `sent_notifications` idempotency ledger.
4. **Modular Scanning Extension Points (`lib/features/scanning/`)**
   - **Barcode (`BarcodeScannerService`, `StubBarcodeScannerService`, `BarcodeItemDraft`)**: Decoupled capture, product lookup, and draft preparation requiring expiry-date entry before saving.
   - **OCR (`ExpiryOcrService`, `StubExpiryOcrService`, `OcrDateNormalizer`, `OcrItemConfirmationDraft`)**: Decoupled label capture, expiry text extraction, date normalization, and mandatory user confirmation prior to persistence.

---

## 3. Database Migrations (`supabase/migrations/`)
1. `001_create_items_table.sql` — `public.items` table, constraints, `updated_at` trigger, and user-scoped RLS policies.
2. `002_add_item_status_and_realtime.sql` — `status` column and `supabase_realtime` publication.
3. `003_notifications_schema.sql` — `notification_preferences`, `device_tokens`, and `sent_notifications` with RLS.
4. `004_schedule_expiry_checker_cron.sql` — Hourly `pg_cron` + `pg_net` trigger via Supabase Vault secrets.
5. `005_status_transitions_and_history.sql` — Adds `expired` status constraint, `status_updated_at`, and PostgreSQL transition validation trigger.
