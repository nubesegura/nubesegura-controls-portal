import 'package:controls_portal/config/app_config.dart';
import 'package:controls_portal/session/return_address.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test('only screens of this application are returned to', () {
    const Map<String, String> cases = <String, String>{
      '': '/controls',
      'https://evil.example.com/': '/controls',
      '//evil.example.com/controls': '/controls',
      r'/\evil.example.com': '/controls',
      '/signed-out': '/controls',
      '/controls/a/b': '/controls',
      '/controls?service=S3': '/controls?service=S3',
      '/controls/SC-AWS-S3-001': '/controls/SC-AWS-S3-001',
      '/exceptions/1?account=1111': '/exceptions',
      '/controls/../exceptions?account=1111': '/exceptions',
      '/controls/%FF': '/controls',
      '/%C3': '/controls',
      '/controls?q=%FF': '/controls',
    };
    for (final MapEntry<String, String> c in cases.entries) {
      expect(safeReturnPath(c.key), c.value, reason: c.key);
    }
  });

  test('a configuration that the site does not have is an error', () async {
    await expectLater(
      loadConfig(
        MockClient((_) async => http.Response('{}', 404)),
        Uri.parse('https://portal.example.com/config.json'),
      ),
      throwsFormatException,
    );
  });

  test('the configuration is validated and is sample unless real', () {
    final AppConfig config = AppConfig.parse(
      '{"login_domain":"a.example.com","client_id":"x","data_mode":"real"}',
    );
    expect('${config.loginBase}', 'https://a.example.com');
    expect(config.sampleData, isFalse);
    for (final String body in <String>[
      '<html>',
      '{}',
      '{"login_domain":"http://a.example.com","client_id":"x","data_mode":"a"}',
      '{"login_domain":"a.example.com","client_id":"","data_mode":"sample"}',
    ]) {
      expect(() => AppConfig.parse(body), throwsFormatException, reason: body);
    }
  });
}
