import 'package:material_ui/material_ui.dart';

import '../app/app_theme.dart';
import '../l10n/app_localizations.dart';

/// A warning line with its icon, for text that must not rely on color alone.
class WarningLine extends StatelessWidget {
  const WarningLine(
    this.text, {
    super.key,
    this.action,
    this.padding = const EdgeInsets.symmetric(
      horizontal: AppSpacing.md,
      vertical: AppSpacing.xs,
    ),
  });

  final String text;
  final Widget? action;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final Color color = Theme.of(context).extension<StatusColors>()!.warning;
    return Padding(
      padding: padding,
      child: Row(
        children: <Widget>[
          Icon(Icons.warning_amber, color: color),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(text, style: TextStyle(color: color)),
          ),
          ?action,
        ],
      ),
    );
  }
}

/// Puts the "Sample data" strip above a screen while the data is fake.
class WithSampleStrip extends StatelessWidget {
  const WithSampleStrip({
    super.key,
    required this.sample,
    required this.child,
    this.text,
  });

  final bool sample;

  /// Says more than "Sample data" on the screens that need it.
  final String? text;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (sample)
          WarningLine(text ?? AppLocalizations.of(context).sampleData),
        Expanded(child: child),
      ],
    );
  }
}
