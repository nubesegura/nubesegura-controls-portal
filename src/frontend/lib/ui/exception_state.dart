import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../api/exception_query.dart';
import '../api/models.dart';
import '../app/app_theme.dart';
import '../l10n/app_localizations.dart';

/// Days left of an exception and its expiry date, with "Expires soon" or
/// "Expired" in words and an icon, never by color alone.
class ExceptionStateText extends StatelessWidget {
  const ExceptionStateText(this.entry, {super.key, required this.now});

  final ExceptionEntry entry;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    final bool expired = isExpired(entry, now);
    final bool soon = expiresSoon(entry, now);
    final Color? color = expired
        ? theme.colorScheme.error
        : soon
        ? theme.extension<StatusColors>()!.warning
        : null;
    final String date = DateFormat('d MMM y')
        .format(DateTime.parse(entry.expiresOn));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(expired ? l10n.stateExpired : l10n.daysLeft(daysLeft(entry, now))),
        if (soon)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(Icons.warning_amber, size: 16, color: color),
              const SizedBox(width: AppSpacing.xs),
              Flexible(
                child: Text(l10n.expiresSoon, style: TextStyle(color: color)),
              ),
            ],
          ),
        Text(
          l10n.utcDate(date),
          style: theme.textTheme.bodySmall?.copyWith(
            color: expired ? color : null,
          ),
        ),
      ],
    );
  }
}
