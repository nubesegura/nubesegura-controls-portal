import 'dart:async';

import 'package:flutter/foundation.dart';

import '../session/return_address.dart';
import '../session/session.dart';
import 'api_client.dart';
import 'load_controller.dart';
import 'models.dart';
import 'registration.dart';
import 'registration_outcome.dart';

/// Whether an engine can be chosen for a control.
enum EngineOffer { notChecked, unavailable, available }

enum FormStep { editing, review, done }

/// The exception being written, only in memory and only while its screen is
/// open: nothing of it goes to the address or to the storage of the browser.
class RegistrationForm extends ChangeNotifier {
  RegistrationForm({
    required this.api,
    required this.catalog,
    required this.sampleBuild,
    required this.onUnsent,
  });

  final ApiClient api;
  final LoadController<Catalog> catalog;

  /// The build says its data is fake, whatever the server answers.
  final bool sampleBuild;

  /// Told whether there is data that leaving would lose.
  final ValueChanged<bool> onUnsent;

  /// The list of exceptions: it carries the rules of the form, and says who
  /// may use it.
  LoadController<ExceptionList>? list;

  /// Under [Field.accountId], the text left in the account field.
  final Map<Field, String> _values = <Field, String>{};
  final List<String> _accounts = <String>[];
  final Set<String> _regions = <String>{};

  /// The user asked to add the text of the account field as it is.
  bool _addAsked = false;
  final Set<Engine> _chosen = <Engine>{};
  String? _controlId;
  QuickDuration? _quick;
  FormStep _step = FormStep.editing;
  bool _attempted = false;
  bool _sending = false;
  bool _denied = false;
  bool _checking = false;

  /// The next reading of the list was not asked for by the user.
  bool _unattended = false;

  /// The parts that once had an unclear answer, for the whole attempt: what
  /// was sent may have been stored.
  final Set<Part> _unclear = <Part>{};

  /// What the server found wrong, with the value it was found in.
  final Map<Field, (Problem, String)> _refused = <Field, (Problem, String)>{};
  Map<Part, RegistrationOutcome?> _outcomes =
      const <Part, RegistrationOutcome?>{};

  /// Not sent because the page knew of an active exception with their key.
  Set<Part> _skipped = const <Part>{};
  bool _retrying = false;
  ({Engine engine, int position, int total})? _progress;

  /// Changes when the form is emptied, so a late answer is dropped.
  int _visit = 0;

  FormStep get step => _step;
  bool get sending => _sending;

  /// The rules are being read before the review.
  bool get checking => _checking;
  bool get retrying => _retrying;

  /// What is being sent now, and which one of those of its engine.
  ({Engine engine, int position, int total})? get progress => _progress;

  /// Nothing was registered, prepared nor simulated.
  bool get nothingAccepted =>
      _outcomes.values.whereType<RegistrationAccepted>().isEmpty;

  /// Back to the values only when nothing may have been stored, so no other
  /// exception can be sent beside it. Preparing a Checkov entry stores nothing.
  bool get canFix =>
      _step == FormStep.done &&
      !_sending &&
      !_unclear.any((Part part) => part.engine == Engine.hook) &&
      nothingAccepted;

  /// What is shown of the [part] must still say that it is not known
  /// whether an earlier answer was lost after the hook was stored.
  bool doubtful(Part part) =>
      part.engine == Engine.hook &&
      _unclear.contains(part) &&
      switch (_outcomes[part]) {
        RegistrationRefused() => true,
        RegistrationAccepted(:final RegistrationResult result) =>
          result == RegistrationResult.simulated && !_siteAndServerSample,
        _ => false,
      };

  /// A registration answered that the user has no access.
  bool get denied => _denied;

  /// The errors are shown from the first try to review.
  bool get attempted => _attempted;
  QuickDuration? get quick => _quick;

  /// The answer of each part of the submission, in the order of sending; null
  /// for one that was not sent.
  Map<Part, RegistrationOutcome?> get outcomes => _outcomes;
  bool skipped(Part part) => _skipped.contains(part);

  /// What was not registered and a new try can solve. Nothing without access.
  List<Part> get retryable => _outcomes.values.any(_forbidden)
      ? const <Part>[]
      : <Part>[
          for (final MapEntry<Part, RegistrationOutcome?> e
              in _outcomes.entries)
            if (switch (e.value) {
              null || RegistrationUnconfirmed() => true,
              RegistrationRefused(:final RefusalKind kind) =>
                kind == RefusalKind.unavailable ||
                    kind == RefusalKind.tooManyRequests,
              RegistrationAccepted() => false,
            })
              e.key,
        ];

  static bool _forbidden(RegistrationOutcome? answer) =>
      answer is RegistrationRefused && answer.kind == RefusalKind.forbidden;

  /// Empties the form and reads the list again.
  void open() {
    close();
    list =
        LoadController<ExceptionList>(
            api.exceptions,
            refetch: () => api.exceptions(unattended: _unattended),
          )
          ..addListener(notifyListeners)
          ..load();
    notifyListeners();
  }

  /// Forgets everything. Says nothing: the screen that showed it is leaving.
  void close() {
    _visit++;
    list?.dispose();
    list = null;
    _forget();
    _denied = false;
    _step = FormStep.editing;
    _outcomes = const <Part, RegistrationOutcome?>{};
    _skipped = const <Part>{};
    _unclear.clear();
    onUnsent(false);
  }

  @override
  void notifyListeners() {
    onUnsent(dirty || _sending);
    super.notifyListeners();
  }

  void _forget() {
    _values.clear();
    _accounts.clear();
    _regions.clear();
    _addAsked = false;
    _chosen.clear();
    _controlId = null;
    _quick = null;
    _attempted = false;
    _sending = false;
    _checking = false;
    _retrying = false;
    _progress = null;
    _refused.clear();
  }

  @override
  void dispose() {
    close();
    super.dispose();
  }

  ExceptionList? get _data => switch (list?.state) {
    Loaded<ExceptionList>(:final ExceptionList data) => data,
    _ => null,
  };

  Catalog? get _catalog => switch (catalog.state) {
    Loaded<Catalog>(:final Catalog data) => data,
    _ => null,
  };

  RegistrationRules? get rules => _data?.registration;

  bool get _siteAndServerSample =>
      sampleBuild && (_data?.sample ?? false) && (_catalog?.sample ?? false);

  /// Sample data: once something was accepted, what the server did says it;
  /// before, only the site and every answer of the server together.
  bool get sample {
    final Iterable<RegistrationAccepted> accepted = _outcomes.values
        .whereType<RegistrationAccepted>();
    if (accepted.isEmpty) return _siteAndServerSample;
    return accepted.every(
      (RegistrationAccepted a) => a.result == RegistrationResult.simulated,
    );
  }

  /// The site, the catalog and the list do not agree on sample data.
  bool get modeConflict {
    final ExceptionList? data = _data;
    final Catalog? known = _catalog;
    return data != null &&
        known != null &&
        (data.sample != sampleBuild || known.sample != sampleBuild);
  }

  List<Control> get controls => _catalog?.controls ?? const <Control>[];

  /// No catalog answered, so no control can be chosen.
  bool get catalogUnavailable {
    final Catalog? data = _catalog;
    return data != null &&
        data.controls.isEmpty &&
        data.sources.any((DataSource source) => !source.available);
  }

  Control? get control =>
      controls.where((Control control) => control.id == _controlId).firstOrNull;

  bool get wholeStack => rules?.stackControls.contains(_controlId) ?? false;

  String value(Field field) => _values[field] ?? '';

  /// The accounts in the list.
  List<String> get accounts => List<String>.unmodifiable(_accounts);

  /// The chosen Regions, in the order of the control.
  List<String> get regions => <String>[
    for (final String region in control?.regions ?? const <String>[])
      if (_regions.contains(region)) region,
  ];

  /// The accounts a submission would have now: the list, and a valid one still
  /// in the field.
  List<String> get countedAccounts {
    final String typed = value(Field.accountId);
    return <String>[
      ..._accounts,
      if (_accountProblem(typed) == null && !_accounts.contains(typed)) typed,
    ];
  }

  static Problem? _accountProblem(String account) => scopeProblems(
    Engine.hook,
    <Field, String>{Field.accountId: account},
    regions: const <String>[],
    wholeStack: false,
  )[Field.accountId];

  /// The account the user asked to add is already in the list.
  bool get repeatedAccount =>
      _addAsked && _accounts.contains(value(Field.accountId));

  /// The user asked to add what is in the field, so its error is due.
  bool get addAsked => _addAsked;

  /// Moves the account of the field to the list; false when there is none or
  /// it stays there, with its cause.
  bool addAccount() {
    final String typed = value(Field.accountId);
    if (typed.isEmpty) return false;
    final bool fits =
        _accountProblem(typed) == null && !_accounts.contains(typed);
    _addAsked = !fits;
    if (fits) {
      _accounts.add(typed);
      _values.remove(Field.accountId);
    }
    notifyListeners();
    return fits;
  }

  void removeAccount(String account) {
    _accounts.remove(account);
    _addAsked = false;
    notifyListeners();
  }

  void chooseRegion(String region, {required bool chosen}) {
    chosen ? _regions.add(region) : _regions.remove(region);
    notifyListeners();
  }

  bool get tooManyCombinations =>
      engines.contains(Engine.hook) &&
      countedAccounts.length * regions.length > maxCombinations;

  /// What a submission would send, in order: the Checkov entry is the last.
  List<Part> get parts => <Part>[
    for (final Engine engine in engines)
      if (engine == Engine.hook)
        for (final String account in countedAccounts)
          for (final String region in regions)
            (engine: engine, account: account, region: region)
      else
        (engine: engine, account: '', region: ''),
  ];

  /// The values of the request of one [part].
  Map<Field, String> valuesOf(Part part) => <Field, String>{
    ..._values,
    if (part.engine == Engine.hook) ...<Field, String>{
      Field.accountId: part.account,
      Field.region: part.region,
    },
  };

  Map<String, String> _body(Part part) =>
      requestBody(part.engine, _controlId!, valuesOf(part));

  bool get dirty =>
      _step != FormStep.done &&
      (_controlId != null ||
          _accounts.isNotEmpty ||
          _regions.isNotEmpty ||
          _values.values.any((String v) => v.isNotEmpty));

  EngineOffer offer(Engine engine) {
    // Not even said to be down: there is no hook for this control.
    if (engine == Engine.hook && control?.cloud == 'GCP') {
      return EngineOffer.notChecked;
    }
    final bool down =
        _catalog?.sources.any(
          (DataSource source) =>
              source.name == engine.name && !source.available,
        ) ??
        false;
    if (down) return EngineOffer.unavailable;
    if (!(control?.exceptionEngines.contains(engine.name) ?? false)) {
      return EngineOffer.notChecked;
    }
    return (rules?.engines.contains(engine) ?? false)
        ? EngineOffer.available
        : EngineOffer.unavailable;
  }

  /// The user chooses only when the control has both engines.
  bool get choosesEngines => (control?.exceptionEngines.length ?? 0) > 1;

  /// The engines the exception is for, in a fixed order.
  List<Engine> get engines => <Engine>[
    for (final Engine engine in Engine.values)
      if (offer(engine) == EngineOffer.available &&
          (!choosesEngines || _chosen.contains(engine)))
        engine,
  ];

  void selectControl(String? id) {
    _controlId = id;
    if (id == null) {
      _chosen.clear();
    }
    final Control? selected = control;
    for (final Engine engine in Engine.values) {
      if (selected == null ||
          !selected.exceptionEngines.contains(engine.name)) {
        _chosen.remove(engine);
        // While another control is being searched, the values wait for it.
        if (selected != null) _clearScope(engine);
      }
    }
    if (selected != null) {
      _regions.removeWhere((String r) => !selected.regions.contains(r));
    }
    if (wholeStack) _values.remove(Field.logicalId);
    notifyListeners();
  }

  void chooseEngine(Engine engine, {required bool chosen}) {
    if (chosen) {
      _chosen.add(engine);
    } else {
      _chosen.remove(engine);
      _clearScope(engine);
    }
    notifyListeners();
  }

  void _clearScope(Engine engine) {
    Field.scope[engine]!.forEach(_values.remove);
    if (engine != Engine.hook) return;
    _accounts.clear();
    _regions.clear();
    _addAsked = false;
  }

  void set(Field field, String text) {
    if (value(field) == text) return;
    _values[field] = text;
    if (field == Field.accountId) _addAsked = false;
    // A date changed by hand leaves no duration selected.
    if (field == Field.expiresOn) _quick = null;
    notifyListeners();
  }

  void pick(QuickDuration duration) {
    final String? date = quickDurations(rules!)[duration];
    if (date == null) return;
    _values[Field.expiresOn] = date;
    _quick = duration;
    notifyListeners();
  }

  /// What is wrong now, whether or not it is shown yet.
  Map<Field, Problem> get problems {
    final RegistrationRules? known = rules;
    final Control? selected = control;
    if (known == null) return const <Field, Problem>{};
    final List<Engine> used = engines;
    final String typed = value(Field.accountId);
    // The rules of one request, with any one of the chosen values.
    final Map<Field, String> one = <Field, String>{
      ..._values,
      Field.accountId: typed.isEmpty ? _accounts.firstOrNull ?? '' : typed,
      Field.region: regions.firstOrNull ?? '',
    };
    return <Field, Problem>{
      if (selected == null) Field.controlId: Problem.required,
      if (selected != null && used.isEmpty) Field.engine: Problem.required,
      for (final Engine engine in used)
        ...scopeProblems(
          engine,
          one,
          regions: selected!.regions,
          wholeStack: wholeStack,
        ),
      Field.expiresOn: ?dateProblem(value(Field.expiresOn), known),
      Field.reason: ?reasonProblem(value(Field.reason)),
    };
  }

  /// The value a cause of the server was about.
  String _held(Field field) => switch (field) {
    Field.controlId => _controlId ?? '',
    Field.engine => engines.map((Engine e) => e.name).join(' '),
    Field.accountId => <String>[
      ..._accounts,
      value(field),
    ].where((String a) => a.isNotEmpty).join(' '),
    Field.region => regions.join(' '),
    _ => value(field),
  };

  bool _onForm(Field field) => switch (field) {
    Field.controlId || Field.engine || Field.expiresOn || Field.reason => true,
    Field.logicalId when wholeStack => false,
    _ => engines.any((Engine e) => Field.scope[e]!.contains(field)),
  };

  /// What the fields show: what the page finds, and what the server found in
  /// a value that has not changed since.
  Map<Field, Problem> get shownProblems => <Field, Problem>{
    for (final MapEntry<Field, (Problem, String)> cause in _refused.entries)
      if (_onForm(cause.key) && _held(cause.key) == cause.value.$2)
        cause.key: cause.value.$1,
    ...problems,
  };

  /// The date of the active exception that has the key of the [part]. The page
  /// checks Checkov, and in sample mode the hooks too; with real data the
  /// server checks those.
  String? duplicateOf(Part part) {
    if ((part.engine == Engine.hook && !(_data?.sample ?? false)) ||
        Field.scope[part.engine]!.any(problems.containsKey)) {
      return null;
    }
    return matchExceptions(_body(part), _data!.entries, rules!.firstDate).$2;
  }

  /// Every part has an active exception already, so there is nothing to send.
  bool get onlyDuplicates {
    final List<Part> all = parts;
    return all.isNotEmpty && all.every((Part p) => duplicateOf(p) != null);
  }

  /// False when the list could not read the source of Checkov exceptions.
  bool get checkovDuplicatesChecked =>
      _data?.sources.every(
        (DataSource source) =>
            source.name != Engine.checkov.name || source.available,
      ) ??
      false;

  bool get _valid =>
      shownProblems.isEmpty &&
      !repeatedAccount &&
      !tooManyCombinations &&
      !onlyDuplicates;

  /// The UTC day changed: the rules are read again, unless the values are on
  /// their way or already sent.
  Future<void> refresh() async {
    if (!_sending) await _reread(unattended: true);
  }

  /// Reads the rules and the mode again, keeping the values. A review that no
  /// longer holds goes back to the form.
  Future<void> _reread({bool unattended = false}) async {
    final LoadController<ExceptionList>? reading = list;
    if (reading == null || _step == FormStep.done) return;
    _unattended = unattended;
    await reading.refresh();
    if (!identical(reading, list)) return;
    if (reading.state case Failed<ExceptionList>(
      failure: ApiFailure(kind: ApiFailureKind.forbidden),
    )) {
      _denied = true;
      _forget();
    }
    final RegistrationRules? known = rules;
    if (known != null) {
      if (wholeStack) _values.remove(Field.logicalId);
      if (_quick != null &&
          quickDurations(known)[_quick] != value(Field.expiresOn)) {
        _quick = null;
      }
      if (_step == FormStep.review && !_valid) {
        _step = FormStep.editing;
        _attempted = true;
      }
    }
    notifyListeners();
  }

  /// Goes to the review with the rules of now; false, showing the errors,
  /// when something is wrong.
  Future<bool> review() async {
    if (rules == null || _checking) return false;
    final int visit = _visit;
    _checking = true;
    if (engines.contains(Engine.hook)) addAccount();
    notifyListeners();
    await _reread();
    if (visit != _visit) return false;
    _checking = false;
    if (rules != null) {
      _attempted = true;
      if (_valid) _step = FormStep.review;
    }
    notifyListeners();
    return _step == FormStep.review;
  }

  /// Back from the review, with every value.
  void edit() {
    if (_step != FormStep.review || _sending) return;
    _step = FormStep.editing;
    notifyListeners();
  }

  /// Sends the submission once: a second confirmation does nothing.
  Future<void> confirm() async {
    if (_step != FormStep.review || _sending) return;
    final int visit = _visit;
    final (bool, bool, String, String) shown = _shownInReview;
    _sending = true;
    notifyListeners();
    await _reread();
    if (visit != _visit) return;
    // Nothing is sent when what the button promised is no longer so.
    if (_data == null || _step != FormStep.review || shown != _shownInReview) {
      _sending = false;
      notifyListeners();
      return;
    }
    final Map<Part, String?> known = <Part, String?>{
      for (final Part part in parts) part: duplicateOf(part),
    };
    _skipped = <Part>{
      for (final Part part in known.keys)
        if (known[part] != null) part,
    };
    _outcomes = <Part, RegistrationOutcome?>{
      for (final Part part in known.keys)
        part: known[part] == null
            ? null
            : RegistrationRefused(
                RefusalKind.duplicate,
                expiresOn: known[part],
              ),
    };
    await _send(<Part>[
      for (final Part part in known.keys)
        if (known[part] == null) part,
    ]);
  }

  (bool, bool, String, String) get _shownInReview => (
    sample,
    modeConflict,
    _held(Field.engine),
    parts.where((Part part) => duplicateOf(part) == null).join(),
  );

  /// Sends again what was not registered and can be, with the values it had.
  Future<void> retry() async {
    if (_step != FormStep.done || _sending || retryable.isEmpty) return;
    _retrying = true;
    await _send(retryable);
  }

  /// One request at a time. After an answer that is not "accepted", "duplicate"
  /// or "not valid" no more combinations leave; only the loss of access also
  /// stops the Checkov entry.
  Future<void> _send(List<Part> used) async {
    _sending = true;
    final int visit = _visit;
    final Session session = api.session..returnWhileSending = exceptionsPath;
    final Map<Part, RegistrationOutcome?> answers =
        <Part, RegistrationOutcome?>{..._outcomes};
    final Map<Engine, int> totals = <Engine, int>{
      for (final Engine engine in Engine.values)
        engine: used.where((Part p) => p.engine == engine).length,
    };
    final Map<Engine, int> position = <Engine, int>{};
    bool stopped = false;
    bool denied = false;
    try {
      for (final Part part in used) {
        // What is not sent keeps the answer it had.
        if (denied || (stopped && part.engine == Engine.hook)) continue;
        final int number = position[part.engine] =
            (position[part.engine] ?? 0) + 1;
        _progress = (
          engine: part.engine,
          position: number,
          total: totals[part.engine]!,
        );
        notifyListeners();
        final RegistrationOutcome answer = await api.register(_body(part));
        if (visit != _visit) return;
        answers[part] = answer;
        if (answer is RegistrationUnconfirmed) _unclear.add(part);
        denied = _forbidden(answer);
        stopped = !_goesOn(answer);
      }
    } on SessionEnded {
      // The data goes with the session.
      return;
    } finally {
      session.returnWhileSending = null;
    }
    _sending = false;
    _retrying = false;
    _progress = null;
    _step = FormStep.done;
    _outcomes = answers;
    // A part that succeeded, or may have, stays on screen, with its values.
    if (nothingAccepted && _unclear.isEmpty && answers.values.any(_forbidden)) {
      _denied = true;
      _forget();
    }
    notifyListeners();
  }

  static bool _goesOn(RegistrationOutcome answer) => switch (answer) {
    RegistrationAccepted() => true,
    RegistrationRefused(:final RefusalKind kind) =>
      kind == RefusalKind.duplicate || kind == RefusalKind.invalid,
    RegistrationUnconfirmed() => false,
  };

  /// Back to the values after the server found them wrong, with its causes and
  /// the rules of now.
  void fix() {
    if (!canFix) return;
    _refused
      ..clear()
      ..addAll(<Field, (Problem, String)>{
        for (final RegistrationRefused refusal
            in _outcomes.values.whereType<RegistrationRefused>())
          for (final (Field field, Problem problem) in refusal.problems)
            field: (problem, _held(field)),
      });
    _step = FormStep.editing;
    _attempted = true;
    _outcomes = const <Part, RegistrationOutcome?>{};
    _skipped = const <Part>{};
    notifyListeners();
    unawaited(_reread());
  }

  /// Whether an expired entry of the list has the key of the [part].
  bool replacesExpired(Part part) =>
      matchExceptions(_body(part), _data!.entries, rules!.firstDate).$1 ==
      Match.replacesExpired;
}
