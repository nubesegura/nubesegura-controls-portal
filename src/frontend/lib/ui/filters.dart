import 'package:material_ui/material_ui.dart';

import '../app/app_theme.dart';
import '../l10n/app_localizations.dart';

/// The search field of a list.
class SearchField extends StatelessWidget {
  const SearchField({
    super.key,
    required this.controller,
    required this.hint,
    required this.onChanged,
    this.private = false,
  });

  final TextEditingController controller;
  final String hint;
  final ValueChanged<String> onChanged;

  /// Keeps the keyboard from suggesting, correcting and learning what is typed.
  final bool private;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.sm,
        AppSpacing.md,
        AppSpacing.sm,
      ),
      child: MergeSemantics(
        child: Semantics(
          label: AppLocalizations.of(context).searchLabel,
          child: TextField(
            controller: controller,
            onChanged: onChanged,
            enableSuggestions: !private,
            autocorrect: !private,
            spellCheckConfiguration: private
                ? const SpellCheckConfiguration.disabled()
                : null,
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search),
              hintText: hint,
              hintMaxLines: 3,
              maintainHintSize: false,
              border: const OutlineInputBorder(),
              isDense: true,
            ),
          ),
        ),
      ),
    );
  }
}

/// The filters of a list side by side, with the button that clears them.
class FilterWrap extends StatelessWidget {
  const FilterWrap({super.key, required this.filters, required this.onClear});

  final List<Widget> filters;

  /// Null when there is nothing to clear.
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: <Widget>[
        ...filters,
        TextButton(
          onPressed: onClear,
          child: Text(l10n.clear, semanticsLabel: l10n.clearFilters),
        ),
      ],
    );
  }
}

/// Opens the filters on a narrow window.
class FiltersButton extends StatelessWidget {
  const FiltersButton({
    super.key,
    required this.count,
    required this.onPressed,
  });

  final int count;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
      child: Align(
        alignment: Alignment.centerLeft,
        child: OutlinedButton.icon(
          onPressed: onPressed,
          icon: const Icon(Icons.filter_list),
          label: Text(count == 0 ? l10n.filters : l10n.filtersActive(count)),
        ),
      ),
    );
  }
}

/// The sheet of the filters. [builder] redraws it with `setSheet`, as the
/// screen below does not rebuild it.
Future<void> showFilterSheet(
  BuildContext context,
  StatefulWidgetBuilder builder,
) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    useRootNavigator: true,
    isScrollControlled: true,
    builder: (BuildContext context) => StatefulBuilder(
      builder: (BuildContext context, StateSetter setSheet) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: builder(context, setSheet),
        ),
      ),
    ),
  );
}

class FilterDropdown extends StatelessWidget {
  const FilterDropdown({
    super.key,
    required this.label,
    required this.value,
    required this.values,
    required this.onChanged,
    this.all = true,
    this.width = defaultWidth,
  });

  static const double defaultWidth = 180;

  final String label;
  final String? value;

  /// Value of the address to the words of the option.
  final Map<String, String> values;
  final ValueChanged<String?> onChanged;

  /// Offers "All", for a filter that can be left out.
  final bool all;

  /// Wider for long values, so they do not wrap.
  final double width;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final String? selected = value;
    return SizedBox(
      width: width,
      // One node, so a screen reader names the filter with its value.
      child: MergeSemantics(
        child: InputDecorator(
          decoration: InputDecoration(
            labelText: label,
            border: const OutlineInputBorder(),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.sm,
            ),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              isExpanded: true,
              itemHeight: null,
              value: selected ?? '',
              onChanged: (String? next) =>
                  onChanged(next == null || next.isEmpty ? null : next),
              items: <DropdownMenuItem<String>>[
                if (all)
                  DropdownMenuItem<String>(
                    value: '',
                    child: Text(l10n.allValues),
                  ),
                for (final MapEntry<String, String> option in values.entries)
                  DropdownMenuItem<String>(
                    value: option.key,
                    child: Text(option.value),
                  ),
                // An address can name a value that no control has.
                if (selected != null && !values.containsKey(selected))
                  DropdownMenuItem<String>(
                    value: selected,
                    child: Text(selected),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
