/// Per-user reminder preferences and timezone configuration for ExpiryX.
class NotificationPreferences {
  const NotificationPreferences({
    this.remind7Days = true,
    this.remind3Days = true,
    this.remind1Day = true,
    this.remindOnExpiryDay = true,
    this.remindExpired = true,
    this.timezone = 'UTC',
    this.reminderHour = 9,
    this.reminderMinute = 0,
  });

  factory NotificationPreferences.fromJson(Map<String, dynamic> json) {
    return NotificationPreferences(
      remind7Days: json['remind_7_days'] as bool? ?? true,
      remind3Days: json['remind_3_days'] as bool? ?? true,
      remind1Day: json['remind_1_day'] as bool? ?? true,
      remindOnExpiryDay: json['remind_on_expiry_day'] as bool? ?? true,
      remindExpired: json['remind_expired'] as bool? ?? true,
      timezone: (json['timezone']?.toString().trim().isNotEmpty ?? false)
          ? json['timezone'].toString().trim()
          : 'UTC',
      reminderHour: ((json['reminder_hour'] as num?)?.toInt() ?? 9).clamp(0, 23),
      reminderMinute:
          ((json['reminder_minute'] as num?)?.toInt() ?? 0).clamp(0, 59),
    );
  }

  final bool remind7Days;
  final bool remind3Days;
  final bool remind1Day;
  final bool remindOnExpiryDay;
  final bool remindExpired;
  final String timezone;
  final int reminderHour;
  final int reminderMinute;

  NotificationPreferences copyWith({
    bool? remind7Days,
    bool? remind3Days,
    bool? remind1Day,
    bool? remindOnExpiryDay,
    bool? remindExpired,
    String? timezone,
    int? reminderHour,
    int? reminderMinute,
  }) {
    return NotificationPreferences(
      remind7Days: remind7Days ?? this.remind7Days,
      remind3Days: remind3Days ?? this.remind3Days,
      remind1Day: remind1Day ?? this.remind1Day,
      remindOnExpiryDay: remindOnExpiryDay ?? this.remindOnExpiryDay,
      remindExpired: remindExpired ?? this.remindExpired,
      timezone: timezone ?? this.timezone,
      reminderHour: reminderHour ?? this.reminderHour,
      reminderMinute: reminderMinute ?? this.reminderMinute,
    );
  }

  Map<String, dynamic> toUpsertJson({required String userId}) {
    return {
      'user_id': userId,
      'remind_7_days': remind7Days,
      'remind_3_days': remind3Days,
      'remind_1_day': remind1Day,
      'remind_on_expiry_day': remindOnExpiryDay,
      'remind_expired': remindExpired,
      'timezone': timezone,
      'reminder_hour': reminderHour,
      'reminder_minute': reminderMinute,
    };
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is NotificationPreferences &&
        other.remind7Days == remind7Days &&
        other.remind3Days == remind3Days &&
        other.remind1Day == remind1Day &&
        other.remindOnExpiryDay == remindOnExpiryDay &&
        other.remindExpired == remindExpired &&
        other.timezone == timezone &&
        other.reminderHour == reminderHour &&
        other.reminderMinute == reminderMinute;
  }

  @override
  int get hashCode => Object.hash(
        remind7Days,
        remind3Days,
        remind1Day,
        remindOnExpiryDay,
        remindExpired,
        timezone,
        reminderHour,
        reminderMinute,
      );
}
