export type AlertType =
  | 'before_7d'
  | 'before_3d'
  | 'before_1d'
  | 'expiry_day'
  | 'expired';

export interface ItemRow {
  id: string;
  user_id: string;
  name: string;
  category: 'Food' | 'Medicine' | 'Other';
  expiry_date: string; // YYYY-MM-DD
  status: 'active' | 'used' | 'discarded';
}

export interface NotificationPreferenceRow {
  user_id: string;
  remind_7_days: boolean;
  remind_3_days: boolean;
  remind_1_day: boolean;
  remind_on_expiry_day: boolean;
  remind_expired: boolean;
  timezone: string;
  reminder_hour: number;
  reminder_minute: number;
}

export interface EvaluatedAlert {
  userId: string;
  itemId: string;
  alertType: AlertType;
  expiryDate: string;
  idempotencyKey: string;
  title: string;
  body: string;
}

export const DEFAULT_PREFERENCES: Omit<NotificationPreferenceRow, 'user_id'> = {
  remind_7_days: true,
  remind_3_days: true,
  remind_1_day: true,
  remind_on_expiry_day: true,
  remind_expired: true,
  timezone: 'UTC',
  reminder_hour: 9,
  reminder_minute: 0,
};

/**
 * Returns YYYY-MM-DD and local hour/minute for `now` in `timeZone`.
 * Falls back to UTC if an unknown IANA timezone is stored.
 */
export function getLocalCalendarParts(
  now: Date,
  timeZone: string,
): { dateString: string; hour: number; minute: number; resolvedZone: string } {
  let resolvedZone = timeZone || 'UTC';
  try {
    new Intl.DateTimeFormat('en-CA', { timeZone: resolvedZone }).format(now);
  } catch {
    resolvedZone = 'UTC';
  }

  const parts = new Intl.DateTimeFormat('en-CA', {
    timeZone: resolvedZone,
    year: 'numeric',
    month: '2-digit',
    day: '2-digit',
    hour: '2-digit',
    minute: '2-digit',
    hour12: false,
  }).formatToParts(now);

  const lookup = Object.fromEntries(parts.map((p) => [p.type, p.value]));
  const hour = Number(lookup.hour ?? '0') % 24;
  const minute = Number(lookup.minute ?? '0');
  return {
    dateString: `${lookup.year}-${lookup.month}-${lookup.day}`,
    hour,
    minute,
    resolvedZone,
  };
}

function parseIsoUtcMidnight(isoDate: string): number {
  const [y, m, d] = isoDate.split('-').map(Number);
  return Date.UTC(y, m - 1, d);
}

export function calculateRemainingDays(
  expiryDateIso: string,
  todayDateIso: string,
): number {
  const diffMs =
    parseIsoUtcMidnight(expiryDateIso) - parseIsoUtcMidnight(todayDateIso);
  return Math.round(diffMs / 86_400_000);
}

export function buildNotificationCopy(
  itemName: string,
  alertType: AlertType,
): { title: string; body: string } {
  const trimmed = itemName.trim();
  switch (alertType) {
    case 'before_7d':
      return {
        title: 'Expiry Reminder',
        body: `Your ${trimmed} expires in 7 days.`,
      };
    case 'before_3d':
      return {
        title: 'Expiry Reminder',
        body: `Your ${trimmed} expires in 3 days.`,
      };
    case 'before_1d':
      return {
        title: 'Expiry Reminder',
        body: `Your ${trimmed} expires tomorrow.`,
      };
    case 'expiry_day':
      return {
        title: 'Expires Today',
        body: `Your ${trimmed} expires today.`,
      };
    case 'expired':
      return {
        title: 'An item in your inventory has expired.',
        body: `${trimmed} has passed its expiry date.`,
      };
  }
}

/**
 * Evaluates whether an item should trigger a server push notification at `now`.
 */
export function evaluateItemAlert(
  item: ItemRow,
  prefs: Omit<NotificationPreferenceRow, 'user_id'>,
  now: Date,
  enforceReminderTimeWindow = true,
): EvaluatedAlert | null {
  if (item.status !== 'active') {
    return null;
  }

  const local = getLocalCalendarParts(now, prefs.timezone);
  if (enforceReminderTimeWindow) {
    const nowMinutes = local.hour * 60 + local.minute;
    const prefMinutes = prefs.reminder_hour * 60 + prefs.reminder_minute;
    if (nowMinutes < prefMinutes) {
      return null;
    }
  }

  const remainingDays = calculateRemainingDays(
    item.expiry_date,
    local.dateString,
  );

  let alertType: AlertType | null = null;
  if (remainingDays === 7 && prefs.remind_7_days) {
    alertType = 'before_7d';
  } else if (remainingDays === 3 && prefs.remind_3_days) {
    alertType = 'before_3d';
  } else if (remainingDays === 1 && prefs.remind_1_day) {
    alertType = 'before_1d';
  } else if (remainingDays === 0 && prefs.remind_on_expiry_day) {
    alertType = 'expiry_day';
  } else if (remainingDays < 0 && prefs.remind_expired) {
    alertType = 'expired';
  }

  if (!alertType) {
    return null;
  }

  const copy = buildNotificationCopy(item.name, alertType);
  return {
    userId: item.user_id,
    itemId: item.id,
    alertType,
    expiryDate: item.expiry_date,
    idempotencyKey: `${item.id}:${alertType}:${item.expiry_date}`,
    title: copy.title,
    body: copy.body,
  };
}
