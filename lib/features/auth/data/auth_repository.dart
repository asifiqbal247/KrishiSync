import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../../../core/config/app_secrets.dart';

/// Error codes the UI maps to localized text.
enum AuthErrorCode { invalidPhone, invalidCode, tooManyRequests, network, unknown }

class AuthFailure implements Exception {
  AuthFailure(this.code, [this.detail]);
  final AuthErrorCode code;
  final String? detail;
  @override
  String toString() => 'AuthFailure($code, $detail)';
}

/// Outcome of asking Firebase to send a code.
sealed class CodeSendResult {}

class CodeSent extends CodeSendResult {
  CodeSent(this.verificationId, this.resendToken);
  final String verificationId;
  final int? resendToken;
}

/// Android sometimes verifies automatically (no code typing needed).
class AutoVerified extends CodeSendResult {
  AutoVerified(this.user);
  final User user;
}

abstract interface class AuthRepository {
  Stream<User?> authStateChanges();
  User? get currentUser;

  /// [phoneE164] like +8801712345678.
  Future<CodeSendResult> sendCode(String phoneE164, {int? resendToken});
  Future<User> verifyCode(String verificationId, String smsCode);
  Future<void> signOut();
}

class FirebaseAuthRepository implements AuthRepository {
  FirebaseAuthRepository(this._auth);
  final FirebaseAuth _auth;

  @override
  Stream<User?> authStateChanges() => _auth.authStateChanges();

  @override
  User? get currentUser => _auth.currentUser;

  @override
  Future<CodeSendResult> sendCode(String phoneE164, {int? resendToken}) {
    final c = Completer<CodeSendResult>();
    _auth.verifyPhoneNumber(
      phoneNumber: phoneE164,
      forceResendingToken: resendToken,
      timeout: const Duration(seconds: 60),
      verificationCompleted: (cred) async {
        // Android read the SMS itself. If the OTP screen is already open,
        // sign in anyway: the router then leaves the OTP screen.
        if (c.isCompleted) {
          try {
            if (_auth.currentUser == null) {
              await _auth.signInWithCredential(cred);
            }
          } catch (_) {} // the user can still type the code
          return;
        }
        try {
          final r = await _auth.signInWithCredential(cred);
          if (!c.isCompleted) c.complete(AutoVerified(r.user!));
        } on FirebaseAuthException catch (e) {
          if (!c.isCompleted) c.completeError(_map(e));
        }
      },
      verificationFailed: (e) {
        if (!c.isCompleted) c.completeError(_map(e));
      },
      codeSent: (id, token) {
        if (!c.isCompleted) c.complete(CodeSent(id, token));
      },
      codeAutoRetrievalTimeout: (_) {},
    );
    // Firebase normally answers in seconds (a reCAPTCHA check can take
    // longer); never leave the "send code" button spinning forever.
    return c.future.timeout(
      _sendTimeout,
      onTimeout: () => throw AuthFailure(AuthErrorCode.network, 'send_timeout'),
    );
  }

  static const _sendTimeout = Duration(seconds: 120);

  @override
  Future<User> verifyCode(String verificationId, String smsCode) async {
    try {
      final cred = PhoneAuthProvider.credential(
          verificationId: verificationId, smsCode: smsCode);
      final r = await _auth.signInWithCredential(cred);
      return r.user!;
    } on FirebaseAuthException catch (e) {
      throw _map(e);
    }
  }

  @override
  Future<void> signOut() => _auth.signOut();

  AuthFailure _map(FirebaseAuthException e) => switch (e.code) {
        'invalid-phone-number' => AuthFailure(AuthErrorCode.invalidPhone, e.code),
        'invalid-verification-code' ||
        'invalid-verification-id' ||
        'session-expired' =>
          AuthFailure(AuthErrorCode.invalidCode, e.code),
        'too-many-requests' || 'quota-exceeded' =>
          AuthFailure(AuthErrorCode.tooManyRequests, e.code),
        'network-request-failed' => AuthFailure(AuthErrorCode.network, e.code),
        _ => AuthFailure(AuthErrorCode.unknown, '${e.code}: ${e.message}'),
      };
}

final firebaseAuthProvider = Provider<FirebaseAuth>((_) => FirebaseAuth.instance);

/// Login codes by SMS through the Golaghor OTP server (server/otp-worker):
/// the server sends the code (SMSBangladesh), checks it and returns a
/// Firebase custom token for the user with that phone number. Everything
/// after sign-in (uid, phone number, rules) is the same as with
/// [FirebaseAuthRepository].
class SmsOtpAuthRepository implements AuthRepository {
  SmsOtpAuthRepository(this._auth, this._baseUrl, {http.Client? client})
    : _client = client ?? http.Client();

  final FirebaseAuth _auth;
  final String _baseUrl;
  final http.Client _client;

  static const _timeout = Duration(seconds: 30);

  @override
  Stream<User?> authStateChanges() => _auth.authStateChanges();

  @override
  User? get currentUser => _auth.currentUser;

  Future<Map<String, dynamic>> _post(
    String path,
    Map<String, String> body,
  ) async {
    final http.Response r;
    try {
      r = await _client
          .post(
            Uri.parse('$_baseUrl$path'),
            headers: const {'content-type': 'application/json'},
            body: jsonEncode(body),
          )
          .timeout(_timeout);
    } on SocketException {
      throw AuthFailure(AuthErrorCode.network, 'socket');
    } on http.ClientException {
      throw AuthFailure(AuthErrorCode.network, 'client');
    } on TimeoutException {
      throw AuthFailure(AuthErrorCode.network, 'timeout');
    }
    Map<String, dynamic> data = const {};
    try {
      data = jsonDecode(r.body) as Map<String, dynamic>;
    } catch (_) {}
    if (r.statusCode == 200) return data;
    final error = '${data['error'] ?? r.statusCode}';
    throw AuthFailure(
      switch (error) {
        'invalid_phone' => AuthErrorCode.invalidPhone,
        'invalid_code' => AuthErrorCode.invalidCode,
        'too_many' => AuthErrorCode.tooManyRequests,
        _ => AuthErrorCode.unknown,
      },
      error,
    );
  }

  /// The "verification id" is the phone number: the server keeps the code.
  @override
  Future<CodeSendResult> sendCode(String phoneE164, {int? resendToken}) async {
    await _post('/otp/send', {'phone': phoneE164});
    return CodeSent(phoneE164, null);
  }

  @override
  Future<User> verifyCode(String verificationId, String smsCode) async {
    final data = await _post('/otp/verify', {
      'phone': verificationId,
      'code': smsCode,
    });
    try {
      final r = await _auth.signInWithCustomToken('${data['token']}');
      return r.user!;
    } on FirebaseAuthException catch (e) {
      throw AuthFailure(
        e.code == 'network-request-failed'
            ? AuthErrorCode.network
            : AuthErrorCode.unknown,
        '${e.code}: ${e.message}',
      );
    }
  }

  @override
  Future<void> signOut() => _auth.signOut();
}

/// SMS OTP server when its address is set, else Firebase phone login.
final authRepositoryProvider = Provider<AuthRepository>((ref) {
  final auth = ref.watch(firebaseAuthProvider);
  const server = AppSecrets.otpServerUrl;
  return server.isEmpty
      ? FirebaseAuthRepository(auth)
      : SmsOtpAuthRepository(auth, server);
});

final authStateProvider = StreamProvider<User?>(
    (ref) => ref.watch(authRepositoryProvider).authStateChanges());
