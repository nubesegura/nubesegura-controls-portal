/// How the page reads the answer to a registration.
library;

import 'dart:convert';

import 'registration.dart';

sealed class RegistrationOutcome {
  const RegistrationOutcome();

  /// Only the answers the contract lists say what happened; any other one
  /// leaves it unknown.
  factory RegistrationOutcome.read(
    Map<String, String> request,
    int status,
    List<int> bytes,
  ) {
    Object? json;
    try {
      json = jsonDecode(utf8.decode(bytes));
    } on FormatException {
      json = null;
    }
    final Map<String, Object?> fields = json is Map<String, Object?>
        ? json
        : const <String, Object?>{};
    if (status == 200) return RegistrationAccepted._read(request, fields);
    String? text(String key) => switch (fields[key]) {
      final String value => value,
      _ => null,
    };
    final String? code = text('code');
    final RefusalKind? kind = switch ((status, code)) {
      (400, 'invalid_request') => RefusalKind.invalid,
      (403, 'forbidden') => RefusalKind.forbidden,
      (409, 'duplicate') => RefusalKind.duplicate,
      (503, 'unavailable') => RefusalKind.unavailable,
      (429, _) when fields['message'] is String => RefusalKind.tooManyRequests,
      (413, _) => RefusalKind.tooLarge,
      // The guard at the edge; its body is not part of the contract.
      (404 || 405 || 411, _) => RefusalKind.blocked,
      _ => null,
    };
    if (kind == null) {
      return RegistrationUnconfirmed(reference: text('reference'));
    }
    return RegistrationRefused(
      kind,
      reference: text('reference'),
      // A date the page cannot read is not shown.
      expiresOn: parseDay(text('expires_on') ?? '') == null
          ? null
          : text('expires_on'),
      problems: _problems(fields['errors']),
    );
  }
}

/// The causes of a 400 the page has words for; the others are left out.
List<(Field, Problem)> _problems(Object? errors) => <(Field, Problem)>[
  if (errors is List<Object?>)
    for (final Object? error in errors)
      if (error case {
        'field': final String field,
        'problem': final String problem,
      })
        for (final Field known in Field.values)
          if (known.wire == field)
            for (final Problem cause in Problem.values)
              if (cause.wire == problem) (known, cause),
];

enum RegistrationResult { registered, prepared, simulated }

final class RegistrationAccepted extends RegistrationOutcome {
  const RegistrationAccepted(
    this.result, {
    required this.reference,
    this.entry,
    this.repositoryUrl,
  });

  static RegistrationOutcome _read(
    Map<String, String> request,
    Map<String, Object?> fields,
  ) {
    final RegistrationResult? result = RegistrationResult.values
        .asNameMap()[fields['result']];
    final Object? reference = fields['reference'];
    final Object? entry = fields['entry'];
    final Object? repositoryUrl = fields['repository_url'];
    final bool fitting = switch (result) {
      RegistrationResult.registered => request['engine'] == 'hook',
      RegistrationResult.prepared =>
        request['engine'] == 'checkov' &&
            entry is String &&
            repositoryUrl is String,
      RegistrationResult.simulated => true,
      null => false,
    };
    if (!fitting ||
        reference is! String ||
        fields['engine'] != request['engine'] ||
        fields['control_id'] != request['control_id']) {
      return const RegistrationUnconfirmed();
    }
    final bool prepared = result == RegistrationResult.prepared;
    return RegistrationAccepted(
      result!,
      reference: reference,
      entry: prepared ? entry! as String : null,
      repositoryUrl: prepared ? repositoryUrl! as String : null,
    );
  }

  final RegistrationResult result;
  final String reference;

  /// The Checkov entry to copy and where it goes; only when prepared.
  final String? entry;
  final String? repositoryUrl;
}

enum RefusalKind {
  invalid,
  forbidden,
  duplicate,
  tooLarge,
  tooManyRequests,
  unavailable,
  blocked,
}

/// Nothing was registered or prepared.
final class RegistrationRefused extends RegistrationOutcome {
  const RegistrationRefused(
    this.kind, {
    this.reference,
    this.expiresOn,
    this.problems = const <(Field, Problem)>[],
  });

  final RefusalKind kind;
  final String? reference;

  /// The date of the existing exception, for a duplicate.
  final String? expiresOn;

  /// What the server found wrong, for an invalid request.
  final List<(Field, Problem)> problems;
}

/// What happened is not known.
final class RegistrationUnconfirmed extends RegistrationOutcome {
  const RegistrationUnconfirmed({this.reference});

  final String? reference;
}
