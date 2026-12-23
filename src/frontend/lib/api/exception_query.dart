import 'models.dart';

/// Days until the end of the expiry day, in UTC: 0 on that day, negative once
/// it has passed.
int daysLeft(ExceptionEntry entry, DateTime now) {
  final DateTime day = DateTime.parse(entry.expiresOn);
  final DateTime today = now.toUtc();
  return DateTime.utc(
    day.year,
    day.month,
    day.day,
  ).difference(DateTime.utc(today.year, today.month, today.day)).inDays;
}

bool isExpired(ExceptionEntry entry, DateTime now) => daysLeft(entry, now) < 0;

/// Still active, with 30 days or less.
bool expiresSoon(ExceptionEntry entry, DateTime now) {
  final int days = daysLeft(entry, now);
  return days >= 0 && days <= 30;
}

enum ExceptionState { active, expired }

/// The search and filters of the exceptions. They are confidential, so unlike
/// those of the controls they only live in memory, never in the address.
class ExceptionQuery {
  const ExceptionQuery({
    this.text = '',
    this.source,
    this.control,
    this.account,
    this.repository,
    this.state = ExceptionState.active,
  });

  final String text;
  final String? source;
  final String? control;
  final String? account;
  final String? repository;
  final ExceptionState state;

  int get filterCount =>
      <String?>[source, control, account, repository].nonNulls.length +
      (state == ExceptionState.active ? 0 : 1);

  bool get isEmpty => text.isEmpty && filterCount == 0;

  ExceptionQuery withText(String value) => _copy(text: value);

  ExceptionQuery withSource(String? value) => _copy(source: () => value);

  ExceptionQuery withControl(String? value) => _copy(control: () => value);

  ExceptionQuery withAccount(String? value) => _copy(account: () => value);

  ExceptionQuery withRepository(String? value) =>
      _copy(repository: () => value);

  ExceptionQuery withState(ExceptionState value) => _copy(state: value);

  ExceptionQuery _copy({
    String? text,
    String? Function()? source,
    String? Function()? control,
    String? Function()? account,
    String? Function()? repository,
    ExceptionState? state,
  }) => ExceptionQuery(
    text: text ?? this.text,
    source: source == null ? this.source : source(),
    control: control == null ? this.control : control(),
    account: account == null ? this.account : account(),
    repository: repository == null ? this.repository : repository(),
    state: state ?? this.state,
  );

  /// The exceptions in the wanted state that meet the text and every filter,
  /// in the given order.
  List<ExceptionEntry> apply(List<ExceptionEntry> entries, DateTime now) {
    final String needle = text.trim().toLowerCase();
    return entries.where((ExceptionEntry entry) {
      return isExpired(entry, now) == (state == ExceptionState.expired) &&
          (source == null || entry.source == source) &&
          (control == null || entry.controlId == control) &&
          (account == null || entry.accountId == account) &&
          (repository == null || entry.repository == repository) &&
          (needle.isEmpty ||
              <String?>[
                entry.controlId,
                entry.reason,
                entry.accountId,
                entry.region,
                entry.stackName,
                entry.logicalId,
                entry.createdBy,
                entry.repository,
                entry.branch,
                entry.resource,
              ].nonNulls.any(
                (String field) => field.toLowerCase().contains(needle),
              ));
    }).toList();
  }
}
