import 'package:material_ui/material_ui.dart';

import '../api/models.dart';
import '../app/app_theme.dart';
import '../l10n/app_localizations.dart';
import 'labels.dart';

/// Searches a control by code or title and shows the chosen one.
class ControlPicker extends StatefulWidget {
  const ControlPicker({
    super.key,
    required this.controls,
    required this.selected,
    required this.focusNode,
    required this.error,
    required this.onSelected,
  });

  final List<Control> controls;
  final Control? selected;

  /// Of the search field.
  final FocusNode focusNode;
  final String? error;

  /// The ID of the control, or null to search again.
  final ValueChanged<String?> onSelected;

  @override
  State<ControlPicker> createState() => _ControlPickerState();
}

class _ControlPickerState extends State<ControlPicker> {
  final TextEditingController _search = TextEditingController();
  final FocusNode _clear = FocusNode();

  @override
  void dispose() {
    _search.dispose();
    _clear.dispose();
    super.dispose();
  }

  /// The focused widget is replaced: the keyboard goes to its successor.
  void _choose(String? id) {
    _search.clear();
    widget.onSelected(id);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) (id == null ? widget.focusNode : _clear).requestFocus();
    });
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final Control? selected = widget.selected;
    if (selected != null) {
      return Card.outlined(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Row(
            children: <Widget>[
              Expanded(
                child: MergeSemantics(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        selected.id,
                        style: const TextStyle(fontFamily: kCodeFontFamily),
                      ),
                      Text(selected.title),
                      Text(
                        enginesLabel(l10n, selected.exceptionEngines),
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ),
              IconButton(
                focusNode: _clear,
                tooltip: l10n.chooseAnotherControl,
                icon: const Icon(Icons.close),
                onPressed: () => _choose(null),
              ),
            ],
          ),
        ),
      );
    }
    return Autocomplete<Control>(
      textEditingController: _search,
      focusNode: widget.focusNode,
      displayStringForOption: (Control control) =>
          '${control.id}  ${control.title}',
      optionsBuilder: (TextEditingValue value) {
        final String text = value.text.trim().toLowerCase();
        return widget.controls.where(
          (Control control) =>
              '${control.id} ${control.title}'.toLowerCase().contains(text),
        );
      },
      onSelected: (Control control) => _choose(control.id),
      fieldViewBuilder:
          (
            BuildContext context,
            TextEditingController controller,
            FocusNode focusNode,
            VoidCallback onSubmitted,
          ) => TextField(
            controller: controller,
            focusNode: focusNode,
            autofocus: true,
            onSubmitted: (_) => onSubmitted(),
            enableSuggestions: false,
            autocorrect: false,
            autofillHints: null,
            spellCheckConfiguration: const SpellCheckConfiguration.disabled(),
            decoration: InputDecoration(
              labelText: l10n.control,
              hintText: l10n.controlSearchHint,
              hintMaxLines: 3,
              maintainHintSize: false,
              floatingLabelBehavior: FloatingLabelBehavior.always,
              prefixIcon: const Icon(Icons.search),
              errorText: widget.error,
              errorMaxLines: 4,
              border: const OutlineInputBorder(),
            ),
          ),
    );
  }
}
