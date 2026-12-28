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
import 'registration_review.dart';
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
    final Map<Part, RegistrationOutcome?> outcomes = form.outcomes;
    final bool simulation =
        outcomes.values.any(_simulated) &&
        outcomes.keys.every(
          (Part part) =>
              !form.doubtful(part) &&
              (form.skipped(part) || _simulated(outcomes[part])),
        );
    // With an entry on screen, copying it is the main action.
    final bool entry = outcomes.values.any(
      (RegistrationOutcome? o) => o is RegistrationAccepted && o.entry != null,
    );
    final Widget toList = Text(l10n.goToExceptions);
    return RegistrationPage(
      secondaryOnPhone: true,
      secondary: TextButton(
        onPressed: form.sending ? null : form.open,
        child: Text(l10n.registerAnother),
      ),
      primary: entry
          ? OutlinedButton(
              onPressed: form.sending ? null : onList,
              child: toList,
            )
          // Leaving is refused while something is being sent.
          : FilledButton(
              onPressed: form.sending ? null : onList,
              child: toList,
            ),
      children: simulation ? _simulation(context) : _results(context),
    );
  }

  static bool _simulated(RegistrationOutcome? outcome) =>
      outcome is RegistrationAccepted &&
      outcome.result == RegistrationResult.simulated;

  List<Part> get _combinations => <Part>[
    for (final Part part in form.outcomes.keys)
      if (part.engine == Engine.hook) part,
  ];

  List<Widget> _results(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final Map<Part, RegistrationOutcome?> outcomes = form.outcomes;
    final bool many = _combinations.length > 1;
    final List<Part> retryable = form.retryable;
    final List<Part> invalid = <Part>[
      for (final Part part in outcomes.keys)
        if (form.canFix &&
            outcomes[part] is RegistrationRefused &&
            (outcomes[part]! as RegistrationRefused).kind ==
                RefusalKind.invalid)
          part,
    ];
    Widget back() => _action(
      OutlinedButton(
        onPressed: form.sending ? null : form.fix,
        child: Text(l10n.backToEdit),
      ),
    );
    Widget again() => _action(_retryButton(l10n, retryable.length));
    return <Widget>[
      if (many) ..._summary(context),
      for (final (int i, Part part) in outcomes.keys.indexed)
        _Part(
          key: ValueKey<Part>(part),
          form: form,
          browser: browser,
          part: part,
          many: many,
          first: i == 0,
          // With one combination, each button follows the last part that
          // needs it; with many, they follow all the parts.
          actions: <Widget>[
            if (!many && part == invalid.lastOrNull) back(),
            if (!many && part == retryable.lastOrNull) again(),
          ],
        ),
      if (many && invalid.isNotEmpty) back(),
      if (many && retryable.isNotEmpty) again(),
    ];
  }

  /// The totals of the combinations: all that is announced of them.
  List<Widget> _summary(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    final StatusColors status = theme.extension<StatusColors>()!;
    final bool sample = form.sample;
    final List<Part> all = _combinations;
    final int done = all.where((Part part) {
      final RegistrationOutcome? answer = form.outcomes[part];
      return !form.doubtful(part) &&
          answer is RegistrationAccepted &&
          answer.result ==
              (sample
                  ? RegistrationResult.simulated
                  : RegistrationResult.registered);
    }).length;
    // Success only when the Checkov entry, if any, ended well too.
    final bool complete =
        done == all.length &&
        form.outcomes.entries.every(
          (MapEntry<Part, RegistrationOutcome?> e) =>
              e.key.engine == Engine.hook || e.value is RegistrationAccepted,
        );
    return <Widget>[
      _Heading(
        icon: complete ? Icons.check_circle_outline : Icons.warning_amber,
        color: complete ? status.success : status.warning,
        text: sample
            ? l10n.simulatedOf(done, all.length)
            : l10n.registeredOf(done, all.length),
        takesFocus: true,
        answer: form.outcomes,
      ),
      const SizedBox(height: AppSpacing.sm),
      if (done > 0 && !sample)
        Text(l10n.validThrough(longDate(form.value(Field.expiresOn)))),
      const SizedBox(height: AppSpacing.md),
    ];
  }

  Widget _action(Widget button) => Padding(
    padding: const EdgeInsets.only(top: AppSpacing.sm),
    child: Align(alignment: Alignment.centerLeft, child: button),
  );

  Widget _retryButton(AppLocalizations l10n, int count) {
    if (!form.retrying) {
      return OutlinedButton(
        onPressed: form.sending ? null : form.retry,
        child: Text(count > 1 ? l10n.tryAgainCount(count) : l10n.tryAgain),
      );
    }
    return OutlinedButton.icon(
      onPressed: null,
      icon: const SizedBox.square(
        dimension: AppSpacing.md,
        child: CircularProgressIndicator(strokeWidth: 2),
      ),
      label: Text(sendingLabel(l10n, form)),
    );
  }

  List<Widget> _simulation(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final List<Part> combinations = _combinations;
    final bool many = combinations.length > 1;
    String? known(Part part) => switch (form.outcomes[part]) {
      RegistrationRefused(:final String? expiresOn) => l10n.errorDuplicate(
        longDate(expiresOn!),
      ),
      _ => null,
    };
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
      if (combinations.isNotEmpty) ...<Widget>[
        SectionTitle(engineLabel(l10n, Engine.hook.name)),
        if (!many) Text('${l10n.awsAccount}: ${combinations.single.account}'),
        Text('${l10n.stack}: ${storedStackName(form.value(Field.stackName))}'),
        for (final (int i, Part part) in combinations.indexed) ...<Widget>[
          if (many)
            Text('${i + 1}. ${l10n.combination(part.account, part.region)}'),
          if (known(part) case final String cause) Text(cause),
        ],
        Text('${l10n.expires}: ${longDate(form.value(Field.expiresOn))}'),
      ],
      for (final Part part in form.outcomes.keys)
        if (part.engine == Engine.checkov) ...<Widget>[
          SectionTitle(engineLabel(l10n, part.engine.name)),
          Text('${l10n.repository}: ${form.value(Field.repo)}'),
          if (known(part) case final String cause) Text(cause),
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
    this.header = true,
    this.announced = true,
    this.followsAnswer = true,
  });

  final IconData icon;
  final Color color;
  final String text;

  /// The first one gets the focus when the result opens.
  final bool takesFocus;

  /// What it is the title of; a new one moves the focus here.
  final Object? answer;

  final bool header;

  /// False where a summary already says it.
  final bool announced;

  /// False beside a summary, which keeps the focus after a new try.
  final bool followsAnswer;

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
    if (widget.followsAnswer && oldWidget.answer != widget.answer) {
      _requestFocus();
    }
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
        header: widget.header,
        liveRegion: widget.announced,
        child: Focus(
          focusNode: _focus,
          canRequestFocus: widget.followsAnswer,
          skipTraversal: !widget.followsAnswer,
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
    required this.part,
    required this.many,
    required this.first,
    required this.actions,
  });

  final RegistrationForm form;
  final Browser browser;
  final Part part;

  /// One line among several combinations, under their summary.
  final bool many;
  final bool first;

  /// The buttons that follow this part.
  final List<Widget> actions;

  Engine get engine => part.engine;
  RegistrationOutcome? get outcome => form.outcomes[part];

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
    final bool doubtful = form.doubtful(part);
    final (IconData icon, Color color, String state) = switch (outcome) {
      _ when doubtful => (
        Icons.help_outline,
        status.warning,
        l10n.stateNotConfirmed,
      ),
      null => (
        Icons.remove_circle_outline,
        theme.colorScheme.onSurfaceVariant,
        l10n.stateNotSent,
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
    final bool line = many && hook;
    // Beside a summary, which already speaks for what went well.
    final bool silent = line || (many && outcome is RegistrationAccepted);
    final List<Widget> details = doubtful
        ? <Widget>[Text(l10n.resultNotConfirmed), ..._causeAfterUnclear(l10n)]
        : _details(context, l10n);
    return Padding(
      padding: EdgeInsets.only(bottom: line ? AppSpacing.md : AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          _Heading(
            icon: icon,
            color: color,
            text: line
                ? l10n.combinationState(part.account, part.region, state)
                : l10n.engineState(engineLabel(l10n, engine.name), state),
            takesFocus: !many && first,
            answer: outcome,
            header: !line,
            announced: !silent,
            followsAnswer: !many,
          ),
          if (details.isNotEmpty) const SizedBox(height: AppSpacing.sm),
          ...details,
          ...actions,
        ],
      ),
    );
  }

  List<Widget> _details(BuildContext context, AppLocalizations l10n) {
    switch (outcome) {
      case null:
        return const <Widget>[];
      case RegistrationAccepted(:final String? entry, :final repositoryUrl):
        if (entry != null) {
          return <Widget>[
            if (form.replacesExpired(part))
              WarningLine(
                l10n.replaceExpiredEntry,
                padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              ),
            _Entry(entry),
            ..._steps(l10n, repositoryUrl!),
          ];
        }
        return <Widget>[
          // With many combinations the date is said once, with the totals.
          if (engine == Engine.hook && !many)
            Text(l10n.validThrough(longDate(form.value(Field.expiresOn)))),
        ];
      case final RegistrationRefused refusal:
        return _refusal(l10n, refusal);
      case RegistrationUnconfirmed(:final String? reference):
        return <Widget>[
          Text(
            engine == Engine.hook
                ? l10n.resultNotConfirmed
                : _unexpected(l10n, reference),
          ),
        ];
    }
  }

  /// The cause of a later answer, without saying that nothing was registered.
  List<Widget> _causeAfterUnclear(AppLocalizations l10n) {
    final RegistrationOutcome? later = outcome;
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
      RefusalKind.unavailable => <Widget>[Text(l10n.hookNotAvailableNow)],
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
        Text(switch (engine) {
          Engine.checkov => l10n.checkovNotAvailable,
          // "Nothing was registered" would deny the other combinations.
          Engine.hook when many => l10n.hookNotAvailableNow,
          Engine.hook => l10n.hookNotAvailable,
        }),
      ],
      RefusalKind.tooManyRequests => <Widget>[Text(l10n.tooManyRequests)],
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
