import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../api/registration.dart';
import '../api/registration_form.dart';
import '../api/registration_outcome.dart';
import '../app/app_theme.dart';
import '../l10n/app_localizations.dart';
import '../session/browser.dart';
import 'field_problems.dart';
import 'labels.dart';
import 'registration_page.dart';
import 'sample_strip.dart';

/// The only host of the rules repository, as in the example of the contract.
const String _repositoryHost = 'github.com';

/// What happened to each part of a submission. A simulation shows no entry,
/// and nothing is called done unless the server said so.
class RegistrationResultView extends StatelessWidget {
  const RegistrationResultView({
    super.key,
    required this.form,
    required this.browser,
    required this.onList,
  });

  final RegistrationForm form;
  final Browser browser;
  final VoidCallback onList;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final Map<Engine, RegistrationOutcome> outcomes = form.outcomes;
    final bool simulation =
        outcomes.values.every(_simulated) && !outcomes.keys.any(form.doubtful);
    // With an entry on screen, copying it is the main action.
    final bool entry = outcomes.values.any(
      (RegistrationOutcome o) => o is RegistrationAccepted && o.entry != null,
    );
    final Widget toList = Text(l10n.goToExceptions);
    return RegistrationPage(
      secondaryOnPhone: true,
      secondary: TextButton(
        onPressed: form.sending ? null : form.open,
        child: Text(l10n.registerAnother),
      ),
      primary: entry
          ? OutlinedButton(onPressed: onList, child: toList)
          : FilledButton(onPressed: onList, child: toList),
      children: simulation
          ? _simulation(context)
          : <Widget>[
              for (final (int i, MapEntry<Engine, RegistrationOutcome> part)
                  in outcomes.entries.indexed)
                _Part(
                  key: ValueKey<Engine>(part.key),
                  form: form,
                  browser: browser,
                  engine: part.key,
                  outcome: part.value,
                  first: i == 0,
                ),
            ],
    );
  }

  static bool _simulated(RegistrationOutcome outcome) =>
      outcome is RegistrationAccepted &&
      outcome.result == RegistrationResult.simulated;

  List<Widget> _simulation(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    return <Widget>[
      _Heading(
        icon: Icons.info_outline,
        color: Theme.of(context).colorScheme.primary,
        text: l10n.simulationCompleted,
        takesFocus: true,
        answer: null,
      ),
      const SizedBox(height: AppSpacing.md),
      Text('${form.control?.id}  ${form.control?.title}'),
      for (final Engine engine in form.outcomes.keys) ...<Widget>[
        SectionTitle(engineLabel(l10n, engine.name)),
        if (engine == Engine.hook) ...<Widget>[
          Text('${l10n.awsAccount}: ${form.value(Field.accountId)}'),
          Text(
            '${l10n.stack}: '
            '${storedStackName(form.value(Field.stackName))}',
          ),
        ] else
          Text('${l10n.repository}: ${form.value(Field.repo)}'),
        Text('${l10n.expires}: ${longDate(form.value(Field.expiresOn))}'),
      ],
    ];
  }
}

/// The title of a part, or of a whole result: icon and words, announced when it
/// appears or changes.
class _Heading extends StatefulWidget {
  const _Heading({
    required this.icon,
    required this.color,
    required this.text,
    required this.takesFocus,
    required this.answer,
  });

  final IconData icon;
  final Color color;
  final String text;

  /// The first one gets the focus when the result opens.
  final bool takesFocus;

  /// The answer it is the title of; null for a whole result.
  final RegistrationOutcome? answer;

  @override
  State<_Heading> createState() => _HeadingState();
}

class _HeadingState extends State<_Heading> {
  final FocusNode _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    if (widget.takesFocus) _requestFocus();
  }

  /// A retry brings another answer: the focus follows, as its button may be
  /// gone.
  @override
  void didUpdateWidget(_Heading oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.answer != widget.answer) _requestFocus();
  }

  void _requestFocus() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MergeSemantics(
      child: Semantics(
        header: true,
        liveRegion: true,
        child: Focus(
          focusNode: _focus,
          child: Row(
            children: <Widget>[
              Icon(widget.icon, color: widget.color),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  widget.text,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Part extends StatelessWidget {
  const _Part({
    super.key,
    required this.form,
    required this.browser,
    required this.engine,
    required this.outcome,
    required this.first,
  });

  final RegistrationForm form;
  final Browser browser;
  final Engine engine;
  final RegistrationOutcome outcome;
  final bool first;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    final StatusColors status = theme.extension<StatusColors>()!;
    final Color error = theme.colorScheme.error;
    final bool hook = engine == Engine.hook;
    final String notDone = hook
        ? l10n.stateNotRegistered
        : l10n.stateNotPrepared;
    final bool doubtful = form.doubtful(engine);
    final (IconData icon, Color color, String state) = switch (outcome) {
      _ when doubtful => (
        Icons.help_outline,
        status.warning,
        l10n.stateNotConfirmed,
      ),
      RegistrationAccepted(:final RegistrationResult result) =>
        switch (result) {
          RegistrationResult.registered => (
            Icons.check_circle_outline,
            status.success,
            l10n.stateRegistered,
          ),
          RegistrationResult.prepared => (
            Icons.warning_amber,
            status.warning,
            l10n.statePrepared,
          ),
          RegistrationResult.simulated => (
            Icons.info_outline,
            theme.colorScheme.primary,
            l10n.simulationCompleted,
          ),
        },
      RegistrationRefused() => (Icons.cancel_outlined, error, notDone),
      // Without an answer an entry is simply not there to copy.
      RegistrationUnconfirmed() =>
        hook
            ? (Icons.help_outline, status.warning, l10n.stateNotConfirmed)
            : (Icons.cancel_outlined, error, notDone),
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          _Heading(
            icon: icon,
            color: color,
            text: l10n.engineState(engineLabel(l10n, engine.name), state),
            takesFocus: first,
            answer: outcome,
          ),
          const SizedBox(height: AppSpacing.sm),
          if (doubtful) ...<Widget>[
            Text(l10n.resultNotConfirmed),
            ..._causeAfterUnclear(l10n),
          ] else
            ..._details(context, l10n),
        ],
      ),
    );
  }

  List<Widget> _details(BuildContext context, AppLocalizations l10n) {
    switch (outcome) {
      case RegistrationAccepted(:final String? entry, :final repositoryUrl):
        if (entry != null) {
          return <Widget>[
            if (form.replacesExpired(engine))
              WarningLine(
                l10n.replaceExpiredEntry,
                padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              ),
            _Entry(entry),
            ..._steps(l10n, repositoryUrl!),
          ];
        }
        return <Widget>[
          if (engine == Engine.hook)
            Text(l10n.validThrough(longDate(form.value(Field.expiresOn)))),
        ];
      case RegistrationRefused():
        return _refusal(l10n, outcome as RegistrationRefused);
      case RegistrationUnconfirmed(:final String? reference):
        return <Widget>[
          Text(
            engine == Engine.hook
                ? l10n.resultNotConfirmed
                : _unexpected(l10n, reference),
          ),
          _retryButton(l10n),
        ];
    }
  }

  /// The cause of a later answer, without saying that nothing was registered.
  List<Widget> _causeAfterUnclear(AppLocalizations l10n) {
    final RegistrationOutcome later = outcome;
    if (later is! RegistrationRefused) return const <Widget>[];
    final String? expiresOn = later.expiresOn;
    return switch (later.kind) {
      RefusalKind.duplicate => <Widget>[
        Text(
          expiresOn == null
              ? l10n.errorMayBeThis
              : l10n.errorMayBeThisExpires(longDate(expiresOn)),
        ),
      ],
      RefusalKind.unavailable => <Widget>[
        Text(l10n.hookNotAvailableNow),
        _retryButton(l10n),
      ],
      _ => _refusal(l10n, later),
    };
  }

  List<Widget> _refusal(AppLocalizations l10n, RegistrationRefused refusal) {
    final String? expiresOn = refusal.expiresOn;
    final String unexpected = _unexpected(l10n, refusal.reference);
    return switch (refusal.kind) {
      RefusalKind.invalid => <Widget>[
        if (refusal.problems.isEmpty) Text(unexpected),
        for (final (Field field, Problem problem) in refusal.problems)
          Text(
            l10n.fieldCause(
              fieldName(l10n, field),
              problemText(l10n, field, problem, form.rules!),
            ),
          ),
        if (form.canFix)
          _button(
            OutlinedButton(
              onPressed: form.sending ? null : form.fix,
              child: Text(l10n.backToEdit),
            ),
          ),
      ],
      RefusalKind.forbidden => <Widget>[Text(l10n.noAccessMessage)],
      RefusalKind.duplicate => <Widget>[
        Text(
          expiresOn == null
              ? unexpected
              : l10n.errorDuplicate(longDate(expiresOn)),
        ),
      ],
      RefusalKind.unavailable => <Widget>[
        Text(
          engine == Engine.hook
              ? l10n.hookNotAvailable
              : l10n.checkovNotAvailable,
        ),
        _retryButton(l10n),
      ],
      RefusalKind.tooManyRequests => <Widget>[
        Text(l10n.tooManyRequests),
        _retryButton(l10n),
      ],
      RefusalKind.tooLarge || RefusalKind.blocked => <Widget>[Text(unexpected)],
    };
  }

  String _unexpected(AppLocalizations l10n, String? reference) =>
      reference == null
      ? l10n.unexpectedError
      : l10n.unexpectedErrorReference(reference);

  List<Widget> _steps(AppLocalizations l10n, String repositoryUrl) {
    final Uri? repository = Uri.tryParse(repositoryUrl);
    return <Widget>[
      Text(l10n.emptyListNote),
      const SizedBox(height: AppSpacing.md),
      Text(l10n.whatRemains),
      Text(l10n.stepPullRequest),
      // The address comes from the server: only the expected site is opened.
      if (repository != null &&
          repository.isScheme('https') &&
          repository.host == _repositoryHost)
        TextButton.icon(
          onPressed: () => browser.openTab(repository),
          icon: const Icon(Icons.open_in_new),
          label: Text(l10n.openRulesRepository),
        ),
      Text(l10n.stepRelease),
      Text(l10n.stepUpdate),
    ];
  }

  Widget _button(Widget button) => Padding(
    padding: const EdgeInsets.only(top: AppSpacing.sm),
    child: button,
  );

  Widget _retryButton(AppLocalizations l10n) {
    if (form.retrying != engine) {
      return _button(
        OutlinedButton(
          onPressed: form.sending ? null : () => form.retry(engine),
          child: Text(l10n.tryAgain),
        ),
      );
    }
    return _button(
      OutlinedButton.icon(
        onPressed: null,
        icon: const SizedBox.square(
          dimension: AppSpacing.md,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
        label: Text(
          form.sample
              ? l10n.simulating
              : engine == Engine.hook
              ? l10n.registering
              : l10n.preparing,
        ),
      ),
    );
  }
}

/// The Checkov entry, exactly as the server sent it. Only it scrolls sideways.
class _Entry extends StatefulWidget {
  const _Entry(this.entry);

  final String entry;

  @override
  State<_Entry> createState() => _EntryState();
}

class _EntryState extends State<_Entry> {
  final ScrollController _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _copy() async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    String message = l10n.entryCopied;
    try {
      await Clipboard.setData(ClipboardData(text: widget.entry));
    } on PlatformException {
      message = l10n.unexpectedError;
    }
    messenger.showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    return Card.outlined(
      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Scrollbar(
              controller: _scroll,
              thumbVisibility: true,
              child: SingleChildScrollView(
                controller: _scroll,
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.only(bottom: AppSpacing.md),
                child: SelectableText(
                  widget.entry.trimRight(),
                  style: const TextStyle(fontFamily: kCodeFontFamily),
                ),
              ),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton.icon(
                onPressed: _copy,
                icon: const Icon(Icons.copy),
                label: Text(l10n.copyEntry),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
