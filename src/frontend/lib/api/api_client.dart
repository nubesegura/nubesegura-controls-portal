import 'dart:convert';

import 'package:http/http.dart' as http;

import '../session/session.dart';
import 'models.dart';
import 'registration_outcome.dart';

enum ApiFailureKind { forbidden, tooManyRequests, unexpected }

class ApiFailure implements Exception {
  const ApiFailure(this.kind, {this.reference});

  final ApiFailureKind kind;
  final String? reference;
}

/// Calls to the API of the same origin, with the ID token as bearer.
class ApiClient {
  ApiClient({required this.session, required this.client});

  static const Duration _timeout = Duration(seconds: 15);

  /// Longer than the 15 seconds the registration function has to answer.
  static const Duration registrationTimeout = Duration(seconds: 20);

  final Session session;
  final http.Client client;

  Future<Catalog> catalog() => _get('/api/catalog', Catalog.fromJson);

  /// [unattended] is a check nobody asked for, see [Session.idToken].
  Future<ExceptionList> exceptions({bool unattended = false}) =>
      _get('/api/exceptions', ExceptionList.fromJson, unattended: unattended);

  /// Sends one registration, of one engine. Whatever goes wrong is an outcome:
  /// only the end of the session is thrown.
  Future<RegistrationOutcome> register(Map<String, String> body) async {
    final Uri url = Uri.parse(
      '${session.browser.location.origin}/api/exception-registrations',
    );
    Future<http.Response> post(String token) => client
        .post(
          url,
          headers: <String, String>{
            'Authorization': 'Bearer $token',
            'Content-Type': 'application/json',
          },
          body: jsonEncode(body),
        )
        .timeout(registrationTimeout);
    try {
      http.Response response = await post(await session.idToken());
      if (response.statusCode == 401 && !session.justSignedIn) {
        response = await post(await session.renew());
      }
      if (session.phase != SessionPhase.signedIn) throw const SessionEnded();
      if (response.statusCode == 401) _rejected();
      return RegistrationOutcome.read(
        body,
        response.statusCode,
        response.bodyBytes,
      );
    } on SessionEnded {
      rethrow;
    } on Exception {
      return const RegistrationUnconfirmed();
    }
  }

  Future<T> _get<T>(
    String path,
    T Function(Object?) parse, {
    bool unattended = false,
  }) async {
    final Uri url = Uri.parse('${session.browser.location.origin}$path');
    try {
      http.Response response = await _send(
        url,
        await session.idToken(unattended: unattended),
      );
      if (response.statusCode == 401 && !session.justSignedIn) {
        response = await _send(
          url,
          await session.renew(unattended: unattended),
        );
      }
      // An answer that arrives after the session ended is not shown.
      if (session.phase != SessionPhase.signedIn) throw const SessionEnded();
      return switch (response.statusCode) {
        200 => parse(jsonDecode(utf8.decode(response.bodyBytes))),
        401 => _rejected(),
        403 => throw const ApiFailure(ApiFailureKind.forbidden),
        429 => throw const ApiFailure(ApiFailureKind.tooManyRequests),
        _ => throw ApiFailure(
          ApiFailureKind.unexpected,
          reference: _reference(response),
        ),
      };
    } on ApiFailure {
      rethrow;
    } on SessionEnded {
      rethrow;
    } on Exception {
      throw const ApiFailure(ApiFailureKind.unexpected);
    }
  }

  Future<http.Response> _send(Uri url, String token) {
    return client
        .get(url, headers: <String, String>{'Authorization': 'Bearer $token'})
        .timeout(_timeout);
  }

  Never _rejected() {
    session.reject();
    throw const SessionEnded();
  }

  String? _reference(http.Response response) {
    try {
      return switch (jsonDecode(response.body)) {
        {'reference': final String reference} => reference,
        _ => null,
      };
    } on FormatException {
      return null;
    }
  }
}
