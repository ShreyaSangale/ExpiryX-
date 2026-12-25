import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/errors/app_exception.dart';
import '../../domain/notification_preferences.dart';
import '../../domain/notification_schedule_calculator.dart';
import '../providers/notification_providers.dart';

/// Reminder lead-time, timezone, and schedule-time settings screen.
class NotificationSettingsScreen extends ConsumerStatefulWidget {
  const NotificationSettingsScreen({super.key});

  @override
  ConsumerState<NotificationSettingsScreen> createState() =>
      _NotificationSettingsScreenState();
}

class _NotificationSettingsScreenState
    extends ConsumerState<NotificationSettingsScreen> {
  NotificationPreferences? _draft;
  bool _isSaving = false;
  String? _errorMessage;

  static const List<String> _featuredTimezones = [
    'UTC',
    'Asia/Kolkata',
    'America/New_York',
    'America/Chicago',
    'America/Denver',
    'America/Los_Angeles',
    'Europe/London',
    'Europe/Berlin',
    'Asia/Tokyo',
    'Australia/Sydney',
  ];

  List<String> _timezoneChoices(String currentTimezone) {
    final all = NotificationScheduleCalculator.availableTimezones();
    final validSet = {...all, 'UTC'};
    final ordered = <String>{
      if (currentTimezone.isNotEmpty && validSet.contains(currentTimezone))
        currentTimezone,
      'UTC',
      ..._featuredTimezones.where(validSet.contains),
      ...all,
    };
    return ordered.toList();
  }

  Future<void> _pickReminderTime(NotificationPreferences current) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: current.reminderHour,
        minute: current.reminderMinute,
      ),
    );
    if (picked != null && mounted) {
      setState(() {
        _draft = current.copyWith(
          reminderHour: picked.hour,
          reminderMinute: picked.minute,
        );
      });
    }
  }

  Future<void> _requestPermissions() async {
    final granted = await ref
        .read(notificationPreferencesControllerProvider.notifier)
        .requestPermissions();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          granted
              ? 'Device notification permission enabled.'
              : 'Notification permission was denied in system settings.',
        ),
      ),
    );
  }

  Future<void> _save(NotificationPreferences current) async {
    setState(() {
      _isSaving = true;
      _errorMessage = null;
    });

    try {
      await ref
          .read(notificationPreferencesControllerProvider.notifier)
          .savePreferences(current);
      if (!mounted) return;
      setState(() {
        _isSaving = false;
        _draft = null;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Reminder preferences saved and schedules updated.'),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isSaving = false;
        _errorMessage = mapErrorMessage(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final prefsAsync = ref.watch(notificationPreferencesControllerProvider);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Reminder Settings'),
      ),
      body: prefsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(mapErrorMessage(error)),
          ),
        ),
        data: (savedPrefs) {
          final current = _draft ?? savedPrefs;
          final timezones = _timezoneChoices(current.timezone);
          final timeLabel = TimeOfDay(
            hour: current.reminderHour,
            minute: current.reminderMinute,
          ).format(context);

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (_errorMessage != null) ...[
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.errorContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    _errorMessage!,
                    style: TextStyle(color: theme.colorScheme.onErrorContainer),
                  ),
                ),
                const SizedBox(height: 16),
              ],
              Card(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                      child: Text(
                        'Alert Schedule',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    SwitchListTile(
                      key: const Key('pref_7_days_switch'),
                      title: const Text('7 days before expiry'),
                      subtitle: const Text('Early planning reminder'),
                      value: current.remind7Days,
                      onChanged: _isSaving
                          ? null
                          : (val) => setState(
                                () => _draft = current.copyWith(remind7Days: val),
                              ),
                    ),
                    SwitchListTile(
                      key: const Key('pref_3_days_switch'),
                      title: const Text('3 days before expiry'),
                      subtitle: const Text('High-urgency reminder'),
                      value: current.remind3Days,
                      onChanged: _isSaving
                          ? null
                          : (val) => setState(
                                () => _draft = current.copyWith(remind3Days: val),
                              ),
                    ),
                    SwitchListTile(
                      key: const Key('pref_1_day_switch'),
                      title: const Text('1 day before expiry'),
                      subtitle: const Text('Expires tomorrow reminder'),
                      value: current.remind1Day,
                      onChanged: _isSaving
                          ? null
                          : (val) => setState(
                                () => _draft = current.copyWith(remind1Day: val),
                              ),
                    ),
                    SwitchListTile(
                      key: const Key('pref_expiry_day_switch'),
                      title: const Text('On expiry day'),
                      subtitle: const Text('Remind on the day the item expires'),
                      value: current.remindOnExpiryDay,
                      onChanged: _isSaving
                          ? null
                          : (val) => setState(
                                () => _draft =
                                    current.copyWith(remindOnExpiryDay: val),
                              ),
                    ),
                    SwitchListTile(
                      key: const Key('pref_expired_switch'),
                      title: const Text('Expired-item alerts'),
                      subtitle: const Text(
                        'Notify when an active item passes its expiry date',
                      ),
                      value: current.remindExpired,
                      onChanged: _isSaving
                          ? null
                          : (val) => setState(
                                () => _draft =
                                    current.copyWith(remindExpired: val),
                              ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Timezone & Delivery Time',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<String>(
                        key: const Key('pref_timezone_dropdown'),
                        initialValue: timezones.contains(current.timezone)
                            ? current.timezone
                            : 'UTC',
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Timezone',
                          prefixIcon: Icon(Icons.public_outlined),
                        ),
                        items: timezones
                            .map(
                              (tzName) => DropdownMenuItem<String>(
                                value: tzName,
                                child: Text(
                                  tzName,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            )
                            .toList(),
                        onChanged: _isSaving
                            ? null
                            : (val) {
                                if (val != null) {
                                  setState(
                                    () => _draft =
                                        current.copyWith(timezone: val),
                                  );
                                }
                              },
                      ),
                      const SizedBox(height: 12),
                      ListTile(
                        key: const Key('pref_reminder_time_tile'),
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.schedule_outlined),
                        title: const Text('Daily Reminder Time'),
                        subtitle: Text(timeLabel),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: _isSaving
                            ? null
                            : () => _pickReminderTime(current),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              OutlinedButton.icon(
                key: const Key('request_notification_permission_button'),
                onPressed: _isSaving ? null : _requestPermissions,
                icon: const Icon(Icons.notifications_active_outlined),
                label: const Text('Enable Device Notifications'),
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                key: const Key('save_preferences_button'),
                onPressed: _isSaving ? null : () => _save(current),
                icon: _isSaving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.save_outlined),
                label: const Text('Save Reminder Preferences'),
              ),
            ],
          );
        },
      ),
    );
  }
}
