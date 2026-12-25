import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../api/registration.dart';
import '../app/app_theme.dart';

/// Widest column of a form or of reading.
const double _pageWidth = 840;

/// One step of a new exception: a column that scrolls, with the actions at its
/// end on a wide window and pinned under it on a phone.
class RegistrationPage extends StatelessWidget {
  const RegistrationPage({
    super.key,
    required this.children,
    required this.primary,
    this.secondary,
    this.notice,
    this.secondaryOnPhone = false,
  });

  final List<Widget> children;
  final Widget primary;

  /// Left out on a phone, where the arrow of the title does the same, unless
  /// [secondaryOnPhone] asks for it under the main action.
  final Widget? secondary;
  final bool secondaryOnPhone;

  /// Said next to the actions, so it is in sight when they are used.
  final Widget? notice;

  @override
  Widget build(BuildContext context) {
    final bool compact = windowSizeOf(context) == WindowSize.compact;
    final Widget actions = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        ?notice,
        if (compact) ...<Widget>[primary, if (secondaryOnPhone) ?secondary] else
          OverflowBar(
            alignment: MainAxisAlignment.end,
            overflowAlignment: OverflowBarAlignment.end,
            spacing: AppSpacing.md,
            overflowSpacing: AppSpacing.sm,
            children: <Widget>[?secondary, primary],
          ),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: _pageWidth),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    ...children,
                    if (!compact) ...<Widget>[
                      const SizedBox(height: AppSpacing.lg),
                      actions,
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
        if (compact)
          Padding(padding: const EdgeInsets.all(AppSpacing.md), child: actions),
      ],
    );
  }
}

/// The title of a group of a step.
class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.lg, bottom: AppSpacing.sm),
      child: Semantics(
        header: true,
        child: Text(text, style: Theme.of(context).textTheme.titleMedium),
      ),
    );
  }
}

/// A date of the contract in words, such as `23 Jun 2027`.
String longDate(String date) => DateFormat('d MMM y').format(parseDay(date)!);
