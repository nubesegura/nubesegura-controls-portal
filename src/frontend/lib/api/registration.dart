/// The rules of an exception registration, the same ones the server applies.
/// The shared cases of the repository fix every one of them.
library;

import 'models.dart';

enum Engine {
  hook,
  checkov;

  static Engine? named(String name) => values.asNameMap()[name];
}

/// The values of a request, named as the contract names them.
enum Field {
  controlId('control_id'),
  engine('engine'),
  accountId('account_id'),
  region('region'),
  stackName('stack_name'),
  logicalId('logical_id'),
  repo('repo'),
  branch('branch'),
  resource('resource'),
  expiresOn('expires_on'),
  reason('reason');

  const Field(this.wire);

  final String wire;

  /// The scope of one engine; the other fields belong to both.
  static const Map<Engine, List<Field>> scope = <Engine, List<Field>>{
    Engine.hook: <Field>[accountId, region, stackName, logicalId],
    Engine.checkov: <Field>[repo, branch, resource],
  };
}

enum Problem {
  required('required'),
  format('format'),
  wildcard('wildcard'),
  notAllowed('not_allowed'),
  notInControl('not_in_control'),
  notInCatalog('not_in_catalog'),
  notADate('not_a_date'),
  beforeFirstDate('before_first_date'),
  afterLastDate('after_last_date'),
  multiline('multiline'),
  combinedEmoji('combined_emoji'),
  hiddenCharacter('hidden_character'),
  tooShort('too_short'),
  tooLong('too_long');

  const Problem(this.wire);

  final String wire;
}

final RegExp _account = RegExp(r'^[0-9]{12}$');
final RegExp _stackSet = RegExp(
  r'^(StackSet-.+)-[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}'
  r'-[0-9a-f]{12}$',
);
final RegExp _stackName = RegExp(r'^[A-Za-z][A-Za-z0-9-]{0,127}$');
final RegExp _logicalId = RegExp(r'^[A-Za-z0-9]{1,255}$');

/// Owner and name, neither of them `.` or `..`.
final RegExp _repository = RegExp(
  r'^(?!\.\.?/)[A-Za-z0-9_.-]{1,100}/(?!\.\.?$)[A-Za-z0-9_.-]{1,100}$',
);
final RegExp _branch = RegExp(r'^(\*|[A-Za-z0-9._/@+#-]{1,255})$');
final RegExp _resource = RegExp(
  r'^(?! *$)[\x20-\x29\x2B-\x3E\x40-\x7E]{1,512}$',
);
final RegExp _wildcard = RegExp(r'[*?]');
final RegExp _outerSpace = RegExp(
  r'^[\t\n\r\p{Zs}]+|[\t\n\r\p{Zs}]+$',
  unicode: true,
);
final RegExp _lineBreak = RegExp(r'[\n\v\f\r\u0085\u2028\u2029]');
final RegExp _controlOrFormat = RegExp(r'[\p{Cc}\p{Cf}]', unicode: true);
final RegExp _visible = RegExp(r'[\p{L}\p{N}\p{P}\p{S}]', unicode: true);

/// Code points of those categories that show nothing.
const Set<int> _blank = <int>{0x115F, 0x1160, 0x2800, 0x3164, 0xFFA0};
final RegExp _date = RegExp(r'^[0-9]{4}-[0-9]{2}-[0-9]{2}$');

/// The most accounts x Regions of one submission.
const int maxCombinations = 10;

/// One request of a submission: the Checkov entry, with no account nor Region,
/// or one account and Region of a hook.
typedef Part = ({Engine engine, String account, String region});

const int minReason = 10;
const int maxReason = 500;

/// The stack name as it is stored: without the random part of a StackSet.
String storedStackName(String name) =>
    _stackSet.firstMatch(name)?.group(1) ?? name;

/// The reason as it is sent. Not the default trim of the language.
String trimmedReason(String reason) => reason.replaceAll(_outerSpace, '');

Problem? reasonProblem(String reason) {
  final String text = trimmedReason(reason);
  if (text.isEmpty) return Problem.required;
  if (_lineBreak.hasMatch(text)) return Problem.multiline;
  if (text.contains('\u200D')) return Problem.combinedEmoji;
  if (text.runes.any(_hidden) || !text.runes.any(_shows)) {
    return Problem.hiddenCharacter;
  }
  final int length = text.runes.length;
  if (length < minReason) return Problem.tooShort;
  return length > maxReason ? Problem.tooLong : null;
}

/// Control, format, surrogate and noncharacter code points.
bool _hidden(int rune) =>
    (rune >= 0xD800 && rune <= 0xDFFF) ||
    (rune >= 0xFDD0 && rune <= 0xFDEF) ||
    rune & 0xFFFE == 0xFFFE ||
    _controlOrFormat.hasMatch(String.fromCharCode(rune));

bool _shows(int rune) =>
    !_blank.contains(rune) && _visible.hasMatch(String.fromCharCode(rune));

/// The day of `yyyy-mm-dd`, in UTC; null when it is not a real date.
DateTime? parseDay(String text) {
  if (!_date.hasMatch(text)) return null;
  final DateTime? day = DateTime.tryParse('${text}T00:00:00Z');
  return day != null && dayText(day) == text ? day : null;
}

String dayText(DateTime day) => day.toIso8601String().substring(0, 10);

/// The days an exception until [date] covers, counted from the first date of
/// the server.
int daysCovered(String date, RegistrationRules rules) =>
    parseDay(date)!.difference(parseDay(rules.firstDate)!).inDays;

Problem? dateProblem(String date, RegistrationRules rules) {
  if (date.isEmpty) return Problem.required;
  if (parseDay(date) == null) return Problem.notADate;
  if (date.compareTo(rules.firstDate) < 0) return Problem.beforeFirstDate;
  return date.compareTo(rules.lastDate) > 0 ? Problem.afterLastDate : null;
}

enum QuickDuration { week, month, threeMonths, sixMonths, year, maximum }

/// The quick durations to offer, with the date each one fills in. One that
/// ends after the last date is left out, never shortened; the maximum takes
/// the place of six months.
Map<QuickDuration, String> quickDurations(RegistrationRules rules) {
  final DateTime first = parseDay(rules.firstDate)!;
  String months(int count) {
    final int lastDay = DateTime.utc(
      first.year,
      first.month + count + 1,
      0,
    ).day;
    return dayText(
      DateTime.utc(
        first.year,
        first.month + count,
        first.day < lastDay ? first.day : lastDay,
      ),
    );
  }

  final String sixMonths = months(6);
  final bool sixFit = sixMonths.compareTo(rules.lastDate) <= 0;
  return <QuickDuration, String>{
    QuickDuration.week: dayText(first.add(const Duration(days: 7))),
    QuickDuration.month: months(1),
    QuickDuration.threeMonths: months(3),
    QuickDuration.sixMonths: sixMonths,
    QuickDuration.year: months(12),
    if (!sixFit) QuickDuration.maximum: rules.lastDate,
  }..removeWhere((_, String date) => date.compareTo(rules.lastDate) > 0);
}

/// What is wrong with the scope of [engine]. Values that are absent are empty.
Map<Field, Problem> scopeProblems(
  Engine engine,
  Map<Field, String> values, {
  required List<String> regions,
  required bool wholeStack,
}) {
  final Map<Field, Problem> problems = <Field, Problem>{};
  for (final Field field in Field.scope[engine]!) {
    final String value = values[field] ?? '';
    final Problem? problem = switch (field) {
      Field.logicalId when wholeStack =>
        value.isEmpty ? null : Problem.notAllowed,
      Field.resource when value.isEmpty => null,
      _ when value.isEmpty => Problem.required,
      Field.accountId ||
      Field.region ||
      Field.stackName ||
      Field.logicalId ||
      Field.resource when _wildcard.hasMatch(value) => Problem.wildcard,
      Field.accountId => _matches(_account, value),
      Field.region => regions.contains(value) ? null : Problem.notInControl,
      Field.stackName => _matches(_stackName, storedStackName(value)),
      Field.logicalId => _matches(_logicalId, value),
      Field.repo => _matches(_repository, value),
      Field.branch => _matches(_branch, value),
      Field.resource => _matches(_resource, value),
      _ => null,
    };
    if (problem != null) problems[field] = problem;
  }
  return problems;
}

Problem? _matches(RegExp pattern, String value) =>
    pattern.hasMatch(value) ? null : Problem.format;

/// The body of the request of one engine. Values go as typed, as the server
/// checks them; only the reason is trimmed.
Map<String, String> requestBody(
  Engine engine,
  String controlId,
  Map<Field, String> values,
) => <String, String>{
  'engine': engine.name,
  'control_id': controlId,
  'expires_on': values[Field.expiresOn] ?? '',
  'reason': trimmedReason(values[Field.reason] ?? ''),
  for (final Field field in Field.scope[engine]!)
    if (values[field] case final String value when value.isNotEmpty)
      field.wire: value,
};

enum ScopeWarning { everyBranch, everyResource }

Set<ScopeWarning> scopeWarnings(Map<Field, String> values) => <ScopeWarning>{
  if (values[Field.branch] == '*') ScopeWarning.everyBranch,
  if ((values[Field.resource] ?? '').isEmpty) ScopeWarning.everyResource,
};

enum Match { fresh, duplicate, replacesExpired }

/// Whether [entry] has the key of the valid request [body].
bool sameKey(Map<String, String> body, ExceptionEntry entry) {
  if (entry.source != body['engine'] || entry.controlId != body['control_id']) {
    return false;
  }
  if (entry.source == Engine.checkov.name) {
    return entry.repository?.toLowerCase() == body['repo']!.toLowerCase() &&
        entry.branch == body['branch'] &&
        entry.resource == body['resource'];
  }
  return entry.accountId == body['account_id'] &&
      entry.region == body['region'] &&
      entry.stackName == storedStackName(body['stack_name']!) &&
      (entry.wholeStack ? null : entry.logicalId) == body['logical_id'];
}

/// The request against the records of the list: the date of an exception that
/// is still active with the same key, and what a new one would be.
(Match, String?) matchExceptions(
  Map<String, String> body,
  Iterable<ExceptionEntry> entries,
  String today,
) {
  Match match = Match.fresh;
  for (final ExceptionEntry entry in entries) {
    if (!sameKey(body, entry)) continue;
    if (entry.expiresOn.compareTo(today) >= 0) {
      return (Match.duplicate, entry.expiresOn);
    }
    match = Match.replacesExpired;
  }
  return (match, null);
}
