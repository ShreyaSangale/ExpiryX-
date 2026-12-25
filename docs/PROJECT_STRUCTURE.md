# ExpiryX Project Structure (Final — Milestones 1–4)

ExpiryX follows a feature-first, layered repository architecture built with **Flutter**, **Supabase**, **Riverpod**, **GoRouter**, **flutter_local_notifications**, and **Firebase Cloud Messaging**.

## Directory Overview

```text
ExpiryX/
├── android/                                # Android runner, desugaring, permissions & boot receivers
├── docs/
│   ├── FINAL_ARCHITECTURE.md               # Complete system & data-flow architecture
│   └── PROJECT_STRUCTURE.md                # Repository directory & module guide
├── supabase/
│   ├── functions/
│   │   └── expiry-checker/
│   │       ├── index.ts                    # Scheduled Supabase Edge Function (status check + FCM + ledger)
│   │       └── scheduler_logic.ts          # Timezone-aware alert evaluation & idempotency keys
│   └── migrations/
│       ├── 001_create_items_table.sql      # Items table, constraints, trigger, and RLS policies
│       ├── 002_add_item_status_and_realtime.sql # Item lifecycle status & Realtime publication
│       ├── 003_notifications_schema.sql    # notification_preferences, device_tokens & sent_notifications
│       ├── 004_schedule_expiry_checker_cron.sql # Optional hourly pg_cron trigger via Vault secrets
│       └── 005_status_transitions_and_history.sql # active/used/expired/discarded constraint & transition trigger
├── lib/
│   ├── main.dart                           # App entry point & conditional Supabase initialization
│   ├── app.dart                            # Root ExpiryX MaterialApp.router widget
│   ├── core/
│   │   ├── config/app_config.dart
│   │   ├── errors/app_exception.dart
│   │   ├── routing/app_router.dart
│   │   ├── supabase/supabase_provider.dart
│   │   ├── theme/app_theme.dart
│   │   ├── utils/
│   │   │   ├── date_formatter.dart
│   │   │   └── validators.dart
│   │   └── widgets/config_required_screen.dart
│   └── features/
│       ├── auth/
│       │   ├── data/
│       │   ├── domain/
│       │   └── presentation/
│       ├── items/
│       │   ├── data/
│       │   ├── domain/
│       │   │   ├── expiry_classifier.dart  # Calendar-timezone remaining days, urgency tiers & sorting
│       │   │   ├── item.dart
│       │   │   ├── item_category.dart
│       │   │   └── item_status.dart        # active, used, expired, discarded + transition validator
│       │   └── presentation/
│       │       ├── providers/
│       │       │   ├── dashboard_providers.dart
│       │       │   └── item_providers.dart
│       │       ├── screens/
│       │       │   ├── dashboard_screen.dart
│       │       │   ├── items_list_screen.dart
│       │       │   ├── add_item_screen.dart
│       │       │   ├── edit_item_screen.dart
│       │       │   └── item_details_screen.dart
│       │       └── widgets/
│       │           ├── dashboard_item_card.dart
│       │           ├── item_form.dart
│       │           ├── item_status_actions.dart
│       │           └── status_badge.dart
│       ├── notifications/
│       │   ├── data/
│       │   ├── domain/
│       │   ├── presentation/
│       │   └── services/
│       └── scanning/                       # Modular future extension points
│           ├── barcode/
│           │   ├── barcode_scan_result.dart
│           │   └── barcode_scanner_service.dart
│           ├── ocr/
│           │   ├── expiry_ocr_service.dart
│           │   ├── ocr_date_normalizer.dart
│           │   └── ocr_scan_result.dart
│           └── presentation/
│               └── scanning_providers.dart
├── test/
│   ├── core/validators_test.dart
│   ├── features/
│   │   ├── items/
│   │   │   ├── expiry_classifier_test.dart
│   │   │   ├── item_model_test.dart
│   │   │   ├── item_status_transition_test.dart
│   │   │   ├── items_controller_test.dart
│   │   │   └── supabase_item_repository_test.dart
│   │   ├── notifications/
│   │   │   ├── notification_coordinator_test.dart
│   │   │   └── notification_schedule_calculator_test.dart
│   │   └── scanning/
│   │       └── scanning_interfaces_test.dart
│   └── widget_test.dart
├── env.example.json
├── M1_CRUD_Walkthrough.md
├── M3_Notification_Walkthrough.md
├── M4_QuickActions_Walkthrough.md
└── pubspec.yaml
```
