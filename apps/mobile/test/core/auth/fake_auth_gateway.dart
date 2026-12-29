import 'dart:async';

import 'package:envoy/core/auth/auth.dart';

/// Deterministic Authentication Service fake with no provider calls.
class FakeAuthGateway implements AuthGateway {
  FakeAuthGateway({
    AuthIdentity? identity,
    this.assertionPrefix = 'assertion',
  }) {
    _identity = identity;
  }

  AuthIdentity? _identity;
  String? _password;
  final StreamController<AuthIdentity?> _identityChanges =
      StreamController<AuthIdentity?>.broadcast(sync: true);

  String assertionPrefix;
  int signUpCount = 0;
  int signInCount = 0;
  int sendVerificationCount = 0;
  int resendVerificationCount = 0;
  int signOutCount = 0;
  final List<String> passwordResetEmails = <String>[];
  final List<AuthContinuationStage> assertionStages = <AuthContinuationStage>[];
  final List<bool> assertionForceRefresh = <bool>[];

  AuthGatewayException? passwordResetError;
  AuthGatewayException? signUpError;
  AuthGatewayException? signInError;
  AuthGatewayException? assertionError;

  @override
  Future<AuthIdentity?> currentIdentity({bool refresh = false}) async =>
      _identity;

  @override
  Stream<AuthIdentity?> get identityChanges => _identityChanges.stream;

  /// Test control: marks the pending email verified.
  void markEmailVerified() {
    final AuthIdentity? current = _identity;
    if (current == null) {
      return;
    }
    _identity = AuthIdentity(
      email: current.email,
      emailVerified: true,
      displayName: current.displayName,
    );
    _identityChanges.add(_identity);
  }

  /// Test control: replaces the current provider identity.
  void setIdentity(AuthIdentity? identity) {
    _identity = identity;
    _identityChanges.add(identity);
  }

  @override
  Future<AuthIdentity> signUpWithCredential({
    required String email,
    required String password,
  }) async {
    signUpCount++;
    final AuthGatewayException? error = signUpError;
    if (error != null) {
      throw error;
    }
    _password = password;
    _identity = AuthIdentity(email: email, emailVerified: false);
    _identityChanges.add(_identity);
    return _identity!;
  }

  @override
  Future<AuthIdentity> signInWithCredential({
    required String email,
    required String password,
  }) async {
    signInCount++;
    final AuthGatewayException? error = signInError;
    if (error != null) {
      throw error;
    }
    if (_password != null && _password != password) {
      throw AuthGatewayException(AuthGatewayErrorCode.invalidCredentials);
    }
    _identity ??= AuthIdentity(email: email, emailVerified: true);
    _identityChanges.add(_identity);
    return _identity!;
  }

  @override
  Future<void> sendEmailVerificationMessage() async {
    if (_identity == null) {
      throw AuthGatewayException(AuthGatewayErrorCode.noCurrentIdentity);
    }
    sendVerificationCount++;
  }

  @override
  Future<void> resendEmailVerificationMessage() async {
    if (_identity == null) {
      throw AuthGatewayException(AuthGatewayErrorCode.noCurrentIdentity);
    }
    resendVerificationCount++;
  }

  @override
  Future<void> sendPasswordResetMessage(String email) async {
    passwordResetEmails.add(email);
    final AuthGatewayException? error = passwordResetError;
    if (error != null) {
      throw error;
    }
  }

  @override
  Future<String> retrieveIdentityAssertion({
    bool forceRefresh = true,
    AuthContinuationStage stage = AuthContinuationStage.signIn,
  }) async {
    final AuthGatewayException? error = assertionError;
    if (error != null) {
      throw error;
    }
    if (_identity == null) {
      throw AuthGatewayException(AuthGatewayErrorCode.noCurrentIdentity);
    }
    assertionStages.add(stage);
    assertionForceRefresh.add(forceRefresh);
    return '$assertionPrefix:${stage.name}:${assertionStages.length}';
  }

  @override
  Future<void> signOut() async {
    signOutCount++;
    _identity = null;
    _identityChanges.add(null);
  }

  Future<void> dispose() => _identityChanges.close();
}
