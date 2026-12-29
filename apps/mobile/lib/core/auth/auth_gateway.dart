/// Provider-neutral Authentication Service gateway
/// (`docs/Envoy/architecture.md` § Component: Mobile App; `ADR-003`).
///
/// Feature and screen code imports this interface and its provider-neutral
/// models only. The Firebase binding lives in `firebase_auth_gateway.dart`.
library;

/// Stable provider identity exposed to the app without provider-specific types.
class AuthIdentity {
  const AuthIdentity({
    required this.email,
    required this.emailVerified,
    this.displayName,
  });

  final String email;
  final bool emailVerified;
  final String? displayName;

  @override
  String toString() => 'AuthIdentity(emailVerified: $emailVerified)';
}

/// Core Service gate the identity assertion is being handed to.
///
/// MFA, legal re-acceptance, and reactivation are Core Service gates
/// (`docs/Envoy/features/FEAT-014.md`); the Authentication Service only keeps
/// the authenticated identity available while the app completes C-004.
enum AuthContinuationStage {
  signUp,
  signIn,
  mfa,
  legalReacceptance,
  reactivation,
  recovery,
}

/// Provider-neutral failure codes mapped by the adapter (`ADR-003`).
enum AuthGatewayErrorCode {
  invalidCredentials,
  emailAlreadyInUse,
  weakPassword,
  invalidEmail,
  tooManyRequests,
  network,
  operationNotAllowed,
  recentLoginRequired,
  noCurrentIdentity,
  expiredActionCode,
  unknown,
}

/// Provider-neutral auth failure with owner-readable, non-enumerating copy.
class AuthGatewayException implements Exception {
  AuthGatewayException(
    this.code, {
    String? message,
    this.retryAfterSeconds,
    this.cause,
  }) : message = message ?? _defaultMessage(code);

  final AuthGatewayErrorCode code;
  final String message;
  final int? retryAfterSeconds;
  final Object? cause;

  @override
  String toString() => 'AuthGatewayException(${code.name}): $message';
}

String _defaultMessage(AuthGatewayErrorCode code) {
  switch (code) {
    case AuthGatewayErrorCode.invalidCredentials:
      return "That email and password don't match. Check them and try again.";
    case AuthGatewayErrorCode.emailAlreadyInUse:
      return 'An account already uses this email. Sign in instead.';
    case AuthGatewayErrorCode.weakPassword:
      return 'Choose a stronger password and try again.';
    case AuthGatewayErrorCode.invalidEmail:
      return 'Enter a valid email address.';
    case AuthGatewayErrorCode.tooManyRequests:
      return 'Too many attempts. Wait a moment and try again.';
    case AuthGatewayErrorCode.network:
      return 'Could not reach the authentication service. Check your '
          'connection and try again.';
    case AuthGatewayErrorCode.operationNotAllowed:
      return 'This sign-in method is not available right now.';
    case AuthGatewayErrorCode.recentLoginRequired:
      return 'Sign in again to continue.';
    case AuthGatewayErrorCode.noCurrentIdentity:
      return 'Start sign-up or sign-in again.';
    case AuthGatewayErrorCode.expiredActionCode:
      return 'This link has expired. Request a new one and try again.';
    case AuthGatewayErrorCode.unknown:
      return 'Authentication could not be completed. Please try again.';
  }
}

/// Provider-neutral boundary for Authentication Service operations.
abstract interface class AuthGateway {
  /// Current signed-in or signed-up identity, or null when none exists.
  ///
  /// Set [refresh] to reload the provider user (for example after the owner
  /// opens the email verification link).
  Future<AuthIdentity?> currentIdentity({bool refresh = false});

  /// Broadcast identity changes from the provider.
  Stream<AuthIdentity?> get identityChanges;

  /// Creates an identity with email and password credentials.
  Future<AuthIdentity> signUpWithCredential({
    required String email,
    required String password,
  });

  /// Verifies email and password credentials and opens a provider session.
  Future<AuthIdentity> signInWithCredential({
    required String email,
    required String password,
  });

  /// Sends the verification message for the current identity.
  Future<void> sendEmailVerificationMessage();

  /// Resends the verification message for the current identity; the provider
  /// invalidates the previous link.
  Future<void> resendEmailVerificationMessage();

  /// Requests a password reset message. Resolves the same way when the email
  /// matches no account (`FEAT-014` no-enumeration rule).
  Future<void> sendPasswordResetMessage(String email);

  /// Retrieves the signed identity assertion for the Core Service exchange
  /// (`C-002`, `C-003`, `C-005`) at the named Core handoff [stage].
  ///
  /// Provider adapters never implement MFA, legal re-acceptance, or
  /// reactivation; they keep the provider session intact across those Core
  /// Service gates.
  Future<String> retrieveIdentityAssertion({
    bool forceRefresh = true,
    AuthContinuationStage stage = AuthContinuationStage.signIn,
  });

  /// Clears the provider session.
  Future<void> signOut();
}
