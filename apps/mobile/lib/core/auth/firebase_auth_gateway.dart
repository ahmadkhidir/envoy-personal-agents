/// Firebase Authentication adapter isolated behind [AuthGateway]
/// (`ADR-003`). Feature and screen code must never import this file or
/// `package:firebase_auth`.
library;

import 'package:firebase_auth/firebase_auth.dart';

import 'auth_gateway.dart';

class FirebaseAuthGateway implements AuthGateway {
  FirebaseAuthGateway({FirebaseAuth? auth}) : _authInstance = auth;

  FirebaseAuth? _authInstance;

  FirebaseAuth get _auth => _authInstance ??= FirebaseAuth.instance;

  @override
  Future<AuthIdentity?> currentIdentity({bool refresh = false}) async {
    try {
      User? user = _auth.currentUser;
      if (user == null) {
        return null;
      }
      if (refresh) {
        await user.reload();
        user = _auth.currentUser;
        if (user == null) {
          return null;
        }
      }
      return _mapIdentity(user);
    } on FirebaseAuthException catch (error) {
      throw _mapException(error);
    }
  }

  @override
  Stream<AuthIdentity?> get identityChanges {
    try {
      return _auth
          .authStateChanges()
          .map((User? user) => user == null ? null : _mapIdentity(user))
          .handleError((Object _) {});
    } on Object {
      return const Stream<AuthIdentity?>.empty();
    }
  }

  @override
  Future<AuthIdentity> signUpWithCredential({
    required String email,
    required String password,
  }) async {
    try {
      final UserCredential credential = await _auth
          .createUserWithEmailAndPassword(email: email, password: password);
      final User? user = credential.user;
      if (user == null) {
        throw AuthGatewayException(AuthGatewayErrorCode.noCurrentIdentity);
      }
      return _mapIdentity(user);
    } on FirebaseAuthException catch (error) {
      throw _mapException(error);
    }
  }

  @override
  Future<AuthIdentity> signInWithCredential({
    required String email,
    required String password,
  }) async {
    try {
      final UserCredential credential = await _auth.signInWithEmailAndPassword(
        email: email,
        password: password,
      );
      final User? user = credential.user;
      if (user == null) {
        throw AuthGatewayException(AuthGatewayErrorCode.noCurrentIdentity);
      }
      return _mapIdentity(user);
    } on FirebaseAuthException catch (error) {
      throw _mapException(error);
    }
  }

  @override
  Future<void> sendEmailVerificationMessage() async {
    try {
      await _requireUser().sendEmailVerification();
    } on FirebaseAuthException catch (error) {
      throw _mapException(error);
    }
  }

  @override
  Future<void> resendEmailVerificationMessage() async {
    try {
      await _requireUser().sendEmailVerification();
    } on FirebaseAuthException catch (error) {
      throw _mapException(error);
    }
  }

  @override
  Future<void> sendPasswordResetMessage(String email) async {
    try {
      await _auth.sendPasswordResetEmail(email: email);
    } on FirebaseAuthException catch (error) {
      // FEAT-014: the recovery response never reveals whether an email holds
      // an account. A missing account resolves like a successful send.
      if (error.code == 'user-not-found') {
        return;
      }
      throw _mapException(error);
    }
  }

  @override
  Future<String> retrieveIdentityAssertion({
    bool forceRefresh = true,
    AuthContinuationStage stage = AuthContinuationStage.signIn,
  }) async {
    try {
      final User user = _requireUser();
      if (forceRefresh) {
        await user.reload();
      }
      final String? assertion = await user.getIdToken(forceRefresh);
      if (assertion == null || assertion.isEmpty) {
        throw AuthGatewayException(AuthGatewayErrorCode.noCurrentIdentity);
      }
      return assertion;
    } on FirebaseAuthException catch (error) {
      throw _mapException(error);
    }
  }

  @override
  Future<void> signOut() async {
    try {
      await _auth.signOut();
    } on FirebaseAuthException catch (error) {
      throw _mapException(error);
    }
  }

  User _requireUser() {
    final User? user = _auth.currentUser;
    if (user == null) {
      throw AuthGatewayException(AuthGatewayErrorCode.noCurrentIdentity);
    }
    return user;
  }

  AuthIdentity _mapIdentity(User user) {
    return AuthIdentity(
      email: user.email ?? '',
      emailVerified: user.emailVerified,
      displayName: user.displayName,
    );
  }

  AuthGatewayException _mapException(FirebaseAuthException error) {
    final AuthGatewayErrorCode code;
    switch (error.code) {
      case 'invalid-email':
      case 'missing-email':
        code = AuthGatewayErrorCode.invalidEmail;
      case 'email-already-in-use':
        code = AuthGatewayErrorCode.emailAlreadyInUse;
      case 'weak-password':
        code = AuthGatewayErrorCode.weakPassword;
      case 'user-not-found':
      case 'wrong-password':
      case 'invalid-credential':
      case 'invalid-login-credentials':
      case 'user-disabled':
      case 'missing-password':
        // Sign-in and user-disabled responses stay non-enumerating.
        code = AuthGatewayErrorCode.invalidCredentials;
      case 'too-many-requests':
        code = AuthGatewayErrorCode.tooManyRequests;
      case 'network-request-failed':
        code = AuthGatewayErrorCode.network;
      case 'operation-not-allowed':
        code = AuthGatewayErrorCode.operationNotAllowed;
      case 'requires-recent-login':
        code = AuthGatewayErrorCode.recentLoginRequired;
      case 'expired-action-code':
      case 'invalid-action-code':
        code = AuthGatewayErrorCode.expiredActionCode;
      default:
        code = AuthGatewayErrorCode.unknown;
    }
    return AuthGatewayException(code, cause: error);
  }
}
