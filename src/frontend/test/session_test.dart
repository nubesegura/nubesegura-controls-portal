import 'dart:async';
import 'dart:convert';

import 'package:controls_portal/api/api_client.dart';
import 'package:controls_portal/session/pkce.dart';
import 'package:controls_portal/session/session.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import 'support/fakes.dart';

void main() {
  test('the code challenge follows the example of RFC 7636', () {
    expect(
      codeChallenge('dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk'),
      'E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM',
    );
  });

  test('login asks for a code with PKCE and returns to the address', () async {
    final Harness h = Harness(address: '$site/#/controls/SC-AWS-S3-001');
    await h.session.start();

    final Uri authorize = h.browser.left!;
    expect(authorize.host, 'login.example.com');
    expect(authorize.path, '/oauth2/authorize');
    expect(authorize.queryParameters, containsPair('response_type', 'code'));
    expect(authorize.queryParameters, containsPair('scope', 'openid'));
    expect(authorize.queryParameters['identity_provider'], 'IdentityCenter');
    expect(authorize.queryParameters['code_challenge_method'], 'S256');
    expect(authorize.queryParameters['redirect_uri'], '$site/');

    await h.completeLogin();

    final Map<String, String> form = h.backend
        .to('/oauth2/token')
        .single
        .bodyFields;
    expect(
      codeChallenge(form['code_verifier']!),
      authorize.queryParameters['code_challenge'],
    );
    expect(h.session.phase, SessionPhase.signedIn);
    expect(h.session.userName, 'sample.user');
    expect('${h.browser.location}', '$site/#/controls/SC-AWS-S3-001');
    expect(h.browser.pending, isNull);
  });

  test('a wrong state fails the login without asking for tokens', () async {
    final Harness h = Harness();
    await h.session.start();
    h.browser.location = Uri.parse('$site/?code=abc&state=other');
    await h.session.start();

    expect(h.session.phase, SessionPhase.loginFailed);
    expect(h.backend.requests, isEmpty);
    expect('${h.browser.location}', '$site/#/login-failed');
    expect(h.browser.pending, isNull);
  });

  test('a cancelled login keeps the address for the retry', () async {
    final Harness h = Harness(address: '$site/#/controls?q=tag');
    await h.session.start();
    final String state = h.browser.left!.queryParameters['state']!;
    h.browser.location = Uri.parse('$site/?error=access_denied&state=$state');
    await h.session.start();

    expect(h.session.phase, SessionPhase.loginFailed);
    h.session.signIn();
    expect(h.browser.pending, contains('/controls?q=tag'));
  });

  test('a reload of the failed login does not start another one', () async {
    final Harness h = Harness(address: '$site/#/login-failed');
    await h.session.start();

    expect(h.session.phase, SessionPhase.loginFailed);
    expect(h.browser.left, isNull);
  });

  test('a token with another nonce is refused', () async {
    final Harness h = Harness();
    await h.session.start();
    final String state = h.browser.left!.queryParameters['state']!;
    h.backend.nonce = 'another';
    h.browser.location = Uri.parse('$site/?code=abc&state=$state');
    await h.session.start();

    expect(h.session.phase, SessionPhase.loginFailed);
    expect(h.session.holdsTokens, isFalse);
    expect(h.backend.to('/oauth2/revoke'), hasLength(1));
  });

  test('filters of exceptions are never kept', () async {
    final Harness h = Harness(address: '$site/#/exceptions?account=1111');
    await h.session.start();

    expect(h.browser.pending, isNot(contains('1111')));
    await h.completeLogin();
    expect(h.browser.location.fragment, '/exceptions');
  });

  test('an expired token is renewed once for concurrent requests', () async {
    final Harness h = Harness();
    await h.signedIn();
    final String first = await h.session.idToken();
    h.now = h.now.add(const Duration(minutes: 5));

    final List<String> tokens = await Future.wait(<Future<String>>[
      h.session.idToken(),
      h.session.idToken(),
    ]);

    expect(tokens.toSet(), hasLength(1));
    expect(tokens.first, isNot(first));
    expect(h.backend.to('/oauth2/token'), hasLength(2));
  });

  test('an expired session logs in again and returns to the address', () async {
    final Harness h = Harness();
    await h.signedIn('/exceptions');
    h.now = h.now.add(const Duration(minutes: 5));
    h.backend.refreshStatus = 400;

    await expectLater(h.api.exceptions(), throwsA(isA<SessionEnded>()));

    expect(h.session.phase, SessionPhase.redirecting);
    expect(h.browser.left!.path, '/oauth2/authorize');
    expect(h.browser.pending, contains('"return":"/exceptions"'));
  });

  test('a login service that fails does not start a new login', () async {
    final Harness h = Harness();
    await h.signedIn();
    h.now = h.now.add(const Duration(minutes: 5));
    h.backend.refreshStatus = 503;

    await expectLater(h.api.catalog(), throwsA(isA<ApiFailure>()));

    expect(h.session.phase, SessionPhase.signedIn);
  });

  test('a new token that the API rejects ends without a loop', () async {
    final Harness h = Harness();
    await h.signedIn();
    h.backend.catalogStatus = 401;

    await expectLater(h.api.catalog(), throwsA(isA<SessionEnded>()));

    expect(h.session.phase, SessionPhase.loginFailed);
    expect(h.backend.to('/api/catalog'), hasLength(1));
  });

  test('a rejected token is renewed before giving up', () async {
    final Harness h = Harness();
    await h.signedIn();
    h.now = h.now.add(const Duration(minutes: 2));
    h.backend.catalogStatus = 401;

    await expectLater(h.api.catalog(), throwsA(isA<SessionEnded>()));

    expect(h.backend.to('/api/catalog'), hasLength(2));
    expect(h.session.phase, SessionPhase.loginFailed);
  });

  test('sign out revokes, forgets and shows the signed out screen', () async {
    final Harness h = Harness();
    await h.signedIn();

    await h.session.signOut();

    final http.Request revoke = h.backend.to('/oauth2/revoke').single;
    expect(revoke.bodyFields['token'], 'refresh-1');
    expect(h.browser.left!.path, '/logout');
    expect(h.browser.left!.queryParameters['logout_uri'], '$site/?signed-out');
    expect(h.session.userName, isEmpty);

    expect(h.session.holdsTokens, isFalse);
    await expectLater(h.session.idToken(), throwsA(isA<SessionEnded>()));
    await expectLater(h.api.catalog(), throwsA(isA<SessionEnded>()));
    expect(h.backend.to('/api/catalog'), isEmpty);
    expect(h.browser.announced, 1);

    h.browser
      ..left = null
      ..location = Uri.parse('$site/?signed-out');
    await h.session.start();
    expect(h.session.phase, SessionPhase.signedOut);
    expect(h.browser.left, isNull);
    expect(h.browser.pending, isNull);
    expect(h.browser.location.fragment, '/signed-out');
  });

  for (final int status in <int>[200, 400]) {
    test(
      'a renewal answering $status after sign out changes nothing',
      () async {
        final Harness h = Harness();
        await h.signedIn();
        h.now = h.now.add(const Duration(minutes: 5));
        h.backend
          ..refreshStatus = status
          ..tokenGate = Completer<void>();
        final Future<void> renewal = expectLater(
          h.session.idToken(),
          throwsA(isA<SessionEnded>()),
        );
        await h.session.signOut();
        final Uri logout = h.browser.left!;

        h.backend.tokenGate!.complete();
        await renewal;
        h.session.reject();

        expect(h.session.holdsTokens, isFalse);
        expect(h.session.userName, isEmpty);
        expect(h.session.phase, SessionPhase.redirecting);
        expect(h.browser.left, logout);
        expect(h.browser.pending, '{"return":"/signed-out"}');
      },
    );
  }

  test('two rejected requests after a login stay as a failed login', () async {
    final Harness h = Harness();
    await h.signedIn('/exceptions');
    h.backend
      ..catalogStatus = 401
      ..exceptionsStatus = 401;
    final Uri left = h.browser.left!;

    await Future.wait(<Future<void>>[
      expectLater(h.api.catalog(), throwsA(isA<SessionEnded>())),
      expectLater(h.api.exceptions(), throwsA(isA<SessionEnded>())),
    ]);

    await pumpEventQueue();

    expect(h.session.phase, SessionPhase.loginFailed);
    expect(h.session.holdsTokens, isFalse);
    expect(h.browser.left, left);
    expect(h.backend.to('/oauth2/token'), hasLength(1));
    expect(h.backend.to('/oauth2/revoke'), hasLength(1));
  });

  test('every login has its own state, nonce and verifier', () async {
    final Harness h = Harness();
    final List<String> values = <String>[];
    for (int login = 0; login < 2; login++) {
      h.session.signIn();
      final Map<String, Object?> pending =
          jsonDecode(h.browser.pending!) as Map<String, Object?>;
      values.addAll(<String>[
        for (final String key in <String>['state', 'nonce', 'verifier'])
          pending[key]! as String,
      ]);
    }

    expect(values.toSet(), hasLength(6));
  });

  test('the code leaves the address before the token answers', () async {
    final Harness h = Harness();
    await h.session.start();
    h.backend.tokenGate = Completer<void>();
    final Future<void> login = h.completeLogin();

    expect('${h.browser.location}', '$site/#/controls');
    h.backend.tokenGate!.complete();
    await login;
  });

  test('a callback without a login in this tab asks for no token', () async {
    final Harness h = Harness(address: '$site/?code=abc&state=xyz');
    await h.session.start();

    expect(h.session.phase, SessionPhase.loginFailed);
    expect(h.backend.requests, isEmpty);
  });

  test('sign out reaches the logout when the revoke fails', () async {
    final Harness h = Harness();
    await h.signedIn();
    h.backend.revokeFails = true;

    await h.session.signOut();

    expect(h.browser.left!.path, '/logout');
  });

  test('signed out is only said when the logout came back', () async {
    for (final (String address, String? pending) in <(String, String?)>[
      ('$site/', '{"return":"/signed-out"}'),
      ('$site/?signed-out', null),
      ('$site/#/signed-out', null),
    ]) {
      final Harness h = Harness(address: address);
      h.browser.pending = pending;
      await h.session.start();

      expect(h.session.phase, SessionPhase.redirecting, reason: address);
    }
  });

  test('a sign out in another tab ends this session', () async {
    final Harness h = Harness();
    await h.signedIn('/exceptions');
    final Uri left = h.browser.left!;

    h.browser.elsewhere!();

    await pumpEventQueue();

    expect(h.session.phase, SessionPhase.ended);
    expect(h.session.holdsTokens, isFalse);
    expect(h.browser.left, left);
    expect(h.browser.announced, 0);
    expect(h.backend.to('/oauth2/revoke'), hasLength(1));
  });

  test('a renewal answer that is not tokens is a failed service', () async {
    final Harness h = Harness();
    await h.signedIn();
    h.now = h.now.add(const Duration(minutes: 5));
    h.backend.tokenBody = '{"unexpected":true}';

    await expectLater(h.session.idToken(), throwsA(isA<SessionUnavailable>()));
  });

  test('an address that is not text does not stop the page', () async {
    final Harness h = Harness(address: '$site/?x=%FF');
    await h.session.start();

    expect(h.session.phase, SessionPhase.loginFailed);
  });

  test('a refresh token that arrives after the end is revoked', () async {
    // A new page on the way back from the login.
    final Harness h = Harness(address: '$site/?code=abc&state=s');
    h.browser.pending = '{"state":"s","nonce":"n","verifier":"v"}';
    h.backend.tokenGate = Completer<void>();
    final Future<void> login = h.session.start();

    h.browser.elsewhere!();
    h.backend.tokenGate!.complete();
    await login;

    expect(h.session.phase, SessionPhase.ended);
    expect(h.session.holdsTokens, isFalse);
    expect(
      h.backend.to('/oauth2/revoke').single.bodyFields['token'],
      'refresh-1',
    );
  });
}
