import 'package:material_ui/material_ui.dart';

import '../api/load_controller.dart';
import '../api/models.dart';
import '../app/app_theme.dart';
import '../l10n/app_localizations.dart';
import 'exception_state.dart';
import 'keyboard_list.dart';
import 'labels.dart';

/// Whether the catalog has the control of an exception. It is only said to be
/// missing when the whole catalog is loaded.
enum ControlPresence { listed, missing, unknown }

ControlPresence controlPresence(LoadState<Catalog> catalog, String id) {
  if (catalog case Loaded<Catalog>(:final Catalog data)) {
    if (data.controls.any((Control control) => control.id == id)) {
      return ControlPresence.listed;
    }
    // A record left out could be the one of this control.
    if (data.sources.every(
      (DataSource source) => source.available && source.recordsLeftOut == 0,
    )) {
      return ControlPresence.missing;
    }
  }
  return ControlPresence.unknown;
}

/// Everything one exception says. It only reads.
class ExceptionDetail extends StatefulWidget {
  const ExceptionDetail({
    super.key,
    required this.entry,
    required this.now,
    required this.presence,
    required this.onClose,
    required this.onOpenControl,
  });

  final ExceptionEntry entry;
  final DateTime now;
  final ControlPresence presence;
  final VoidCallback onClose;
  final ValueChanged<String> onOpenControl;

  @override
  State<ExceptionDetail> createState() => _ExceptionDetailState();
}

class _ExceptionDetailState extends State<ExceptionDetail> {
  final FocusNode _close = FocusNode();

  @override
  void initState() {
    super.initState();
    // The list already has the focus, so autofocus would do nothing.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _close.requestFocus();
    });
  }

  @override
  void dispose() {
    _close.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ExceptionEntry entry = widget.entry;
    final DateTime now = widget.now;
    final ControlPresence presence = widget.presence;
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    final bool checkov = entry.source == 'checkov';
    final DateTime? created = entry.createdAt;
    final String missing = l10n.modeNotPublished;
    final List<(String, String)> fields = <(String, String)>[
      if (checkov) ...<(String, String)>[
        (l10n.repository, entry.repository ?? missing),
        (l10n.branch, entry.branch ?? missing),
        (l10n.resource, exceptionResourceLabel(l10n, entry)),
      ] else ...<(String, String)>[
        (l10n.awsAccount, entry.accountId ?? missing),
        (l10n.region, entry.region ?? missing),
        (l10n.stack, entry.stackName ?? missing),
        (
          entry.wholeStack ? l10n.resource : l10n.logicalId,
          exceptionResourceLabel(l10n, entry),
        ),
      ],
      (l10n.reason, entry.reason ?? missing),
      if (!checkov) ...<(String, String)>[
        (
          l10n.created,
          created == null ? missing : l10n.utcDate(dateTimeLabel(created)),
        ),
        (l10n.createdBy, entry.createdBy ?? missing),
      ],
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.sm,
            AppSpacing.sm,
            0,
          ),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    entry.controlId,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontFamily: kCodeFontFamily,
                    ),
                  ),
                ),
              ),
              IconButton(
                focusNode: _close,
                tooltip: l10n.close,
                onPressed: widget.onClose,
                icon: const Icon(Icons.close),
              ),
            ],
          ),
        ),
        Expanded(
          child: KeyboardList(
            autofocus: false,
            itemCount: 1,
            itemBuilder: (_, _) => Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(engineLabel(l10n, entry.source)),
                  const SizedBox(height: AppSpacing.md),
                  for (final (String name, String value) in fields)
                    _Field(name, Text(value)),
                  _Field(l10n.expires, ExceptionStateText(entry, now: now)),
                  if (checkov) ...<Widget>[
                    Text(l10n.checkovNote),
                    const SizedBox(height: AppSpacing.md),
                  ],
                  switch (presence) {
                    ControlPresence.listed => FilledButton(
                      onPressed: () => widget.onOpenControl(entry.controlId),
                      child: Text(l10n.openControl),
                    ),
                    ControlPresence.missing => Text(l10n.controlNotInCatalog),
                    ControlPresence.unknown => Text(l10n.catalogIncomplete),
                  },
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _Field extends StatelessWidget {
  const _Field(this.name, this.value);

  final String name;
  final Widget value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      // One node, so a screen reader reads the name with its value.
      child: MergeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(name, style: Theme.of(context).textTheme.labelLarge),
            value,
          ],
        ),
      ),
    );
  }
}
