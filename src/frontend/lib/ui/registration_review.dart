import 'package:material_ui/material_ui.dart';

import '../api/models.dart';
import '../api/registration.dart';
import '../api/registration_form.dart';
import '../app/app_theme.dart';
import '../l10n/app_localizations.dart';
import 'labels.dart';
import 'registration_page.dart';
import 'sample_strip.dart';

/// Narrowest column that shows the two engines side by side.
const double _twoColumnsWidth = 600;

/// Everything that is about to be sent. Nothing leaves before its button.
class RegistrationReview extends StatefulWidget {
  const RegistrationReview({super.key, required this.form});

  final RegistrationForm form;

  @override
  State<RegistrationReview> createState() => _RegistrationReviewState();
}

class _RegistrationReviewState extends State<RegistrationReview> {
  final FocusNode _heading = FocusNode();

  @override
  void initState() {
    super.initState();
    // The focused button of the form is gone.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _heading.requestFocus();
    });
  }

  @override
  void dispose() {
    _heading.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final RegistrationForm form = widget.form;
    final Control control = form.control!;
    final List<Engine> engines = form.engines;
    final String date = form.value(Field.expiresOn);
    final bool both = engines.length > 1;
    final bool hook = engines.contains(Engine.hook);
    final String action = form.sample
        ? l10n.runSimulation
        : both
        ? l10n.registerAndPrepare
        : hook
        ? l10n.registerException
        : l10n.prepareEntry;
    final String sending = form.sample
        ? l10n.simulating
        : hook
        ? l10n.registering
        : l10n.preparing;
    return RegistrationPage(
      secondary: TextButton(
        onPressed: form.sending ? null : form.edit,
        child: Text(l10n.backToEdit),
      ),
      primary: form.sending
          ? FilledButton.icon(
              onPressed: null,
              icon: const SizedBox.square(
                dimension: AppSpacing.md,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              label: Text(sending),
            )
          : FilledButton(onPressed: form.confirm, child: Text(action)),
      children: <Widget>[
        Focus(
          focusNode: _heading,
          child: Semantics(
            header: true,
            child: Text(
              '${control.id}  ${control.title}',
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        if (form.modeConflict)
          WarningLine(
            l10n.sampleModeConflict,
            padding: const EdgeInsets.only(bottom: AppSpacing.md),
          ),
        _Value(
          l10n.expires,
          l10n.expiresInDays(longDate(date), daysCovered(date, form.rules!)),
        ),
        _Value(l10n.reason, trimmedReason(form.value(Field.reason))),
        LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            final List<Widget> parts = <Widget>[
              for (final Engine engine in engines) _part(context, engine),
            ];
            if (!both || constraints.maxWidth < _twoColumnsWidth) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: parts,
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Expanded(child: parts.first),
                const SizedBox(width: AppSpacing.lg),
                Expanded(child: parts.last),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _part(BuildContext context, Engine engine) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final RegistrationForm form = widget.form;
    final Map<Field, String> values = <Field, String>{
      for (final Field field in Field.scope[engine]!) field: form.value(field),
    };
    final String resource = form.value(Field.resource);
    final Set<ScopeWarning> warnings = engine == Engine.checkov
        ? scopeWarnings(values)
        : const <ScopeWarning>{};
    const EdgeInsets room = EdgeInsets.only(bottom: AppSpacing.md);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        SectionTitle(engineLabel(l10n, engine.name)),
        if (engine == Engine.hook) ...<Widget>[
          _Value(l10n.awsAccount, values[Field.accountId]!),
          _Value(l10n.region, values[Field.region]!),
          _Value(l10n.stack, storedStackName(values[Field.stackName]!)),
          _Value(
            l10n.resource,
            form.wholeStack ? l10n.wholeStack : values[Field.logicalId]!,
          ),
          Text(l10n.reviewHookNote),
        ] else ...<Widget>[
          _Value(l10n.repository, values[Field.repo]!),
          _Value(l10n.branch, values[Field.branch]!),
          _Value(
            l10n.resource,
            resource.isEmpty ? l10n.allResources : resource,
          ),
          if (warnings.contains(ScopeWarning.everyBranch))
            WarningLine(l10n.everyBranch, padding: room),
          if (warnings.contains(ScopeWarning.everyResource))
            WarningLine(l10n.everyResource, padding: room),
          if (!form.checkovDuplicatesChecked)
            WarningLine(l10n.duplicatesNotChecked, padding: room),
          Text(l10n.reviewCheckovNote),
        ],
      ],
    );
  }
}

class _Value extends StatelessWidget {
  const _Value(this.name, this.value);

  final String name;
  final String value;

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
            Text(value),
          ],
        ),
      ),
    );
  }
}
