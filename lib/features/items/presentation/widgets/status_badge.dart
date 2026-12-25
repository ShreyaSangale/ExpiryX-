import 'package:material_ui/material_ui.dart';

import '../../domain/expiry_classifier.dart';

/// Visual urgency badge showing classification tier and remaining days.
class ExpiryStatusBadge extends StatelessWidget {
  const ExpiryStatusBadge({
    super.key,
    required this.classifiedItem,
  });

  final ClassifiedItem classifiedItem;

  @override
  Widget build(BuildContext context) {
    final colors = _colorsForUrgency(context, classifiedItem.urgency);
    final label = _labelFor(classifiedItem);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: colors.background,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: colors.border),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: colors.foreground,
              fontWeight: FontWeight.w700,
            ),
      ),
    );
  }

  String _labelFor(ClassifiedItem entry) {
    switch (entry.urgency) {
      case ExpiryUrgency.expiresToday:
        return 'Expires Today';
      case ExpiryUrgency.highUrgency:
        return 'High Urgency • ${entry.countdownLabel}';
      case ExpiryUrgency.upcoming:
        return 'Upcoming • ${entry.countdownLabel}';
      case ExpiryUrgency.active:
        return 'Active • ${entry.countdownLabel}';
      case ExpiryUrgency.expired:
        return entry.countdownLabel;
    }
  }

  _BadgeColors _colorsForUrgency(BuildContext context, ExpiryUrgency urgency) {
    final scheme = Theme.of(context).colorScheme;
    switch (urgency) {
      case ExpiryUrgency.expired:
        return _BadgeColors(
          background: scheme.errorContainer,
          foreground: scheme.onErrorContainer,
          border: scheme.error.withValues(alpha: 0.4),
        );
      case ExpiryUrgency.expiresToday:
        return const _BadgeColors(
          background: Color(0xFFFEE2E2),
          foreground: Color(0xFF991B1B),
          border: Color(0xFFF87171),
        );
      case ExpiryUrgency.highUrgency:
        return const _BadgeColors(
          background: Color(0xFFFFEDD5),
          foreground: Color(0xFF9A3412),
          border: Color(0xFFFB923C),
        );
      case ExpiryUrgency.upcoming:
        return const _BadgeColors(
          background: Color(0xFFFEF3C7),
          foreground: Color(0xFF92400E),
          border: Color(0xFFFBBF24),
        );
      case ExpiryUrgency.active:
        return const _BadgeColors(
          background: Color(0xFFCCFBF1),
          foreground: Color(0xFF115E59),
          border: Color(0xFF2DD4BF),
        );
    }
  }
}

class _BadgeColors {
  const _BadgeColors({
    required this.background,
    required this.foreground,
    required this.border,
  });

  final Color background;
  final Color foreground;
  final Color border;
}
