import 'package:material_ui/material_ui.dart';

import '../api/models.dart';
import '../api/registration.dart';
import '../api/registration_form.dart';
import '../app/app_theme.dart';
import '../l10n/app_localizations.dart';
import 'account_tags.dart';
import 'control_picker.dart';
import 'field_problems.dart';
import 'labels.dart';
import 'registration_page.dart';
import 'sample_strip.dart';

/// Width of a Region beside the others.
const double _regionWidth = 200;

/// The form of a new exception.
class RegistrationFields extends StatefulWidget {
  const RegistrationFields({
    super.key,
    required this.form,
    required this.onCancel,
  });

  final RegistrationForm form;
  final VoidCallback onCancel;

  @override
  State<RegistrationFields> createState() => _RegistrationFieldsState();
}

class _RegistrationFieldsState extends State<RegistrationFields> {
  /// In the order of the screen, which is the order of the first error.
  static const List<Field> _order = <Field>[
    Field.controlId,
    Field.engine,
    Field.accountId,
    Field.region,
    Field.stackName,
    Field.logicalId,
    Field.repo,
    Field.branch,
    Field.resource,
    Field.expiresOn,
    Field.reason,
  ];

  final Map<Field, FocusNode> _focus = <Field, FocusNode>{
    for (final Field field in _order) field: FocusNode(),
  };

  RegistrationForm get _form => widget.form;

  /// An account left the list, so the new total is due even when it is zero.
  bool _removed = false;

  @override
  void dispose() {
    for (final FocusNode node in _focus.values) {
      node.dispose();
    }
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    // Back from a refusal or from a review that no longer holds.
    if (_form.attempted) _focusFirstError();
  }

  /// Enter and "Add": the field stays ready for the next account.
  void _addAccount() {
    _form.addAccount();
    _focus[Field.accountId]!.requestFocus();
  }

  Future<void> _review() async {
    if (await _form.review() || !mounted) return;
    _focusFirstError();
  }

  void _focusFirstError() {
    final Map<Field, Problem> problems = _form.shownProblems;
    final Set<Engine> duplicated = _duplicates().keys.toSet();
    final Field? first = _order
        .where(
          (Field field) =>
              problems.containsKey(field) ||
              (field == Field.accountId &&
                  (_form.repeatedAccount ||
                      duplicated.contains(Engine.hook))) ||
              (field == Field.region && _form.tooManyCombinations) ||
              (field == Field.repo && duplicated.contains(Engine.checkov)),
        )
        .firstOrNull;
    if (first == null) return;
    // After the frame that draws the errors.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final FocusNode node = _focus[first]!;
      node.requestFocus();
      if (node.context case final BuildContext context) {
        Scrollable.ensureVisible(context, alignment: 0.5);
      }
    });
  }

  /// The active exceptions of each engine, only when they leave nothing to
  /// send.
  Map<Engine, List<(Part, String)>> _duplicates() {
    final Map<Engine, List<(Part, String)>> found =
        <Engine, List<(Part, String)>>{};
    if (!_form.onlyDuplicates) return found;
    for (final Part part in _form.parts) {
      found.putIfAbsent(part.engine, () => <(Part, String)>[]).add((
        part,
        _form.duplicateOf(part)!,
      ));
    }
    return found;
  }

  String? _error(AppLocalizations l10n, Field field) {
    if (field == Field.accountId) {
      if (_form.repeatedAccount) return l10n.errorAccountRepeated;
      if (_form.addAsked) {
        final Problem? asked = _form.shownProblems[field];
        if (asked != null) {
          return problemText(l10n, field, asked, _form.rules!);
        }
      }
    }
    final Problem? problem = _form.attempted
        ? _form.shownProblems[field]
        : null;
    return problem == null
        ? null
        : problemText(l10n, field, problem, _form.rules!);
  }

  Widget _text(
    AppLocalizations l10n,
    Field field,
    String label, {
    String? help,
    VoidCallback? onSubmitted,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: _Entry(
        key: ValueKey<Field>(field),
        value: _form.value(field),
        focusNode: _focus[field]!,
        onChanged: (String text) => _form.set(field, text),
        onSubmitted: onSubmitted ?? _review,
        decoration: InputDecoration(
          labelText: label,
          helperText: help,
          helperMaxLines: 4,
          errorText: _error(l10n, field),
          errorMaxLines: 4,
          border: const OutlineInputBorder(),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final Control? control = _form.control;
    final List<Engine> engines = _form.engines;
    final int errors = _form.attempted
        ? _form.shownProblems.length +
              (_form.repeatedAccount ? 1 : 0) +
              (_form.tooManyCombinations ? 1 : 0) +
              _duplicates().length
        : 0;
    return RegistrationPage(
      notice: errors == 0
          ? null
          : Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: _ErrorText(l10n.fieldsNeedAttention(errors), live: true),
            ),
      secondary: TextButton(
        onPressed: widget.onCancel,
        child: Text(l10n.cancel),
      ),
      primary: FilledButton(
        onPressed: _form.checking ? null : _review,
        child: Text(l10n.reviewException),
      ),
      children: <Widget>[
        SectionTitle(l10n.control),
        ControlPicker(
          controls: _form.controls,
          selected: control,
          focusNode: _focus[Field.controlId]!,
          error: _error(l10n, Field.controlId),
          onSelected: (String? id) {
            _removed = false;
            _form.selectControl(id);
          },
        ),
        if (control != null) ..._engines(l10n, control),
        for (final Engine engine in engines) ..._scope(l10n, control!, engine),
        ..._expiry(l10n),
        SectionTitle(l10n.reason),
        _reason(l10n),
      ],
    );
  }

  List<Widget> _engines(AppLocalizations l10n, Control control) {
    final String? error = _error(l10n, Field.engine);
    final bool chooses = _form.choosesEngines;
    bool focusGiven = false;
    FocusNode? node() {
      if (focusGiven) return null;
      focusGiven = true;
      return _focus[Field.engine];
    }

    return <Widget>[
      SectionTitle(l10n.engine),
      if (chooses)
        for (final Engine engine in Engine.values)
          CheckboxListTile(
            focusNode: _form.offer(engine) == EngineOffer.available
                ? node()
                : null,
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            title: Text(engineLabel(l10n, engine.name)),
            subtitle: _form.offer(engine) == EngineOffer.available
                ? null
                : Text(l10n.notAvailableNow),
            value: _form.engines.contains(engine),
            onChanged: _form.offer(engine) == EngineOffer.available
                ? (bool? chosen) =>
                      _form.chooseEngine(engine, chosen: chosen ?? false)
                : null,
          )
      else
        for (final Engine engine in Engine.values) ...<Widget>[
          if (control.exceptionEngines.contains(engine.name)) ...<Widget>[
            Text(_onlyEngine(l10n, engine)),
            if (_form.offer(engine) != EngineOffer.available)
              WarningLine(
                l10n.engineNotAvailable(engineLabel(l10n, engine.name)),
                padding: const EdgeInsets.only(top: AppSpacing.xs),
              ),
          ] else if (_form.offer(engine) == EngineOffer.unavailable)
            WarningLine(
              l10n.engineNotAvailable(engineLabel(l10n, engine.name)),
              padding: const EdgeInsets.only(top: AppSpacing.xs),
            ),
        ],
      if (error != null)
        Focus(
          focusNode: chooses && focusGiven ? null : _focus[Field.engine],
          child: _ErrorText(error),
        ),
    ];
  }

  /// "Does not check" is only said when the catalog of the other engine
  /// answered.
  String _onlyEngine(AppLocalizations l10n, Engine engine) {
    final Engine other = engine == Engine.hook ? Engine.checkov : Engine.hook;
    if (_form.offer(other) != EngineOffer.notChecked) {
      return l10n.engineOnly(engineLabel(l10n, engine.name));
    }
    return engine == Engine.hook ? l10n.engineOnlyHook : l10n.engineOnlyCheckov;
  }

  List<Widget> _scope(AppLocalizations l10n, Control control, Engine engine) {
    final List<(Part, String)> duplicates = _form.attempted
        ? _duplicates()[engine] ?? const <(Part, String)>[]
        : const <(Part, String)>[];
    final Set<ScopeWarning> warnings = scopeWarnings(<Field, String>{
      Field.branch: _form.value(Field.branch),
      Field.resource: _form.value(Field.resource),
    });
    final String stack = _form.value(Field.stackName);
    return <Widget>[
      SectionTitle(l10n.whereItApplies(engineLabel(l10n, engine.name))),
      for (final (Part part, String date) in duplicates)
        Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.md),
          child: _ErrorText(
            duplicates.length == 1
                ? l10n.errorDuplicate(longDate(date))
                : l10n.fieldCause(
                    l10n.combination(part.account, part.region),
                    l10n.errorDuplicate(longDate(date)),
                  ),
            live: true,
          ),
        ),
      if (engine == Engine.hook) ...<Widget>[
        ..._accounts(l10n),
        ..._regions(l10n, control),
        _text(l10n, Field.stackName, l10n.stackName, help: l10n.stackHelp),
        if (storedStackName(stack) != stack)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.md),
            child: Text(l10n.stackNameCorrected(storedStackName(stack))),
          ),
        if (_form.wholeStack)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.md),
            child: Text(l10n.wholeStack),
          )
        else
          _text(
            l10n,
            Field.logicalId,
            l10n.logicalId,
            help: l10n.logicalIdHelp,
          ),
      ] else ...<Widget>[
        _text(l10n, Field.repo, l10n.repository, help: l10n.repositoryHelp),
        _text(l10n, Field.branch, l10n.branch, help: l10n.branchHelp),
        if (warnings.contains(ScopeWarning.everyBranch))
          _Warning(l10n.everyBranch),
        _text(
          l10n,
          Field.resource,
          l10n.resourceOptional,
          help: l10n.resourceHelp,
        ),
        if (warnings.contains(ScopeWarning.everyResource))
          _Warning(l10n.everyResource),
      ],
    ];
  }

  List<Widget> _accounts(AppLocalizations l10n) {
    return <Widget>[
      Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.sm),
        child: Text(
          l10n.accounts,
          style: Theme.of(context).textTheme.labelLarge,
        ),
      ),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Expanded(
            child: _text(
              l10n,
              Field.accountId,
              l10n.accountId,
              help: l10n.accountHelp,
              onSubmitted: _addAccount,
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Padding(
            // Centered beside the box of the field.
            padding: const EdgeInsets.only(top: AppSpacing.sm),
            child: OutlinedButton(
              onPressed: _addAccount,
              child: Text(l10n.addAccount),
            ),
          ),
        ],
      ),
      Padding(
        padding: EdgeInsets.only(
          bottom: _form.accounts.isEmpty ? 0 : AppSpacing.md,
        ),
        child: AccountTags(
          accounts: _form.accounts,
          onRemove: (String account) {
            _removed = true;
            _form.removeAccount(account);
          },
          field: _focus[Field.accountId]!,
        ),
      ),
    ];
  }

  /// A named group of check boxes, with the total of the combinations.
  List<Widget> _regions(AppLocalizations l10n, Control control) {
    final String? error = _error(l10n, Field.region);
    final bool compact = windowSizeOf(context) == WindowSize.compact;
    final int accounts = _form.countedAccounts.length;
    final int regions = _form.regions.length;
    final int total = accounts * regions;
    final bool over = _form.tooManyCombinations;
    final String calculation = l10n.combinationTotal(
      accounts,
      regions,
      total,
      maxCombinations,
    );
    return <Widget>[
      Semantics(
        container: true,
        explicitChildNodes: true,
        label: l10n.regions,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            ExcludeSemantics(
              child: Text(
                l10n.regions,
                style: Theme.of(context).textTheme.labelLarge,
              ),
            ),
            Wrap(
              spacing: AppSpacing.md,
              children: <Widget>[
                for (final (int i, String region) in control.regions.indexed)
                  SizedBox(
                    width: compact ? double.infinity : _regionWidth,
                    child: CheckboxListTile(
                      focusNode: i == 0 ? _focus[Field.region] : null,
                      contentPadding: EdgeInsets.zero,
                      controlAffinity: ListTileControlAffinity.leading,
                      title: Text(region),
                      value: _form.regions.contains(region),
                      onChanged: (bool? chosen) =>
                          _form.chooseRegion(region, chosen: chosen ?? false),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
      if (error != null) _ErrorText(error),
      // One account needs no total until it has Regions to multiply.
      if (over ||
          !(accounts == 1 && regions == 0) &&
              (total > 1 || _form.accounts.isNotEmpty || _removed))
        over
            ? _ErrorText(calculation, live: true)
            : Semantics(liveRegion: true, child: Text(calculation)),
      const SizedBox(height: AppSpacing.md),
    ];
  }

  List<Widget> _expiry(AppLocalizations l10n) {
    final RegistrationRules rules = _form.rules!;
    final String date = _form.value(Field.expiresOn);
    final Map<QuickDuration, String> quick = quickDurations(rules);
    return <Widget>[
      SectionTitle(l10n.expiryDate),
      Semantics(
        container: true,
        explicitChildNodes: true,
        label: l10n.expiryDate,
        child: Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: <Widget>[
            for (final QuickDuration duration in quick.keys)
              // Only one can be chosen: announced as a radio button.
              MergeSemantics(
                child: Semantics(
                  inMutuallyExclusiveGroup: true,
                  child: ChoiceChip(
                    label: Text(switch (duration) {
                      QuickDuration.week => l10n.quickWeek,
                      QuickDuration.month => l10n.quickMonth,
                      QuickDuration.threeMonths => l10n.quickThreeMonths,
                      QuickDuration.sixMonths => l10n.quickSixMonths,
                      QuickDuration.year => l10n.quickYear,
                      QuickDuration.maximum => l10n.quickMaximum(rules.maxDays),
                    }),
                    selected: _form.quick == duration,
                    onSelected: (_) => _form.pick(duration),
                  ),
                ),
              ),
          ],
        ),
      ),
      const SizedBox(height: AppSpacing.md),
      _Entry(
        key: const ValueKey<Field>(Field.expiresOn),
        value: date,
        focusNode: _focus[Field.expiresOn]!,
        onChanged: (String text) => _form.set(Field.expiresOn, text),
        onSubmitted: _review,
        keyboardType: TextInputType.datetime,
        decoration: InputDecoration(
          labelText: l10n.expiryDate,
          hintText: l10n.dateFormat,
          floatingLabelBehavior: FloatingLabelBehavior.always,
          helperText: dateProblem(date, rules) == null
              ? l10n.dateCovers(daysCovered(date, rules), longDate(date))
              : null,
          helperMaxLines: 4,
          errorText: _error(l10n, Field.expiresOn),
          errorMaxLines: 4,
          border: const OutlineInputBorder(),
          suffixIcon: IconButton(
            tooltip: l10n.openCalendar,
            icon: const Icon(Icons.calendar_today),
            onPressed: () => _openCalendar(rules),
          ),
        ),
      ),
      const SizedBox(height: AppSpacing.xs),
      Text(l10n.lastDateAllowed(longDate(rules.lastDate), rules.maxDays)),
    ];
  }

  /// Only the dates the server allows, both ends included.
  Future<void> _openCalendar(RegistrationRules rules) async {
    DateTime local(String date) {
      final DateTime day = parseDay(date)!;
      return DateTime(day.year, day.month, day.day);
    }

    final String date = _form.value(Field.expiresOn);
    final DateTime? picked = await showDatePicker(
      context: context,
      firstDate: local(rules.firstDate),
      lastDate: local(rules.lastDate),
      currentDate: local(rules.firstDate),
      initialDate: dateProblem(date, rules) == null ? local(date) : null,
      initialEntryMode: DatePickerEntryMode.calendarOnly,
    );
    if (picked == null || !mounted) return;
    _form.set(
      Field.expiresOn,
      dayText(DateTime.utc(picked.year, picked.month, picked.day)),
    );
  }

  Widget _reason(AppLocalizations l10n) {
    return _Entry(
      key: const ValueKey<Field>(Field.reason),
      value: _form.value(Field.reason),
      focusNode: _focus[Field.reason]!,
      onChanged: (String text) => _form.set(Field.reason, text),
      minLines: 3,
      decoration: InputDecoration(
        labelText: l10n.reason,
        alignLabelWithHint: true,
        helperText: l10n.reasonWarning,
        helperMaxLines: 4,
        errorText: _error(l10n, Field.reason),
        errorMaxLines: 6,
        // In code points, as the server counts.
        counterText: l10n.reasonCount(
          trimmedReason(_form.value(Field.reason)).runes.length,
          maxReason,
        ),
        border: const OutlineInputBorder(),
      ),
    );
  }
}

/// A text field that follows the form. The browser is asked not to suggest,
/// correct, learn or fill in anything.
class _Entry extends StatefulWidget {
  const _Entry({
    super.key,
    required this.value,
    required this.focusNode,
    required this.onChanged,
    required this.decoration,
    this.onSubmitted,
    this.keyboardType,
    this.minLines,
  });

  final String value;
  final FocusNode focusNode;
  final ValueChanged<String> onChanged;
  final InputDecoration decoration;

  /// Enter in a field of one line.
  final VoidCallback? onSubmitted;
  final TextInputType? keyboardType;

  /// Set for a field that grows with its text.
  final int? minLines;

  @override
  State<_Entry> createState() => _EntryState();
}

class _EntryState extends State<_Entry> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.value,
  );

  @override
  void didUpdateWidget(_Entry oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_controller.text != widget.value) _controller.text = widget.value;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bool grows = widget.minLines != null;
    return TextField(
      controller: _controller,
      focusNode: widget.focusNode,
      onChanged: widget.onChanged,
      onSubmitted: grows ? null : (_) => widget.onSubmitted?.call(),
      keyboardType: widget.keyboardType,
      minLines: widget.minLines,
      maxLines: grows ? null : 1,
      decoration: widget.decoration,
      enableSuggestions: false,
      autocorrect: false,
      autofillHints: null,
      spellCheckConfiguration: const SpellCheckConfiguration.disabled(),
    );
  }
}

/// An error that is not tied to one text field, with its icon.
class _ErrorText extends StatelessWidget {
  const _ErrorText(this.text, {this.live = false});

  final String text;

  /// Announced by screen readers when it appears or changes.
  final bool live;

  @override
  Widget build(BuildContext context) {
    final Color color = Theme.of(context).colorScheme.error;
    return Semantics(
      liveRegion: live,
      child: Row(
        children: <Widget>[
          Icon(Icons.error_outline, color: color),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(text, style: TextStyle(color: color)),
          ),
        ],
      ),
    );
  }
}

class _Warning extends StatelessWidget {
  const _Warning(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return WarningLine(
      text,
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
    );
  }
}
