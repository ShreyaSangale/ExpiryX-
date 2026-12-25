# ExpiryX — Milestone 1 Walkthrough: Project Setup & CRUD

## 1. Scope & Guardrails Verification
Milestone 1 establishes the ExpiryX Flutter architecture, Supabase PostgreSQL schema with Row Level Security (RLS), Supabase Authentication foundation, Riverpod state management, GoRouter navigation, and full CRUD UI/tests for tracked items.

- **In Scope (Completed)**: Project structure, Android branding (`ExpiryX`), Supabase connectivity (`--dart-define` / `--dart-define-from-file`), `items` table & RLS migration, Sign-In / Sign-Up / Sign-Out foundation, Items List, Add Item, Item Details, Edit Item, Delete Item confirmation, validation, error handling, unit/repository/widget tests.
- **Out of Scope (Preserved for Later Milestones)**: Notification scheduling/FCM, expiry dashboard classification (`Active` / `Expiring Soon` / `Expired`), search/category filtering, `Used` / `Discarded` status workflows, barcode/OCR scanning.

---

## 2. Database Schema & Row Level Security
Migration file: [supabase/migrations/001_create_items_table.sql](supabase/migrations/001_create_items_table.sql)

- **Table**: `public.items`
  - `id` (`uuid`, PK, `gen_random_uuid()`)
  - `user_id` (`uuid`, not null, default `auth.uid()`, FK -> `auth.users(id) on delete cascade`)
  - `name` (`text`, not null, non-blank `1..120` chars)
  - `category` (`text`, not null, `check (category in ('Food', 'Medicine', 'Other'))`)
  - `expiry_date` (`date`, not null)
  - `quantity` (`integer`, not null, default `1`, `check (quantity > 0)`)
  - `notes` (`text`, nullable, `<= 1000` chars)
  - `created_at`, `updated_at` (`timestamptz`, auto-updated via trigger `trg_items_updated_at`)
- **Index**: `items_user_id_expiry_date_idx` on `(user_id, expiry_date asc)`
- **RLS Policies** (`authenticated` role, `auth.uid() = user_id`):
  - `items_select_own` (`SELECT`)
  - `items_insert_own` (`INSERT`)
  - `items_update_own` (`UPDATE`)
  - `items_delete_own` (`DELETE`)

---

## 3. Application Walkthrough

1. **Startup & Configuration Guard (`lib/main.dart`, `lib/core/config/app_config.dart`)**
   - Reads `SUPABASE_URL` and `SUPABASE_PUBLISHABLE_KEY` (or `SUPABASE_ANON_KEY`) from compile-time `--dart-define` / `--dart-define-from-file`.
   - Never hardcodes credentials and never accepts a service-role key.
   - If environment variables are absent, `GoRouter` routes to `ConfigRequiredScreen` (`/config-required`) showing the exact launch command.

2. **Authentication Foundation (`lib/features/auth/`)**
   - `SupabaseAuthRepository` wraps `SupabaseClient.auth` for email/password sign-in, registration, session stream, and sign-out.
   - Unauthenticated users are automatically redirected to `/auth` (`AuthScreen`).

3. **Items List (`/items`)**
   - `ItemsListScreen` watches `itemsControllerProvider` (`AsyncNotifier<List<Item>>`) and displays saved items ordered by `expiry_date`, with empty, loading, pull-to-refresh, and retryable error states.

4. **Create Item (`/items/add`)**
   - `AddItemScreen` renders the shared `ItemForm` widget with validation for product name, category (`Food`, `Medicine`, `Other`), expiry date (`YYYY-MM-DD` text + Material date picker, rejecting past/invalid dates), quantity (`> 0`), and optional notes.
   - Submits through `ItemsController.createItem` -> `SupabaseItemRepository.createItem`.

5. **Item Details (`/items/:id`)**
   - `ItemDetailsScreen` loads the item via `itemByIdProvider(id)` (using cached state or `getItemById`) and shows all persisted fields alongside Edit and Delete actions.

6. **Edit Item (`/items/:id/edit`)**
   - `EditItemScreen` pre-fills `ItemForm` with existing item values and updates Supabase via `ItemsController.updateItem` -> `SupabaseItemRepository.updateItem`.

7. **Delete Item**
   - Triggered from `ItemDetailsScreen` via a confirmation `AlertDialog`, calling `ItemsController.deleteItem` -> `SupabaseItemRepository.deleteItem` and returning to `/items`.

---

## 4. Documented Test Evidence

Executed after all Milestone 1 code edits:

### Static Analysis
Command:
```bash
flutter analyze --no-pub
```
Observed output:
```text
Analyzing ExpiryX...
No issues found! (ran in 15.7s)
```

### Automated Test Suite
Command:
```bash
flutter test --no-pub
```
Observed output: **20 tests passed (0 failed, 0 skipped)** in ~10s:
- `test/core/validators_test.dart` (9 tests): required item name/quantity/email/password validation; missing, malformed, impossible (`2026-02-30`, `2026-02-29`), past, valid, and >50-year expiry date checks.
- `test/features/items/items_controller_test.dart` (1 test): Riverpod `ItemsController` initial load, create, fetch by ID, edit, and delete state synchronization.
- `test/features/items/item_model_test.dart` (3 tests): `Item.fromJson`, `FormatException` on invalid `expiry_date`, and `ItemInput` insert/update JSON serialization.
- `test/features/items/supabase_item_repository_test.dart` (5 tests): `SupabaseItemRepository` against `SupabaseClient` + local mock HTTP server verifying unauthenticated guard, pre-request input/past-date validation, `createItem` POST payload, `getItems`/`getItemById` retrieval, RLS/not-found errors on `updateItem`/`deleteItem`, and PostgreSQL `42501` RLS error mapping.
- `test/widget_test.dart` (2 tests): Missing Supabase config screen rendering, and full UI flow covering `AuthScreen` validation & sign-in, `AddItemScreen` required-field & past-date validation + item creation, `ItemDetailsScreen` inspection, `EditItemScreen` update, and delete confirmation dialog.
