import 'package:material_ui/material_ui.dart';

import '../app/app_theme.dart';
import '../l10n/app_localizations.dart';

/// The accounts of the list, each with the button that removes it.
class AccountTags extends StatefulWidget {
  const AccountTags({
    super.key,
    required this.accounts,
    required this.onRemove,
    required this.field,
  });

  final List<String> accounts;
  final ValueChanged<String> onRemove;

  /// Takes the focus when no tag follows the removed one.
  final FocusNode field;

  @override
  State<AccountTags> createState() => _AccountTagsState();
}

class _AccountTagsState extends State<AccountTags> {
  /// Of the remove buttons.
  final Map<String, FocusNode> _buttons = <String, FocusNode>{};

  @override
  void dispose() {
    for (final FocusNode node in _buttons.values) {
      node.dispose();
    }
    super.dispose();
  }

  /// The pressed button is gone: the keyboard goes to the next one.
  void _remove(int index) {
    widget.onRemove(widget.accounts[index]);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      (index < widget.accounts.length
              ? _buttons[widget.accounts[index]]!
              : widget.field)
          .requestFocus();
    });
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ColorScheme colors = Theme.of(context).colorScheme;
    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      children: <Widget>[
        for (final (int i, String account) in widget.accounts.indexed)
          DecoratedBox(
            key: ValueKey<String>(account),
            decoration: ShapeDecoration(
              shape: StadiumBorder(side: BorderSide(color: colors.outline)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                const SizedBox(width: AppSpacing.md),
                Flexible(child: Text(account)),
                IconButton(
                  focusNode: _buttons.putIfAbsent(account, FocusNode.new),
                  tooltip: l10n.removeAccount(account),
                  icon: const Icon(Icons.close),
                  onPressed: () => _remove(i),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
