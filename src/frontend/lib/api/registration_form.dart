import 'dart:async';

import 'package:flutter/foundation.dart';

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

  final Map<Field, String> _values = <Field, String>{};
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

  /// The engines that once had an unclear answer, for the whole attempt: what
  /// was sent may have been stored.
  final Set<Engine> _unclear = <Engine>{};

  /// What the server found wrong, with the value it was found in.
  final Map<Field, (Problem, String)> _refused = <Field, (Problem, String)>{};
  Map<Engine, RegistrationOutcome> _outcomes =
      const <Engine, RegistrationOutcome>{};

  /// The engine being sent again.
  Engine? _retrying;

  /// Changes when the form is emptied, so a late answer is dropped.
  int _visit = 0;

  FormStep get step => _step;
  bool get sending => _sending;

  /// The rules are being read before the review.
  bool get checking => _checking;
  Engine? get retrying => _retrying;

  /// Nothing was registered, prepared nor simulated.
  bool get nothingAccepted => !_outcomes.values.any(
    (RegistrationOutcome answer) => answer is RegistrationAccepted,
  );

  /// Back to the values only when nothing may have been stored, so no other
  /// exception can be sent beside it. Preparing a Checkov entry stores nothing.
  bool get canFix =>
      _step == FormStep.done &&
      !_sending &&
      !_unclear.contains(Engine.hook) &&
      nothingAccepted;

  /// What is shown of the [engine] part must still say that it is not known
  /// whether an earlier answer was lost after the hook was stored.
  bool doubtful(Engine engine) =>
      engine == Engine.hook &&
      _unclear.contains(engine) &&
      switch (_outcomes[engine]) {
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
  Map<Engine, RegistrationOutcome> get outcomes => _outcomes;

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
    _outcomes = const <Engine, RegistrationOutcome>{};
    _unclear.clear();
    onUnsent(false);
  }

  @override
  void notifyListeners() {
    onUnsent(dirty);
    super.notifyListeners();
  }

  void _forget() {
    _values.clear();
    _chosen.clear();
    _controlId = null;
    _quick = null;
    _attempted = false;
    _sending = false;
    _checking = false;
    _retrying = null;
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

  bool get dirty =>
      _step != FormStep.done &&
      (_controlId != null || _values.values.any((String v) => v.isNotEmpty));

  EngineOffer offer(Engine engine) {
    final bool down =
        _catalog?.sources.any(
          (DataSource source) =>
              source.name == engine.name && !source.available,
        ) ??
        false;
    if (down) return EngineOffer.unavailable;
    if (!(control?.engines.contains(engine.name) ?? false)) {
      return EngineOffer.notChecked;
    }
    return (rules?.engines.contains(engine) ?? false)
        ? EngineOffer.available
        : EngineOffer.unavailable;
  }

  /// The user chooses only when the control has both engines.
  bool get choosesEngines => (control?.engines.length ?? 0) > 1;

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
      if (selected == null || !selected.engines.contains(engine.name)) {
        _chosen.remove(engine);
        _clearScope(engine);
      }
    }
    if (!(selected?.regions.contains(value(Field.region)) ?? false)) {
      _values.remove(Field.region);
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

  void _clearScope(Engine engine) =>
      Field.scope[engine]!.forEach(_values.remove);

  void set(Field field, String text) {
    if (value(field) == text) return;
    _values[field] = text;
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
    return <Field, Problem>{
      if (selected == null) Field.controlId: Problem.required,
      if (selected != null && used.isEmpty) Field.engine: Problem.required,
      for (final Engine engine in used)
        ...scopeProblems(
          engine,
          _values,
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

  /// The date of the active exception that has the key of the [engine] part.
  /// The page checks Checkov, and in sample mode the hooks too; with real data
  /// the server checks those.
  String? duplicateOf(Engine engine) {
    if ((engine == Engine.hook && !(_data?.sample ?? false)) ||
        !engines.contains(engine) ||
        Field.scope[engine]!.any(problems.containsKey)) {
      return null;
    }
    return matchExceptions(
      requestBody(engine, _controlId!, _values),
      _data!.entries,
      rules!.firstDate,
    ).$2;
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
      engines.every((Engine e) => duplicateOf(e) == null);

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

  /// Sends one request per engine, once: a second confirmation does nothing.
  Future<void> confirm() async {
    if (_step != FormStep.review || _sending) return;
    final int visit = _visit;
    final (bool, bool, String) shown = _shownInReview;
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
    await _send(engines);
  }

  (bool, bool, String) get _shownInReview =>
      (sample, modeConflict, _held(Field.engine));

  /// Sends again the part that failed, with the values it had.
  Future<void> retry(Engine engine) async {
    if (_step != FormStep.done || _sending) return;
    _retrying = engine;
    await _send(<Engine>[engine]);
  }

  Future<void> _send(List<Engine> used) async {
    _sending = true;
    notifyListeners();
    final int visit = _visit;
    final List<RegistrationOutcome> answers;
    try {
      answers = await Future.wait(<Future<RegistrationOutcome>>[
        for (final Engine engine in used)
          api.register(requestBody(engine, _controlId!, _values)),
      ]);
    } on SessionEnded {
      // The data goes with the session.
      return;
    }
    if (visit != _visit) return;
    _sending = false;
    _retrying = null;
    _step = FormStep.done;
    _outcomes = <Engine, RegistrationOutcome>{
      ..._outcomes,
      ...Map<Engine, RegistrationOutcome>.fromIterables(used, answers),
    };
    for (final (int i, RegistrationOutcome answer) in answers.indexed) {
      if (answer is RegistrationUnconfirmed) _unclear.add(used[i]);
    }
    // A part that succeeded, or may have, stays on screen, with its values.
    if (nothingAccepted &&
        _unclear.isEmpty &&
        answers.any(
          (RegistrationOutcome answer) =>
              answer is RegistrationRefused &&
              answer.kind == RefusalKind.forbidden,
        )) {
      _denied = true;
      _forget();
    }
    notifyListeners();
  }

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
    _outcomes = const <Engine, RegistrationOutcome>{};
    notifyListeners();
    unawaited(_reread());
  }

  /// Whether an expired entry of the list has the key of the [engine] part.
  bool replacesExpired(Engine engine) =>
      matchExceptions(
        requestBody(engine, _controlId!, _values),
        _data!.entries,
        rules!.firstDate,
      ).$1 ==
      Match.replacesExpired;
}
