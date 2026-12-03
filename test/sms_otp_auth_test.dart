import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:krishisync/features/auth/data/auth_repository.dart';

/// Login codes through the Golaghor OTP server (server/otp-worker).

class _FakeUser implements User {
  @override
  String get uid => 'uid-1';
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _FakeCredential implements UserCredential {
  @override
  User? get user => _FakeUser();
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _FakeAuth implements FirebaseAuth {
  String? token;
  @override
  Future<UserCredential> signInWithCustomToken(String t) async {
    token = t;
    return _FakeCredential();
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

void main() {
  const base = 'https://otp.example';

  test('send then verify signs in with the server token', () async {
    final seen = <(String, Map<String, dynamic>)>[];
    final auth = _FakeAuth();
    final repo = SmsOtpAuthRepository(
      auth,
      base,
      client: MockClient((r) async {
        seen.add((r.url.toString(), jsonDecode(r.body) as Map<String, dynamic>));
        return r.url.path == '/otp/send'
            ? http.Response('{"ok":true}', 200)
            : http.Response('{"token":"tok-123"}', 200);
      }),
    );

    final sent = await repo.sendCode('+8801712345678') as CodeSent;
    final user = await repo.verifyCode(sent.verificationId, '123456');

    expect(seen.map((s) => s.$1), ['$base/otp/send', '$base/otp/verify']);
    expect(seen[0].$2, {'phone': '+8801712345678'});
    expect(seen[1].$2, {'phone': '+8801712345678', 'code': '123456'});
    expect(auth.token, 'tok-123');
    expect(user.uid, 'uid-1');
  });

  test('server errors become the app\'s error codes', () async {
    Future<AuthErrorCode> codeFor(String body, int status) async {
      final repo = SmsOtpAuthRepository(
        _FakeAuth(),
        base,
        client: MockClient((_) async => http.Response(body, status)),
      );
      try {
        await repo.sendCode('+8801712345678');
      } on AuthFailure catch (e) {
        return e.code;
      }
      fail('no error');
    }

    expect(await codeFor('{"error":"invalid_phone"}', 400),
        AuthErrorCode.invalidPhone);
    expect(await codeFor('{"error":"invalid_code"}', 400),
        AuthErrorCode.invalidCode);
    expect(await codeFor('{"error":"too_many"}', 429),
        AuthErrorCode.tooManyRequests);
    expect(await codeFor('{"error":"sms_failed"}', 502), AuthErrorCode.unknown);
    expect(await codeFor('<html>bad gateway</html>', 502),
        AuthErrorCode.unknown);
  });

  test('no internet is a network error', () async {
    final repo = SmsOtpAuthRepository(
      _FakeAuth(),
      base,
      client: MockClient((_) async => throw http.ClientException('down')),
    );
    await expectLater(
      repo.sendCode('+8801712345678'),
      throwsA(isA<AuthFailure>()
          .having((e) => e.code, 'code', AuthErrorCode.network)),
    );
  });
}
