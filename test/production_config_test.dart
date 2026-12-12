import 'dart:convert';
import 'package:autoclair_app/core/config/app_env.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  bool config({String url = 'https://prod.example.com',
      String key = 'sb_publishable_test', String env = 'production',
      bool explicit = true, String expected = 'prod.example.com'}) =>
    AppEnv.validateClientConfig(url: url, key: key, environment: env,
      expectedProductionHost: expected, explicitConfig: explicit,
      developmentHost: 'dev.example.com');

  test('production cannot use dev fallback, wrong host, or unknown mode', () {
    expect(config(), isTrue);
    expect(config(explicit: false), isFalse);
    expect(config(url: 'https://dev.example.com', expected: 'dev.example.com'), isFalse);
    expect(config(expected: ''), isFalse);
    expect(config(url: 'https://wrong.example.com'), isFalse);
    expect(config(env: 'prod'), isFalse);
  });
  test('public key only and HTTPS', () {
    expect(config(key: 'sb_secret_unsafe'), isFalse);
    expect(config(key: ''), isFalse);
    expect(config(url: 'http://prod.example.com'), isFalse);
    String jwt(String role) => 'header.${base64Url.encode(utf8.encode(jsonEncode({'role': role})))}.signature';
    expect(config(key: jwt('anon')), isTrue);
    expect(config(key: jwt('service_role')), isFalse);
  });
  test('development can still use embedded public configuration', () {
    expect(config(env: 'development', url: 'https://dev.example.com', explicit: false), isTrue);
  });
}
