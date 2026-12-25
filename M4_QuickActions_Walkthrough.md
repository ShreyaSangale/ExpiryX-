# ExpiryX — Milestone 4 Walkthrough: Quick Actions & Future Extensions

## 1. Scope & Regression Prevention
Milestone 4 completes the ExpiryX roadmap with quick status actions, validated inventory lifecycle transitions (`active`, `used`, `expired`, `discarded`), and modular, replaceable extension interfaces for future barcode scanning and OCR expiry extraction.

- **Preserved**: All Milestone 1 (Auth & CRUD), Milestone 2 (Home Dashboard, urgency classification, timezone math, category filters, search, Supabase Realtime), and Milestone 3 (reminder preferences, local scheduling, FCM integration, Edge Function checker) functionality remains intact.

---

## 2. Quick Actions & Status Lifecycle Management

### Validated Status State Machine (`ItemStatus`, `ItemStatusTransitionValidator`)
- Supported statuses: `active`, `used`, `expired`, `discarded`.
- Allowed transitions:
  - `active -> used`, `active -> discarded`, `active -> expired`
  - `expired -> discarded`, `expired -> used`
- Terminal states (`used`, `discarded`) reject all further transitions, and `expired -> active` and same-state transitions are rejected consistently in:
  - Client UI (`ItemStatusActions`)
  - Riverpod state (`ItemsController.updateItemStatus`)
  - Repository (`SupabaseItemRepository.updateItemStatus`)
  - PostgreSQL (`supabase/migrations/005_status_transitions_and_history.sql` constraint & `trg_items_validate_status_transition` trigger)

### Dashboard & Details Quick Actions (`DashboardItemCard`, `ItemDetailsScreen`, `ItemStatusActions`)
- **Mark Used**: Validates transition, updates status in Supabase, removes item from active Dashboard sections immediately, and cancels all pending local alerts via `NotificationCoordinator`.
- **Mark Discarded**: Displays a confirmation dialog (`Discard Item`) before executing the destructive disposal, then updates status in Supabase, removes item from active Dashboard sections, and cancels pending local alerts.
- **Cross-Device Sync**: Supabase Realtime (`postgres_changes`) propagates status updates to other signed-in devices, removing completed/discarded items from their Dashboards and rescheduling active reminders only.

---

## 3. Modular Future Extension Points

### Barcode Scanning Interface (`lib/features/scanning/barcode/`)
- `BarcodeScannerService` + `StubBarcodeScannerService` (`barcodeScannerServiceProvider`) prepare:
  - `isSupported()` / `captureBarcode()` -> `BarcodeCaptureResult`
  - `identifyProduct(String barcode)` -> `BarcodeProductLookupResult` (supports local/offline catalog without requiring an external product API yet)
  - `scanAndPrepareDraft()` -> `BarcodeItemDraft`, enforcing product name and expiry-date entry before creating an `ItemInput`.

### OCR Expiry Extraction Interface (`lib/features/scanning/ocr/`)
- `ExpiryOcrService` + `StubExpiryOcrService` (`expiryOcrServiceProvider`) + `OcrDateNormalizer` prepare:
  - `captureProductLabel()` -> `CapturedLabelImage`
  - `extractExpiryDate(CapturedLabelImage)` -> `OcrExtractionResult`
  - `normalizeExtractedDate(String)` / `OcrDateNormalizer.normalize(...)` supporting `YYYY-MM-DD`, `DD/MM/YYYY`, `DD-MM-YYYY`, `DD MMM YYYY`, `MM/YYYY`, and `MMM YYYY`.
  - `OcrItemConfirmationDraft` enforcing explicit user confirmation (`confirm()`) before converting to `ItemInput`.

---

## 4. Documented Test Evidence

Executed after all Milestone 4 code and test edits:

### Static Analysis
```bash
flutter analyze --no-pub
```
Observed output:
```text
Analyzing ExpiryX...
No issues found! (ran in 13.4s)
```

### Full Automated Test Suite (Milestones 1–4)
```bash
flutter test --no-pub
```
Observed output: **55 / 55 tests passed (`All tests passed!`, 0 failed, 0 skipped)** in ~15s:
- `test/core/validators_test.dart` (9 tests): required fields & expiry date validation.
- `test/features/items/expiry_classifier_test.dart` (10 tests): boundary days (`-1`, `0`, `1`, `3/4`, `7/8`), timezone offsets, `used`/`discarded` exclusion, urgency sorting, category filters, and search.
- `test/features/items/item_model_test.dart` (4 tests): JSON parsing, invalid date checks, status parsing & serialization.
- `test/features/items/item_status_transition_test.dart` (4 tests): all 4 statuses, valid/invalid transition validation, and `expired` vs `used`/`discarded` dashboard classification.
- `test/features/items/items_controller_test.dart` (4 tests): Riverpod CRUD, dashboard sync, `Mark Used` / `Mark Discarded` + notification cancellation + invalid transition rejection, and cross-device Realtime status sync.
- `test/features/items/supabase_item_repository_test.dart` (6 tests): unauthenticated guards, CRUD HTTP behavior, RLS `42501` mapping, and `updateItemStatus` transition validation before PATCH.
- `test/features/notifications/notification_schedule_calculator_test.dart` (8 tests): 7/3/1-day, expiry-day, expired alerts, non-medical copy, suppression, idempotency deduplication, updated expiry dates, and timezone boundaries.
- `test/features/notifications/notification_coordinator_test.dart` (2 tests): notification lifecycle orchestration & `DeliveredAlertStore`.
- `test/features/scanning/scanning_interfaces_test.dart` (4 tests): Barcode & OCR stubs, provider overrides, `OcrDateNormalizer`, and mandatory confirmation/expiry-date checks.
- `test/widget_test.dart` (4 tests): config missing fallback, M1 auth/validation/CRUD, M2 Dashboard sections/badges/filters/search, M3 Reminder Settings + Mark Used cancellation, and M4 Dashboard quick `Mark Used` & confirmed `Mark Discarded` with reminder cancellation.
