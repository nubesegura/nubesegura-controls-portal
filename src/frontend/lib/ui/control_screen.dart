import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../api/load_controller.dart';
import '../api/models.dart';
import '../app/app_theme.dart';
import '../l10n/app_localizations.dart';
import '../session/browser.dart';
import 'keyboard_list.dart';
import 'labels.dart';
import 'load_view.dart';
import 'message_view.dart';
import 'sample_strip.dart';

/// Narrowest content that shows the two examples side by side.
const double _sideBySideWidth = 720;

const String _cloudFormation = 'cloudformation';
const String _terraform = 'terraform';

/// The card of one control.
class ControlScreen extends StatelessWidget {
  const ControlScreen({
    super.key,
    required this.catalog,
    required this.id,
    required this.browser,
    required this.onList,
  });

  final LoadController<Catalog> catalog;
  final String id;
  final Browser browser;
  final VoidCallback onList;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    return LoadView<Catalog>(
      controller: catalog,
      // The shell replaces the whole page when the catalog is forbidden.
      forbidden: const SizedBox.shrink(),
      builder: (Catalog data) {
        final Control? control = data.controls
            .where((Control control) => control.id == id)
            .firstOrNull;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            SourceNotices(
              sources: data.sources,
              unavailable: (String source) => source == 'hook'
                  ? l10n.hookControlsUnavailable
                  : l10n.checkovControlsUnavailable,
              onRetry: catalog.load,
            ),
            Expanded(
              child: control == null
                  ? MessageView(
                      icon: Icons.search_off,
                      message: l10n.controlNotFound,
                      primary: MessageAction(l10n.goToControls, onList),
                    )
                  : KeyboardList(
                      key: ValueKey<String>(id),
                      itemCount: 1,
                      itemBuilder: (_, _) =>
                          _Card(control: control, browser: browser),
                    ),
            ),
          ],
        );
      },
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.control, required this.browser});

  final Control control;
  final Browser browser;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    final bool hook = control.engines.contains('hook');
    final String? types = resourceTypesLabel(l10n, control);
    final String? hub = control.securityHubControl;
    final String? severity = control.severity;
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Semantics(
            header: true,
            child: Text(control.title, style: theme.textTheme.headlineSmall),
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.lg,
            runSpacing: AppSpacing.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              Text(enginesLabel(l10n, control.engines)),
              if (hook)
                for (final String environment in control.environments)
                  _Mode(environment, control.modes[environment]),
              Text(
                hub != null
                    ? l10n.securityHub(hub, severityLabel(l10n, severity))
                    : severity != null
                    ? l10n.severityOf(severityLabel(l10n, severity))
                    : l10n.noEquivalent,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          _Field(l10n.whatItIs, control.description),
          _Field(l10n.whatItPrevents, control.prevents),
          _Field(l10n.cloud, cloudLabel(l10n, control.cloud)),
          _Field(l10n.service, control.service),
          if (types != null) _Field(l10n.resourceType, types, code: true),
          _Field(l10n.environments, control.environments.join(', ')),
          if (hook)
            _Field(
              l10n.regions,
              control.regions.isEmpty
                  ? l10n.modeNotPublished
                  : control.regions.join(', '),
            ),
          const SizedBox(height: AppSpacing.md),
          _Examples(control: control, browser: browser),
        ],
      ),
    );
  }
}

class _Mode extends StatelessWidget {
  const _Mode(this.environment, this.mode);

  final String environment;
  final String? mode;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final Color? warning = mode == 'WARN'
        ? Theme.of(context).extension<StatusColors>()!.warning
        : null;
    final Widget text = Text(
      l10n.modeOf(environment, modeLabel(l10n, mode)),
      style: TextStyle(color: warning),
    );
    if (warning == null) return text;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Icon(Icons.warning_amber, size: 18, color: warning),
        const SizedBox(width: AppSpacing.xs),
        text,
      ],
    );
  }
}

/// A label with its value, side by side when there is room.
class _Field extends StatelessWidget {
  const _Field(this.label, this.value, {this.code = false});

  final String label;
  final String value;
  final bool code;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Wrap(
        spacing: AppSpacing.md,
        children: <Widget>[
          SizedBox(
            width: 140,
            child: Text(label, style: Theme.of(context).textTheme.labelLarge),
          ),
          Text(
            value,
            style: code ? const TextStyle(fontFamily: kCodeFontFamily) : null,
          ),
        ],
      ),
    );
  }
}

/// The tabs of the two tools, with what each one checks and its examples.
class _Examples extends StatefulWidget {
  const _Examples({required this.control, required this.browser});

  final Control control;
  final Browser browser;

  @override
  State<_Examples> createState() => _ExamplesState();
}

class _ExamplesState extends State<_Examples> {
  /// CloudFormation is only of AWS.
  bool get _onlyTerraform => widget.control.cloud == 'GCP';

  late String _tool =
      _onlyTerraform || widget.browser.readLastTool() == _terraform
      ? _terraform
      : _cloudFormation;

  void _select(Set<String> selected) {
    setState(() => _tool = selected.single);
    widget.browser.writeLastTool(_tool);
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final StatusColors status = Theme.of(context).extension<StatusColors>()!;
    final ToolResource? resource = widget.control.resources[_tool];
    final ToolExample example =
        widget.control.examples[_tool] ?? const ToolExample();
    final String? compliant = example.compliant;
    final String? nonCompliant = example.nonCompliant;
    final List<Widget> snippets = <Widget>[
      if (compliant != null)
        _Snippet(
          label: l10n.compliant,
          copyLabel: l10n.copyCompliant,
          icon: Icons.check_circle_outline,
          color: status.success,
          text: compliant,
          main: true,
        ),
      if (nonCompliant != null)
        _Snippet(
          label: l10n.nonCompliant,
          copyLabel: l10n.copyNonCompliant,
          icon: Icons.cancel_outlined,
          color: Theme.of(context).colorScheme.error,
          text: nonCompliant,
        ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Align(
          alignment: Alignment.centerLeft,
          child: SegmentedButton<String>(
            segments: <ButtonSegment<String>>[
              if (!_onlyTerraform)
                ButtonSegment<String>(
                  value: _cloudFormation,
                  label: Text(l10n.cloudFormation),
                ),
              ButtonSegment<String>(
                value: _terraform,
                label: Text(l10n.terraform),
              ),
            ],
            selected: <String>{_tool},
            onSelectionChanged: _select,
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        if (resource != null) ...<Widget>[
          _Field(l10n.resource, resource.type, code: true),
          _Field(l10n.logicalId, resource.logicalId, code: true),
          if (resource.requiredProperties.isNotEmpty)
            _Field(
              l10n.requiredProperties,
              resource.requiredProperties.join(', '),
              code: true,
            ),
        ],
        if (_tool == _terraform &&
            widget.control.engines.every((String engine) => engine == 'hook'))
          // Flush with the text of the card, which has its own margin.
          WarningLine(
            l10n.hookNoTerraform,
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
          ),
        if (snippets.length < 2)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
            child: Text(l10n.exampleNotAvailable),
          ),
        if (snippets.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: Text(
              l10n.exampleScope,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) =>
              constraints.maxWidth >= _sideBySideWidth && snippets.length == 2
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Expanded(child: snippets.first),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(child: snippets.last),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: snippets,
                ),
        ),
      ],
    );
  }
}

class _Snippet extends StatelessWidget {
  const _Snippet({
    required this.label,
    required this.copyLabel,
    required this.icon,
    required this.color,
    required this.text,
    this.main = false,
  });

  final String label;

  /// What a screen reader says for the copy button.
  final String copyLabel;
  final IconData icon;
  final Color color;
  final String text;

  /// The copy of this example is the main action of the screen.
  final bool main;

  Future<void> _copy(BuildContext context) async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    String message = l10n.exampleCopied;
    try {
      await Clipboard.setData(ClipboardData(text: text));
    } on PlatformException {
      message = l10n.unexpectedError;
    }
    messenger.showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    final Widget copy = main
        ? FilledButton.icon(
            onPressed: () => _copy(context),
            icon: const Icon(Icons.copy),
            label: Text(l10n.copy, semanticsLabel: copyLabel),
          )
        : TextButton.icon(
            onPressed: () => _copy(context),
            icon: const Icon(Icons.copy),
            label: Text(l10n.copy, semanticsLabel: copyLabel),
          );
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(icon, color: color),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  label,
                  style: theme.textTheme.titleSmall?.copyWith(color: color),
                ),
              ),
              copy,
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          ColoredBox(
            color: theme.colorScheme.surfaceContainerHighest,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.all(AppSpacing.sm),
              child: SelectableText(
                text,
                style: const TextStyle(fontFamily: kCodeFontFamily),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
