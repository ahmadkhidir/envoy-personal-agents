/// The single Core Service contract client for Year-one endpoints
/// (`C-002`–`C-054`).
///
/// Every method sends an `X-Correlation-Id` header, attaches the Core Service
/// session bearer token where the contract requires it, validates the response
/// or error payload against its contract before returning, and handles 401 /
/// 403 / 409 / 422 / 429 / 5xx with single-flight session rotation and
/// revocation (`docs/Envoy/architecture.md` § Cross-Cutting Concerns,
/// `NFR-017`; `apps/mobile/AGENTS.md` contract conformance invariant).
library;

import 'dart:convert';

import '../contracts/contracts.dart';
import 'core_exceptions.dart';
import 'core_http_transport.dart';
import 'core_session.dart';
import 'correlation_id.dart';

class _CoreExchange {
  const _CoreExchange(this.response, this.correlationId);

  final CoreHttpResponse response;
  final String correlationId;
}

/// Single typed client for every Core Service HTTP contract.
class CoreServiceClient {
  CoreServiceClient({
    required Uri baseUri,
    required this.transport,
    CoreSessionManager? sessionManager,
    String Function()? correlationIdGenerator,
  }) : _baseUri = _validateBaseUri(baseUri),
       _sessionManager = sessionManager ?? CoreSessionManager(),
       _ownsSessionManager = sessionManager == null,
       _correlationIdGenerator =
           correlationIdGenerator ?? generateCorrelationId;

  final Uri _baseUri;
  final CoreHttpTransport transport;
  final CoreSessionManager _sessionManager;
  final bool _ownsSessionManager;
  final String Function() _correlationIdGenerator;
  Future<bool>? _refreshInFlight;

  Uri get baseUri => _baseUri;
  CoreSessionManager get sessionManager => _sessionManager;

  static Uri _validateBaseUri(Uri baseUri) {
    if (baseUri.scheme != 'https') {
      throw ArgumentError.value(
        baseUri,
        'baseUri',
        'Core Service traffic must use HTTPS (NFR-013).',
      );
    }
    if (!baseUri.hasAuthority || baseUri.host.isEmpty) {
      throw ArgumentError.value(
        baseUri,
        'baseUri',
        'Must include the Core Service host.',
      );
    }
    if (baseUri.hasQuery || baseUri.hasFragment) {
      throw ArgumentError.value(
        baseUri,
        'baseUri',
        'Must not include a query or fragment.',
      );
    }
    return baseUri;
  }

  /// Releases the transport and any session manager created by this client.
  Future<void> close() async {
    transport.close();
    if (_ownsSessionManager) {
      await _sessionManager.dispose();
    }
  }

  String _nextCorrelationId() {
    final String id = _correlationIdGenerator();
    if (id.isEmpty || id.length > 128) {
      throw StateError(
        'Correlation id generator must return 1 to 128 characters.',
      );
    }
    return id;
  }

  Uri _resolveUri(String path, Map<String, String?> query) {
    final String basePath = _baseUri.path.endsWith('/')
        ? _baseUri.path.substring(0, _baseUri.path.length - 1)
        : _baseUri.path;
    final String combined = path.startsWith('/')
        ? '$basePath$path'
        : '$basePath/$path';
    final Map<String, String> queryParameters = <String, String>{};
    for (final MapEntry<String, String?> entry in query.entries) {
      final String? value = entry.value;
      if (value != null) {
        queryParameters[entry.key] = value;
      }
    }
    return Uri(
      scheme: _baseUri.scheme,
      userInfo: _baseUri.userInfo.isEmpty ? null : _baseUri.userInfo,
      host: _baseUri.host,
      port: _baseUri.hasPort ? _baseUri.port : null,
      path: combined,
      queryParameters: queryParameters.isEmpty ? null : queryParameters,
    );
  }

  String _pathSegment(
    String value, {
    required String contractId,
    required String field,
  }) {
    if (value.isEmpty) {
      failContract(contractId, field, 'Must not be empty.');
    }
    return Uri.encodeComponent(value);
  }

  Future<_CoreExchange> _send({
    required CoreHttpMethod method,
    required String path,
    Map<String, String?> query = const <String, String?>{},
    Map<String, Object?>? body,
    required bool authenticated,
    required String contractId,
  }) async {
    final String requestId = _nextCorrelationId();
    final Uri uri = _resolveUri(path, query);
    final String? encodedBody = body == null ? null : jsonEncode(body);
    String? usedToken;

    for (var attempt = 0; attempt < 2; attempt++) {
      final Map<String, String> headers = <String, String>{
        'X-Correlation-Id': requestId,
        'Accept': 'application/json',
      };
      if (encodedBody != null) {
        headers['Content-Type'] = 'application/json';
      }
      if (authenticated) {
        final String? token = _sessionManager.accessToken;
        if (token == null) {
          throw CoreApiException(
            statusCode: 401,
            error: const CoreApiError(
              code: 'sessionRequired',
              message: 'Please sign in to continue.',
            ),
            correlationId: requestId,
            sessionEnded: true,
          );
        }
        usedToken = token;
        headers['Authorization'] = 'Bearer $token';
      }

      final CoreHttpResponse response;
      try {
        response = await transport.send(
          CoreHttpRequest(
            method: method,
            uri: uri,
            headers: headers,
            body: encodedBody,
          ),
        );
      } on CoreTransportException catch (error) {
        throw CoreTransportException(
          message: error.message,
          correlationId: error.correlationId ?? requestId,
          cause: error.cause,
        );
      } catch (error) {
        throw CoreTransportException(
          message: 'The request could not be completed. Please try again.',
          correlationId: requestId,
          cause: error,
        );
      }

      if (response.statusCode == 401 && authenticated) {
        if (attempt == 0) {
          final String? currentToken = _sessionManager.accessToken;
          if (currentToken != null && currentToken != usedToken) {
            // Another concurrent request already rotated the session.
            continue;
          }
          if (_sessionManager.refreshToken != null) {
            final bool rotated = await _refreshSession();
            if (rotated) {
              continue;
            }
          }
          _throwEndedSession(
            response,
            requestId,
            contractId: contractId,
            reason: CoreSessionEndReason.expired,
          );
        }
        _throwEndedSession(
          response,
          requestId,
          contractId: contractId,
          reason: CoreSessionEndReason.expired,
        );
      }

      return _CoreExchange(response, requestId);
    }
    throw StateError('unreachable');
  }

  /// Single-flight C-006 rotation shared by concurrent 401 responses.
  Future<bool> _refreshSession() {
    final Future<bool>? existing = _refreshInFlight;
    if (existing != null) {
      return existing;
    }
    late final Future<bool> future;
    future = _performRefresh().whenComplete(() {
      if (identical(_refreshInFlight, future)) {
        _refreshInFlight = null;
      }
    });
    _refreshInFlight = future;
    return future;
  }

  Future<bool> _performRefresh() async {
    final String? refreshToken = _sessionManager.refreshToken;
    if (refreshToken == null) {
      return false;
    }
    final _CoreExchange exchange = await _send(
      method: CoreHttpMethod.post,
      path: '/auth/session',
      body: <String, Object?>{'refreshToken': refreshToken},
      authenticated: false,
      contractId: 'C-006',
    );
    if (exchange.response.statusCode == 401) {
      _sessionManager.revoke(reason: CoreSessionEndReason.rotationRejected);
      _throwApiError(exchange, contractId: 'C-006', sessionEnded: true);
    }
    final SessionCredentials credentials = _decodeModel<SessionCredentials>(
      exchange,
      expectedStatuses: const <int>{200},
      contractId: 'C-006',
      parse: SessionCredentials.fromJson,
      path: 'sessionCredentials',
    );
    _sessionManager.applyRotation(
      CoreSession(
        accessToken: credentials.accessToken,
        refreshToken: credentials.refreshToken,
        expiresAt: credentials.expiresAt,
        accountSession: credentials.session,
      ),
    );
    return true;
  }

  Never _throwEndedSession(
    CoreHttpResponse response,
    String requestId, {
    required String contractId,
    required CoreSessionEndReason reason,
  }) {
    final CoreApiError error = _parseErrorPayload(
      response,
      requestId: requestId,
      contractId: contractId,
    );
    _sessionManager.revoke(reason: reason);
    throw CoreApiException(
      statusCode: response.statusCode,
      error: error,
      correlationId: _errorCorrelationId(error, requestId),
      sessionEnded: true,
    );
  }

  String _errorCorrelationId(CoreApiError error, String requestId) {
    final String? echoed = error.correlationId;
    return echoed != null && echoed.isNotEmpty ? echoed : requestId;
  }

  Never _throwApiError(
    _CoreExchange exchange, {
    required String contractId,
    bool sessionEnded = false,
  }) {
    final CoreApiError error = _parseErrorPayload(
      exchange.response,
      requestId: exchange.correlationId,
      contractId: contractId,
    );
    throw CoreApiException(
      statusCode: exchange.response.statusCode,
      error: error,
      correlationId: _errorCorrelationId(error, exchange.correlationId),
      sessionEnded: sessionEnded,
    );
  }

  CoreApiError _parseErrorPayload(
    CoreHttpResponse response, {
    required String requestId,
    required String contractId,
  }) {
    Object? decoded;
    try {
      decoded = jsonDecode(response.body);
    } on FormatException {
      throw CoreProtocolException(
        contractId: contractId,
        message: 'Error response is not valid JSON.',
        correlationId: requestId,
        statusCode: response.statusCode,
      );
    }
    try {
      return CoreApiError.fromJson(
        decoded,
        path: 'error',
        contractId: contractId,
      );
    } on ContractValidationException catch (error) {
      throw CoreProtocolException(
        contractId: contractId,
        message: error.message,
        correlationId: requestId,
        statusCode: response.statusCode,
        issues: error.issues,
      );
    }
  }

  Object? _decodeJson(_CoreExchange exchange, {required String contractId}) {
    final String body = exchange.response.body.trim();
    if (body.isEmpty) {
      throw CoreProtocolException(
        contractId: contractId,
        message: 'Response body is empty.',
        correlationId: exchange.correlationId,
        statusCode: exchange.response.statusCode,
      );
    }
    try {
      return jsonDecode(body);
    } on FormatException {
      throw CoreProtocolException(
        contractId: contractId,
        message: 'Response body is not valid JSON.',
        correlationId: exchange.correlationId,
        statusCode: exchange.response.statusCode,
      );
    }
  }

  T _validateContract<T>(
    T Function() parse, {
    required String contractId,
    required String correlationId,
    int? statusCode,
  }) {
    try {
      return parse();
    } on ContractValidationException catch (error) {
      throw CoreProtocolException(
        contractId: contractId,
        message: error.message,
        correlationId: correlationId,
        statusCode: statusCode,
        issues: error.issues,
      );
    }
  }

  T _decodeModel<T>(
    _CoreExchange exchange, {
    required Set<int> expectedStatuses,
    required String contractId,
    required JsonModelParser<T> parse,
    required String path,
  }) {
    if (!expectedStatuses.contains(exchange.response.statusCode)) {
      _throwApiError(exchange, contractId: contractId);
    }
    final Object? decoded = _decodeJson(exchange, contractId: contractId);
    return _validateContract<T>(
      () => parse(decoded, path: path, contractId: contractId),
      contractId: contractId,
      correlationId: exchange.correlationId,
      statusCode: exchange.response.statusCode,
    );
  }

  List<T> _decodeItems<T>(
    _CoreExchange exchange, {
    required Set<int> expectedStatuses,
    required String contractId,
    required JsonModelParser<T> parse,
  }) {
    if (!expectedStatuses.contains(exchange.response.statusCode)) {
      _throwApiError(exchange, contractId: contractId);
    }
    final Object? decoded = _decodeJson(exchange, contractId: contractId);
    return _validateContract<List<T>>(
      () => readItemsEnvelope<T>(
        decoded,
        contractId: contractId,
        path: 'items',
        parse: parse,
      ),
      contractId: contractId,
      correlationId: exchange.correlationId,
      statusCode: exchange.response.statusCode,
    );
  }

  void _expectNoContent(
    _CoreExchange exchange, {
    required int expectedStatus,
    required String contractId,
  }) {
    if (exchange.response.statusCode != expectedStatus) {
      _throwApiError(exchange, contractId: contractId);
    }
  }

  CoreSession _coreSession({
    required String accessToken,
    required String refreshToken,
    required DateTime expiresAt,
    required AccountSession session,
  }) {
    return CoreSession(
      accessToken: accessToken,
      refreshToken: refreshToken,
      expiresAt: expiresAt,
      accountSession: session,
    );
  }

  // ---------------------------------------------------------------------------
  // C-002 through C-006: Auth, session rotation, and sign-out
  // ---------------------------------------------------------------------------

  /// C-002 `POST /auth/sign-up`. Establishes the Core session on success.
  Future<SignUpResult> createAccount(AccountSignUpRequest request) async {
    final _CoreExchange exchange = await _send(
      method: CoreHttpMethod.post,
      path: '/auth/sign-up',
      body: request.toJson(),
      authenticated: false,
      contractId: 'C-002',
    );
    final SignUpResult result = _decodeModel<SignUpResult>(
      exchange,
      expectedStatuses: const <int>{201},
      contractId: 'C-002',
      parse: SignUpResult.fromJson,
      path: 'signUpResult',
    );
    _sessionManager.establish(
      _coreSession(
        accessToken: result.accessToken,
        refreshToken: result.refreshToken,
        expiresAt: result.expiresAt,
        session: result.session,
      ),
    );
    return result;
  }

  /// C-003 `POST /auth/sign-in`. Establishes the Core session only when the
  /// response reaches `signedIn`; MFA, legal, and reactivation steps continue
  /// through C-004.
  Future<SignInResult> signIn(SignInRequest request) async {
    final _CoreExchange exchange = await _send(
      method: CoreHttpMethod.post,
      path: '/auth/sign-in',
      body: request.toJson(),
      authenticated: false,
      contractId: 'C-003',
    );
    final SignInResult result = _decodeModel<SignInResult>(
      exchange,
      expectedStatuses: const <int>{200},
      contractId: 'C-003',
      parse: SignInResult.fromJson,
      path: 'signInResult',
    );
    _establishIfSignedIn(result);
    return result;
  }

  /// C-004 `POST /auth/sign-in/continuation`.
  Future<SignInResult> continueSignIn(SignInContinuationRequest request) async {
    final _CoreExchange exchange = await _send(
      method: CoreHttpMethod.post,
      path: '/auth/sign-in/continuation',
      body: request.toJson(),
      authenticated: false,
      contractId: 'C-004',
    );
    final SignInResult result = _decodeModel<SignInResult>(
      exchange,
      expectedStatuses: const <int>{200},
      contractId: 'C-004',
      parse: SignInResult.fromJson,
      path: 'signInResult',
    );
    _establishIfSignedIn(result);
    return result;
  }

  void _establishIfSignedIn(SignInResult result) {
    if (result.status != SignInStatus.signedIn) {
      return;
    }
    _sessionManager.establish(
      _coreSession(
        accessToken: result.accessToken!,
        refreshToken: result.refreshToken!,
        expiresAt: result.expiresAt!,
        session: result.session!,
      ),
    );
  }

  /// C-005 `POST /auth/recovery/complete`. Revokes every server session and
  /// device; clears any local Core session on success.
  Future<void> completeAccountRecovery(AccountRecoveryRequest request) async {
    final _CoreExchange exchange = await _send(
      method: CoreHttpMethod.post,
      path: '/auth/recovery/complete',
      body: request.toJson(),
      authenticated: false,
      contractId: 'C-005',
    );
    _expectNoContent(exchange, expectedStatus: 204, contractId: 'C-005');
    _sessionManager.revoke(reason: CoreSessionEndReason.recoveryCompleted);
  }

  /// C-006 `POST /auth/session`. Rotates credentials and updates the local
  /// session; a rejected refresh token revokes the local session.
  Future<SessionCredentials> rotateSession({String? refreshToken}) async {
    final String? token = refreshToken ?? _sessionManager.refreshToken;
    if (token == null) {
      failContract('C-006', 'refreshToken', 'Required property is missing.');
    }
    final _CoreExchange exchange = await _send(
      method: CoreHttpMethod.post,
      path: '/auth/session',
      body: <String, Object?>{'refreshToken': token},
      authenticated: false,
      contractId: 'C-006',
    );
    if (exchange.response.statusCode == 401) {
      _sessionManager.revoke(reason: CoreSessionEndReason.rotationRejected);
      _throwApiError(exchange, contractId: 'C-006', sessionEnded: true);
    }
    final SessionCredentials credentials = _decodeModel<SessionCredentials>(
      exchange,
      expectedStatuses: const <int>{200},
      contractId: 'C-006',
      parse: SessionCredentials.fromJson,
      path: 'sessionCredentials',
    );
    _sessionManager.applyRotation(
      _coreSession(
        accessToken: credentials.accessToken,
        refreshToken: credentials.refreshToken,
        expiresAt: credentials.expiresAt,
        session: credentials.session,
      ),
    );
    return credentials;
  }

  /// C-006 `DELETE /auth/session`. Revokes the active session and, when
  /// supplied, the device push registration, then clears the local session.
  Future<void> signOut({String? deviceRegistrationId}) async {
    final SignOutRequest request = SignOutRequest(
      deviceRegistrationId: deviceRegistrationId,
    );
    final Map<String, Object?> body = request.toJson();
    final _CoreExchange exchange = await _send(
      method: CoreHttpMethod.delete,
      path: '/auth/session',
      body: body.isEmpty ? null : body,
      authenticated: true,
      contractId: 'C-006',
    );
    _expectNoContent(exchange, expectedStatus: 204, contractId: 'C-006');
    _sessionManager.revoke(reason: CoreSessionEndReason.signedOut);
  }

  // ---------------------------------------------------------------------------
  // C-007 and C-008: Legal documents and acceptances
  // ---------------------------------------------------------------------------

  /// C-007 `GET /legal-documents`.
  Future<List<LegalDocument>> listLegalDocuments({
    LegalDocumentType? documentType,
  }) async {
    final _CoreExchange exchange = await _send(
      method: CoreHttpMethod.get,
      path: '/legal-documents',
      query: <String, String?>{'documentType': documentType?.wire},
      authenticated: false,
      contractId: 'C-007',
    );
    return _decodeItems<LegalDocument>(
      exchange,
      expectedStatuses: const <int>{200},
      contractId: 'C-007',
      parse: LegalDocument.fromJson,
    );
  }

  /// C-008 `GET /account/legal-acceptances`.
  Future<List<LegalAcceptanceStatus>> listLegalAcceptances() async {
    final _CoreExchange exchange = await _send(
      method: CoreHttpMethod.get,
      path: '/account/legal-acceptances',
      authenticated: true,
      contractId: 'C-008',
    );
    return _decodeItems<LegalAcceptanceStatus>(
      exchange,
      expectedStatuses: const <int>{200},
      contractId: 'C-008',
      parse: LegalAcceptanceStatus.fromJson,
    );
  }

  /// C-008 `POST /account/legal-acceptances`.
  Future<LegalAcceptance> acceptLegalDocument(
    AcceptLegalDocumentRequest request,
  ) async {
    final _CoreExchange exchange = await _send(
      method: CoreHttpMethod.post,
      path: '/account/legal-acceptances',
      body: request.toJson(),
      authenticated: true,
      contractId: 'C-008',
    );
    return _decodeModel<LegalAcceptance>(
      exchange,
      expectedStatuses: const <int>{201},
      contractId: 'C-008',
      parse: LegalAcceptance.fromJson,
      path: 'legalAcceptance',
    );
  }

  // ---------------------------------------------------------------------------
  // C-009 through C-018: Account, onboarding, privacy, profile
  // ---------------------------------------------------------------------------

  /// C-009 `GET /account/onboarding`.
  Future<OnboardingState> getOnboardingState() async {
    final _CoreExchange exchange = await _send(
      method: CoreHttpMethod.get,
      path: '/account/onboarding',
      authenticated: true,
      contractId: 'C-009',
    );
    return _decodeModel<OnboardingState>(
      exchange,
      expectedStatuses: const <int>{200},
      contractId: 'C-009',
      parse: OnboardingState.fromJson,
      path: 'onboardingState',
    );
  }

  /// C-009 `POST /account/onboarding`.
  Future<AccountView> completeOnboarding() async {
    final _CoreExchange exchange = await _send(
      method: CoreHttpMethod.post,
      path: '/account/onboarding',
      authenticated: true,
      contractId: 'C-009',
    );
    return _decodeModel<AccountView>(
      exchange,
      expectedStatuses: const <int>{200},
      contractId: 'C-009',
      parse: AccountView.fromJson,
      path: 'account',
    );
  }

  /// C-010 `GET /account/personal-agent`.
  Future<PersonalAgent> getPersonalAgent() async {
    final _CoreExchange exchange = await _send(
      method: CoreHttpMethod.get,
      path: '/account/personal-agent',
      authenticated: true,
      contractId: 'C-010',
    );
    return _decodeModel<PersonalAgent>(
      exchange,
      expectedStatuses: const <int>{200},
      contractId: 'C-010',
      parse: PersonalAgent.fromJson,
      path: 'personalAgent',
    );
  }

  /// C-010 `POST /account/personal-agent`. Idempotent provisioning/retry.
  Future<PersonalAgent> provisionPersonalAgent() async {
    final _CoreExchange exchange = await _send(
      method: CoreHttpMethod.post,
      path: '/account/personal-agent',
      authenticated: true,
      contractId: 'C-010',
    );
    return _decodeModel<PersonalAgent>(
      exchange,
      expectedStatuses: const <int>{200, 201},
      contractId: 'C-010',
      parse: PersonalAgent.fromJson,
      path: 'personalAgent',
    );
  }

  /// C-011 `GET /account`.
  Future<AccountView> getAccount() async {
    final _CoreExchange exchange = await _send(
      method: CoreHttpMethod.get,
      path: '/account',
      authenticated: true,
      contractId: 'C-011',
    );
    return _decodeModel<AccountView>(
      exchange,
      expectedStatuses: const <int>{200},
      contractId: 'C-011',
      parse: AccountView.fromJson,
      path: 'account',
    );
  }

  /// C-011 `PATCH /account`.
  Future<AccountView> updateAccount(AccountSettingsUpdate update) async {
    final _CoreExchange exchange = await _send(
      method: CoreHttpMethod.patch,
      path: '/account',
      body: update.toJson(),
      authenticated: true,
      contractId: 'C-011',
    );
    return _decodeModel<AccountView>(
      exchange,
      expectedStatuses: const <int>{200},
      contractId: 'C-011',
      parse: AccountView.fromJson,
      path: 'account',
    );
  }

  /// C-011 `DELETE /account`. Clears the local session after the server
  /// records deletion.
  Future<void> deleteAccount() async {
    final _CoreExchange exchange = await _send(
      method: CoreHttpMethod.delete,
      path: '/account',
      authenticated: true,
      contractId: 'C-011',
    );
    _expectNoContent(exchange, expectedStatus: 204, contractId: 'C-011');
    _sessionManager.revoke(reason: CoreSessionEndReason.accountDeleted);
  }

  /// C-012 `POST /account/deactivation`. Clears the local session after the
  /// account becomes deactivated.
  Future<AccountView> deactivateAccount() async {
    final _CoreExchange exchange = await _send(
      method: CoreHttpMethod.post,
      path: '/account/deactivation',
      authenticated: true,
      contractId: 'C-012',
    );
    final AccountView account = _decodeModel<AccountView>(
      exchange,
      expectedStatuses: const <int>{200},
      contractId: 'C-012',
      parse: AccountView.fromJson,
      path: 'account',
    );
    _sessionManager.revoke(reason: CoreSessionEndReason.accountDeactivated);
    return account;
  }

  /// C-013 `POST /account/email-change` — start or resend.
  Future<AccountView> startOrResendEmailChange(
    EmailChangeRequest request,
  ) async {
    final _CoreExchange exchange = await _send(
      method: CoreHttpMethod.post,
      path: '/account/email-change',
      body: request.toJson(),
      authenticated: true,
      contractId: 'C-013',
    );
    return _decodeModel<AccountView>(
      exchange,
      expectedStatuses: const <int>{200},
      contractId: 'C-013',
      parse: AccountView.fromJson,
      path: 'account',
    );
  }

  /// C-013 `PUT /account/email-change`.
  Future<AccountView> verifyEmailChange(
    VerifyEmailChangeRequest request,
  ) async {
    final _CoreExchange exchange = await _send(
      method: CoreHttpMethod.put,
      path: '/account/email-change',
      body: request.toJson(),
      authenticated: true,
      contractId: 'C-013',
    );
    return _decodeModel<AccountView>(
      exchange,
      expectedStatuses: const <int>{200},
      contractId: 'C-013',
      parse: AccountView.fromJson,
      path: 'account',
    );
  }

  /// C-013 `DELETE /account/email-change`.
  Future<AccountView> cancelEmailChange() async {
    final _CoreExchange exchange = await _send(
      method: CoreHttpMethod.delete,
      path: '/account/email-change',
      authenticated: true,
      contractId: 'C-013',
    );
    return _decodeModel<AccountView>(
      exchange,
      expectedStatuses: const <int>{200},
      contractId: 'C-013',
      parse: AccountView.fromJson,
      path: 'account',
    );
  }

  /// C-014 `GET /account/sessions`.
  Future<List<AccountSession>> listAccountSessions({
    AccountSessionStatus? status,
  }) async {
    final _CoreExchange exchange = await _send(
      method: CoreHttpMethod.get,
      path: '/account/sessions',
      query: <String, String?>{'status': status?.wire},
      authenticated: true,
      contractId: 'C-014',
    );
    return _decodeItems<AccountSession>(
      exchange,
      expectedStatuses: const <int>{200},
      contractId: 'C-014',
      parse: AccountSession.fromJson,
    );
  }

  /// C-015 `DELETE /account/sessions/{accountSessionId}`.
  Future<AccountSession> revokeAccountSession(String accountSessionId) async {
    final String id = _pathSegment(
      accountSessionId,
      contractId: 'C-015',
      field: 'accountSessionId',
    );
    final _CoreExchange exchange = await _send(
      method: CoreHttpMethod.delete,
      path: '/account/sessions/$id',
      authenticated: true,
      contractId: 'C-015',
    );
    return _decodeModel<AccountSession>(
      exchange,
      expectedStatuses: const <int>{200},
      contractId: 'C-015',
      parse: AccountSession.fromJson,
      path: 'session',
    );
  }

  /// C-016 `GET /account/privacy-requests`.
  Future<List<PrivacyRequest>> listPrivacyRequests() async {
    final _CoreExchange exchange = await _send(
      method: CoreHttpMethod.get,
      path: '/account/privacy-requests',
      authenticated: true,
      contractId: 'C-016',
    );
    return _decodeItems<PrivacyRequest>(
      exchange,
      expectedStatuses: const <int>{200},
      contractId: 'C-016',
      parse: PrivacyRequest.fromJson,
    );
  }

  /// C-016 `POST /account/privacy-requests`. Returns the existing open request
  /// of the same type when one exists (200) or creates a new one (201).
  Future<PrivacyRequest> createPrivacyRequest(
    PrivacyRequestType requestType,
  ) async {
    final _CoreExchange exchange = await _send(
      method: CoreHttpMethod.post,
      path: '/account/privacy-requests',
      body: <String, Object?>{'requestType': requestType.wire},
      authenticated: true,
      contractId: 'C-016',
    );
    return _decodeModel<PrivacyRequest>(
      exchange,
      expectedStatuses: const <int>{200, 201},
      contractId: 'C-016',
      parse: PrivacyRequest.fromJson,
      path: 'privacyRequest',
    );
  }

  /// C-017 `GET /account/privacy-requests/{privacyRequestId}/export`.
  Future<PrivacyExportDownload> downloadPrivacyExport(
    String privacyRequestId,
  ) async {
    final String id = _pathSegment(
      privacyRequestId,
      contractId: 'C-017',
      field: 'privacyRequestId',
    );
    final _CoreExchange exchange = await _send(
      method: CoreHttpMethod.get,
      path: '/account/privacy-requests/$id/export',
      authenticated: true,
      contractId: 'C-017',
    );
    final PrivacyExport export = _decodeModel<PrivacyExport>(
      exchange,
      expectedStatuses: const <int>{200},
      contractId: 'C-017',
      parse: PrivacyExport.fromJson,
      path: 'privacyExport',
    );
    final String fileName = 'envoy-export-$privacyRequestId.json';
    final String expectedDisposition = 'attachment; filename="$fileName"';
    final String? disposition = exchange.response.header('content-disposition');
    if (disposition == null || disposition.trim() != expectedDisposition) {
      throw CoreProtocolException(
        contractId: 'C-017',
        message:
            'Content-Disposition must name the single export file for the '
            'request.',
        correlationId: exchange.correlationId,
        statusCode: exchange.response.statusCode,
      );
    }
    return PrivacyExportDownload(export: export, fileName: fileName);
  }

  /// C-018 `GET /account/profile`.
  Future<OwnerProfile> getOwnerProfile() async {
    final _CoreExchange exchange = await _send(
      method: CoreHttpMethod.get,
      path: '/account/profile',
      authenticated: true,
      contractId: 'C-018',
    );
    return _decodeModel<OwnerProfile>(
      exchange,
      expectedStatuses: const <int>{200},
      contractId: 'C-018',
      parse: OwnerProfile.fromJson,
      path: 'ownerProfile',
    );
  }

  /// C-018 `PUT /account/profile`.
  Future<OwnerProfile> updateOwnerProfile(OwnerProfileUpdate update) async {
    final _CoreExchange exchange = await _send(
      method: CoreHttpMethod.put,
      path: '/account/profile',
      body: update.toJson(),
      authenticated: true,
      contractId: 'C-018',
    );
    return _decodeModel<OwnerProfile>(
      exchange,
      expectedStatuses: const <int>{200},
      contractId: 'C-018',
      parse: OwnerProfile.fromJson,
      path: 'ownerProfile',
    );
  }

  // ---------------------------------------------------------------------------
  // C-019 through C-024: Friendships and friend groups
  // ---------------------------------------------------------------------------

  /// C-019 `GET /friendships`.
  Future<List<FriendshipView>> listFriendships({
    FriendshipViewFilter view = FriendshipViewFilter.all,
  }) async {
    final _CoreExchange exchange = await _send(
      method: CoreHttpMethod.get,
      path: '/friendships',
      query: <String, String?>{'view': view.wire},
      authenticated: true,
      contractId: 'C-019',
    );
    return _decodeItems<FriendshipView>(
      exchange,
      expectedStatuses: const <int>{200},
      contractId: 'C-019',
      parse: FriendshipView.fromJson,
    );
  }

  /// C-019 `POST /friendships`. A repeated invite returns 200 for the existing
  /// friendship; a new pending invite returns 201.
  Future<FriendshipView> inviteFriend(FriendInviteRequest request) async {
    final _CoreExchange exchange = await _send(
      method: CoreHttpMethod.post,
      path: '/friendships',
      body: request.toJson(),
      authenticated: true,
      contractId: 'C-019',
    );
    return _decodeModel<FriendshipView>(
      exchange,
      expectedStatuses: const <int>{200, 201},
      contractId: 'C-019',
      parse: FriendshipView.fromJson,
      path: 'friendshipView',
    );
  }

  /// C-020 `POST /friendships/{friendshipId}/consent`.
  Future<FriendshipView> respondToFriendshipConsent(
    String friendshipId,
    FriendshipConsentRequest request,
  ) async {
    final String id = _pathSegment(
      friendshipId,
      contractId: 'C-020',
      field: 'friendshipId',
    );
    final _CoreExchange exchange = await _send(
      method: CoreHttpMethod.post,
      path: '/friendships/$id/consent',
      body: request.toJson(),
      authenticated: true,
      contractId: 'C-020',
    );
    return _decodeModel<FriendshipView>(
      exchange,
      expectedStatuses: const <int>{200},
      contractId: 'C-020',
      parse: FriendshipView.fromJson,
      path: 'friendshipView',
    );
  }

  /// C-021 `DELETE /friendships/{friendshipId}`.
  Future<FriendshipView> cancelOrRemoveFriendship(String friendshipId) async {
    final String id = _pathSegment(
      friendshipId,
      contractId: 'C-021',
      field: 'friendshipId',
    );
    final _CoreExchange exchange = await _send(
      method: CoreHttpMethod.delete,
      path: '/friendships/$id',
      authenticated: true,
      contractId: 'C-021',
    );
    return _decodeModel<FriendshipView>(
      exchange,
      expectedStatuses: const <int>{200},
      contractId: 'C-021',
      parse: FriendshipView.fromJson,
      path: 'friendshipView',
    );
  }

  /// C-022 `POST /friendships/{friendshipId}/block`.
  Future<FriendshipView> blockFriendship(String friendshipId) async {
    final String id = _pathSegment(
      friendshipId,
      contractId: 'C-022',
      field: 'friendshipId',
    );
    final _CoreExchange exchange = await _send(
      method: CoreHttpMethod.post,
      path: '/friendships/$id/block',
      authenticated: true,
      contractId: 'C-022',
    );
    return _decodeModel<FriendshipView>(
      exchange,
      expectedStatuses: const <int>{200},
      contractId: 'C-022',
      parse: FriendshipView.fromJson,
      path: 'friendshipView',
    );
  }

  /// C-022 `DELETE /friendships/{friendshipId}/block`.
  Future<FriendshipView> unblockFriendship(String friendshipId) async {
    final String id = _pathSegment(
      friendshipId,
      contractId: 'C-022',
      field: 'friendshipId',
    );
    final _CoreExchange exchange = await _send(
      method: CoreHttpMethod.delete,
      path: '/friendships/$id/block',
      authenticated: true,
      contractId: 'C-022',
    );
    return _decodeModel<FriendshipView>(
      exchange,
      expectedStatuses: const <int>{200},
      contractId: 'C-022',
      parse: FriendshipView.fromJson,
      path: 'friendshipView',
    );
  }

  /// C-023 `GET /friend-groups`.
  Future<List<FriendGroupView>> listFriendGroups() async {
    final _CoreExchange exchange = await _send(
      method: CoreHttpMethod.get,
      path: '/friend-groups',
      authenticated: true,
      contractId: 'C-023',
    );
    return _decodeItems<FriendGroupView>(
      exchange,
      expectedStatuses: const <int>{200},
      contractId: 'C-023',
      parse: FriendGroupView.fromJson,
    );
  }

  /// C-023 `POST /friend-groups`.
  Future<FriendGroupView> createFriendGroup(
    FriendGroupCreateRequest request,
  ) async {
    final _CoreExchange exchange = await _send(
      method: CoreHttpMethod.post,
      path: '/friend-groups',
      body: request.toJson(),
      authenticated: true,
      contractId: 'C-023',
    );
    return _decodeModel<FriendGroupView>(
      exchange,
      expectedStatuses: const <int>{201},
      contractId: 'C-023',
      parse: FriendGroupView.fromJson,
      path: 'friendGroupView',
    );
  }

  /// C-024 `PATCH /friend-groups/{friendGroupId}`.
  Future<FriendGroupView> updateFriendGroup(
    String friendGroupId,
    FriendGroupUpdateRequest request,
  ) async {
    final String id = _pathSegment(
      friendGroupId,
      contractId: 'C-024',
      field: 'friendGroupId',
    );
    final _CoreExchange exchange = await _send(
      method: CoreHttpMethod.patch,
      path: '/friend-groups/$id',
      body: request.toJson(),
      authenticated: true,
      contractId: 'C-024',
    );
    return _decodeModel<FriendGroupView>(
      exchange,
      expectedStatuses: const <int>{200},
      contractId: 'C-024',
      parse: FriendGroupView.fromJson,
      path: 'friendGroupView',
    );
  }

  /// C-024 `DELETE /friend-groups/{friendGroupId}`.
  Future<void> deleteFriendGroup(String friendGroupId) async {
    final String id = _pathSegment(
      friendGroupId,
      contractId: 'C-024',
      field: 'friendGroupId',
    );
    final _CoreExchange exchange = await _send(
      method: CoreHttpMethod.delete,
      path: '/friend-groups/$id',
      authenticated: true,
      contractId: 'C-024',
    );
    _expectNoContent(exchange, expectedStatus: 204, contractId: 'C-024');
  }

  // ---------------------------------------------------------------------------
  // C-025 through C-027: Owner sessions, messages, search, and turns
  // ---------------------------------------------------------------------------

  /// C-025 `GET /owner-sessions`.
  Future<List<OwnerSession>> listOwnerSessions() async {
    final _CoreExchange exchange = await _send(
      method: CoreHttpMethod.get,
      path: '/owner-sessions',
      authenticated: true,
      contractId: 'C-025',
    );
    return _decodeItems<OwnerSession>(
      exchange,
      expectedStatuses: const <int>{200},
      contractId: 'C-025',
      parse: OwnerSession.fromJson,
    );
  }

  /// C-025 `POST /owner-sessions`.
  Future<OwnerSession> createOwnerSession(
    OwnerSessionCreateRequest request,
  ) async {
    final Map<String, Object?> body = request.toJson();
    final _CoreExchange exchange = await _send(
      method: CoreHttpMethod.post,
      path: '/owner-sessions',
      body: body.isEmpty ? null : body,
      authenticated: true,
      contractId: 'C-025',
    );
    return _decodeModel<OwnerSession>(
      exchange,
      expectedStatuses: const <int>{201},
      contractId: 'C-025',
      parse: OwnerSession.fromJson,
      path: 'ownerSession',
    );
  }

  /// C-026 `GET /owner-sessions/{ownerSessionId}`.
  Future<OwnerSession> getOwnerSession(String ownerSessionId) async {
    final String id = _pathSegment(
      ownerSessionId,
      contractId: 'C-026',
      field: 'ownerSessionId',
    );
    final _CoreExchange exchange = await _send(
      method: CoreHttpMethod.get,
      path: '/owner-sessions/$id',
      authenticated: true,
      contractId: 'C-026',
    );
    return _decodeModel<OwnerSession>(
      exchange,
      expectedStatuses: const <int>{200},
      contractId: 'C-026',
      parse: OwnerSession.fromJson,
      path: 'ownerSession',
    );
  }

  /// C-026 `PATCH /owner-sessions/{ownerSessionId}`.
  Future<OwnerSession> renameOwnerSession(
    String ownerSessionId,
    OwnerSessionRenameRequest request,
  ) async {
    final String id = _pathSegment(
      ownerSessionId,
      contractId: 'C-026',
      field: 'ownerSessionId',
    );
    final _CoreExchange exchange = await _send(
      method: CoreHttpMethod.patch,
      path: '/owner-sessions/$id',
      body: request.toJson(),
      authenticated: true,
      contractId: 'C-026',
    );
    return _decodeModel<OwnerSession>(
      exchange,
      expectedStatuses: const <int>{200},
      contractId: 'C-026',
      parse: OwnerSession.fromJson,
      path: 'ownerSession',
    );
  }

  /// C-026 `DELETE /owner-sessions/{ownerSessionId}`. The server returns the
  /// soft-deleted OwnerSession with status deleted and deletedAt set.
  Future<OwnerSession> deleteOwnerSession(String ownerSessionId) async {
    final String id = _pathSegment(
      ownerSessionId,
      contractId: 'C-026',
      field: 'ownerSessionId',
    );
    final _CoreExchange exchange = await _send(
      method: CoreHttpMethod.delete,
      path: '/owner-sessions/$id',
      authenticated: true,
      contractId: 'C-026',
    );
    return _decodeModel<OwnerSession>(
      exchange,
      expectedStatuses: const <int>{200},
      contractId: 'C-026',
      parse: OwnerSession.fromJson,
      path: 'ownerSession',
    );
  }

  /// C-027 `GET /owner-sessions/{ownerSessionId}/messages`. When [q] is
  /// supplied the server searches this session only; the client rejects any
  /// response message from another session.
  Future<SessionMessagePage> listOwnerSessionMessages(
    String ownerSessionId, {
    String? q,
    String? cursor,
    int? limit,
  }) async {
    final String id = _pathSegment(
      ownerSessionId,
      contractId: 'C-027',
      field: 'ownerSessionId',
    );
    if (limit != null && limit < 1) {
      failContract('C-027', 'limit', 'Must be at least 1.');
    }
    final _CoreExchange exchange = await _send(
      method: CoreHttpMethod.get,
      path: '/owner-sessions/$id/messages',
      query: <String, String?>{
        'q': q,
        'cursor': cursor,
        'limit': limit?.toString(),
      },
      authenticated: true,
      contractId: 'C-027',
    );
    final SessionMessagePage page = _decodeModel<SessionMessagePage>(
      exchange,
      expectedStatuses: const <int>{200},
      contractId: 'C-027',
      parse: SessionMessagePage.fromJson,
      path: 'sessionMessagePage',
    );
    _assertMessagesFromSession(
      page.items,
      ownerSessionId: ownerSessionId,
      correlationId: exchange.correlationId,
      statusCode: exchange.response.statusCode,
    );
    return page;
  }

  /// C-027 `POST /owner-sessions/{ownerSessionId}/messages`.
  Future<SessionTurnResult> submitOwnerSessionMessage(
    String ownerSessionId,
    OwnerSessionMessageRequest request,
  ) async {
    final String id = _pathSegment(
      ownerSessionId,
      contractId: 'C-027',
      field: 'ownerSessionId',
    );
    final _CoreExchange exchange = await _send(
      method: CoreHttpMethod.post,
      path: '/owner-sessions/$id/messages',
      body: request.toJson(),
      authenticated: true,
      contractId: 'C-027',
    );
    final SessionTurnResult result = _decodeModel<SessionTurnResult>(
      exchange,
      expectedStatuses: const <int>{201},
      contractId: 'C-027',
      parse: SessionTurnResult.fromJson,
      path: 'sessionTurnResult',
    );
    final List<SessionMessage> returned = <SessionMessage>[
      result.ownerMessage,
      if (result.agentMessage != null) result.agentMessage!,
      ...?result.searchResults,
    ];
    _assertMessagesFromSession(
      returned,
      ownerSessionId: ownerSessionId,
      correlationId: exchange.correlationId,
      statusCode: exchange.response.statusCode,
    );
    return result;
  }

  void _assertMessagesFromSession(
    Iterable<SessionMessage> messages, {
    required String ownerSessionId,
    required String correlationId,
    required int statusCode,
  }) {
    for (final SessionMessage message in messages) {
      if (message.ownerSessionId != ownerSessionId) {
        throw CoreProtocolException(
          contractId: 'C-027',
          message:
              'Response contains a message that does not belong to the '
              'requested owner session.',
          correlationId: correlationId,
          statusCode: statusCode,
        );
      }
    }
  }

  // ---------------------------------------------------------------------------
  // C-035 through C-038: Policy rules, conflict validation, response design
  // ---------------------------------------------------------------------------

  /// C-035 `GET /policy-rules`.
  Future<List<PolicyRule>> listPolicyRules() async {
    final _CoreExchange exchange = await _send(
      method: CoreHttpMethod.get,
      path: '/policy-rules',
      authenticated: true,
      contractId: 'C-035',
    );
    return _decodeItems<PolicyRule>(
      exchange,
      expectedStatuses: const <int>{200},
      contractId: 'C-035',
      parse: PolicyRule.fromJson,
    );
  }

  /// C-035 `POST /policy-rules`.
  Future<PolicyRule> createPolicyRule(PolicyRuleCreateRequest request) async {
    final _CoreExchange exchange = await _send(
      method: CoreHttpMethod.post,
      path: '/policy-rules',
      body: request.toJson(),
      authenticated: true,
      contractId: 'C-035',
    );
    return _decodeModel<PolicyRule>(
      exchange,
      expectedStatuses: const <int>{201},
      contractId: 'C-035',
      parse: PolicyRule.fromJson,
      path: 'policyRule',
    );
  }

  /// C-036 `POST /policy-rules/validation`.
  Future<PolicyRuleValidationResult> validatePolicyRule(
    PolicyRuleValidationRequest request,
  ) async {
    final _CoreExchange exchange = await _send(
      method: CoreHttpMethod.post,
      path: '/policy-rules/validation',
      body: request.toJson(),
      authenticated: true,
      contractId: 'C-036',
    );
    return _decodeModel<PolicyRuleValidationResult>(
      exchange,
      expectedStatuses: const <int>{200},
      contractId: 'C-036',
      parse: PolicyRuleValidationResult.fromJson,
      path: 'policyRuleValidation',
    );
  }

  /// C-037 `PATCH /policy-rules/{policyRuleId}`.
  Future<PolicyRule> updatePolicyRule(
    String policyRuleId,
    PolicyRuleUpdateRequest request,
  ) async {
    final String id = _pathSegment(
      policyRuleId,
      contractId: 'C-037',
      field: 'policyRuleId',
    );
    final _CoreExchange exchange = await _send(
      method: CoreHttpMethod.patch,
      path: '/policy-rules/$id',
      body: request.toJson(),
      authenticated: true,
      contractId: 'C-037',
    );
    return _decodeModel<PolicyRule>(
      exchange,
      expectedStatuses: const <int>{200},
      contractId: 'C-037',
      parse: PolicyRule.fromJson,
      path: 'policyRule',
    );
  }

  /// C-037 `DELETE /policy-rules/{policyRuleId}`.
  Future<void> deletePolicyRule(String policyRuleId) async {
    final String id = _pathSegment(
      policyRuleId,
      contractId: 'C-037',
      field: 'policyRuleId',
    );
    final _CoreExchange exchange = await _send(
      method: CoreHttpMethod.delete,
      path: '/policy-rules/$id',
      authenticated: true,
      contractId: 'C-037',
    );
    _expectNoContent(exchange, expectedStatus: 204, contractId: 'C-037');
  }

  /// C-038 `GET /response-design`.
  Future<ResponseDesign> getResponseDesign() async {
    final _CoreExchange exchange = await _send(
      method: CoreHttpMethod.get,
      path: '/response-design',
      authenticated: true,
      contractId: 'C-038',
    );
    return _decodeModel<ResponseDesign>(
      exchange,
      expectedStatuses: const <int>{200},
      contractId: 'C-038',
      parse: ResponseDesign.fromJson,
      path: 'responseDesign',
    );
  }

  /// C-038 `PUT /response-design`.
  Future<ResponseDesign> updateResponseDesign(
    ResponseDesignUpdateRequest request,
  ) async {
    final _CoreExchange exchange = await _send(
      method: CoreHttpMethod.put,
      path: '/response-design',
      body: request.toJson(),
      authenticated: true,
      contractId: 'C-038',
    );
    return _decodeModel<ResponseDesign>(
      exchange,
      expectedStatuses: const <int>{200},
      contractId: 'C-038',
      parse: ResponseDesign.fromJson,
      path: 'responseDesign',
    );
  }

  // ---------------------------------------------------------------------------
  // C-043 and C-044: Confirmed memory
  // ---------------------------------------------------------------------------

  /// C-043 `GET /memories`. Omitting [status] defaults to active details.
  Future<List<ConfirmedMemory>> listMemories({
    ConfirmedMemoryStatus? status,
  }) async {
    final _CoreExchange exchange = await _send(
      method: CoreHttpMethod.get,
      path: '/memories',
      query: <String, String?>{'status': status?.wire},
      authenticated: true,
      contractId: 'C-043',
    );
    return _decodeItems<ConfirmedMemory>(
      exchange,
      expectedStatuses: const <int>{200},
      contractId: 'C-043',
      parse: ConfirmedMemory.fromJson,
    );
  }

  /// C-043 `POST /memories`.
  Future<ConfirmedMemory> createMemory(
    ConfirmedMemoryCreateRequest request,
  ) async {
    final _CoreExchange exchange = await _send(
      method: CoreHttpMethod.post,
      path: '/memories',
      body: request.toJson(),
      authenticated: true,
      contractId: 'C-043',
    );
    return _decodeModel<ConfirmedMemory>(
      exchange,
      expectedStatuses: const <int>{201},
      contractId: 'C-043',
      parse: ConfirmedMemory.fromJson,
      path: 'confirmedMemory',
    );
  }

  /// C-044 `PATCH /memories/{memoryId}`.
  Future<ConfirmedMemory> updateMemory(
    String memoryId,
    ConfirmedMemoryUpdateRequest request,
  ) async {
    final String id = _pathSegment(
      memoryId,
      contractId: 'C-044',
      field: 'memoryId',
    );
    final _CoreExchange exchange = await _send(
      method: CoreHttpMethod.patch,
      path: '/memories/$id',
      body: request.toJson(),
      authenticated: true,
      contractId: 'C-044',
    );
    return _decodeModel<ConfirmedMemory>(
      exchange,
      expectedStatuses: const <int>{200},
      contractId: 'C-044',
      parse: ConfirmedMemory.fromJson,
      path: 'confirmedMemory',
    );
  }

  /// C-044 `DELETE /memories/{memoryId}`. The server returns the deleted
  /// ConfirmedMemory with status deleted and deletedAt set.
  Future<ConfirmedMemory> deleteMemory(String memoryId) async {
    final String id = _pathSegment(
      memoryId,
      contractId: 'C-044',
      field: 'memoryId',
    );
    final _CoreExchange exchange = await _send(
      method: CoreHttpMethod.delete,
      path: '/memories/$id',
      authenticated: true,
      contractId: 'C-044',
    );
    return _decodeModel<ConfirmedMemory>(
      exchange,
      expectedStatuses: const <int>{200},
      contractId: 'C-044',
      parse: ConfirmedMemory.fromJson,
      path: 'confirmedMemory',
    );
  }

  // ---------------------------------------------------------------------------
  // C-045 and C-046: Approval requests and owner decisions
  // ---------------------------------------------------------------------------

  /// C-045 `GET /approvals`.
  Future<ApprovalRequestPage> listApprovals({
    ApprovalRequestStatus? status,
  }) async {
    final _CoreExchange exchange = await _send(
      method: CoreHttpMethod.get,
      path: '/approvals',
      query: <String, String?>{'status': status?.wire},
      authenticated: true,
      contractId: 'C-045',
    );
    return _decodeModel<ApprovalRequestPage>(
      exchange,
      expectedStatuses: const <int>{200},
      contractId: 'C-045',
      parse: ApprovalRequestPage.fromJson,
      path: 'approvalRequestPage',
    );
  }

  /// C-046 `GET /approvals/{approvalRequestId}`.
  Future<ApprovalRequestView> getApproval(String approvalRequestId) async {
    final String id = _pathSegment(
      approvalRequestId,
      contractId: 'C-046',
      field: 'approvalRequestId',
    );
    final _CoreExchange exchange = await _send(
      method: CoreHttpMethod.get,
      path: '/approvals/$id',
      authenticated: true,
      contractId: 'C-046',
    );
    return _decodeModel<ApprovalRequestView>(
      exchange,
      expectedStatuses: const <int>{200},
      contractId: 'C-046',
      parse: ApprovalRequestView.fromJson,
      path: 'approvalRequestView',
    );
  }

  /// C-046 `PATCH /approvals/{approvalRequestId}`.
  Future<ApprovalDecisionResult> decideApproval(
    String approvalRequestId,
    ApprovalDecisionRequest request,
  ) async {
    final String id = _pathSegment(
      approvalRequestId,
      contractId: 'C-046',
      field: 'approvalRequestId',
    );
    final _CoreExchange exchange = await _send(
      method: CoreHttpMethod.patch,
      path: '/approvals/$id',
      body: request.toJson(),
      authenticated: true,
      contractId: 'C-046',
    );
    return _decodeModel<ApprovalDecisionResult>(
      exchange,
      expectedStatuses: const <int>{200},
      contractId: 'C-046',
      parse: ApprovalDecisionResult.fromJson,
      path: 'approvalDecisionResult',
    );
  }

  // ---------------------------------------------------------------------------
  // C-050 through C-054: Notifications, devices, safety reports
  // ---------------------------------------------------------------------------

  /// C-050 `GET /notifications`.
  Future<NotificationPage> listNotifications({
    NotificationFilter filter = NotificationFilter.all,
    String? cursor,
    int? limit,
  }) async {
    if (limit != null && limit < 1) {
      failContract('C-050', 'limit', 'Must be at least 1.');
    }
    final _CoreExchange exchange = await _send(
      method: CoreHttpMethod.get,
      path: '/notifications',
      query: <String, String?>{
        'filter': filter.wire,
        'cursor': cursor,
        'limit': limit?.toString(),
      },
      authenticated: true,
      contractId: 'C-050',
    );
    return _decodeModel<NotificationPage>(
      exchange,
      expectedStatuses: const <int>{200},
      contractId: 'C-050',
      parse: NotificationPage.fromJson,
      path: 'notificationPage',
    );
  }

  /// C-050 `PUT /notifications`.
  Future<void> markAllNotificationsRead() async {
    final _CoreExchange exchange = await _send(
      method: CoreHttpMethod.put,
      path: '/notifications',
      authenticated: true,
      contractId: 'C-050',
    );
    _expectNoContent(exchange, expectedStatus: 204, contractId: 'C-050');
  }

  /// C-051 `PUT /notifications/{notificationId}/read`.
  Future<Notification> markNotificationRead(String notificationId) async {
    final String id = _pathSegment(
      notificationId,
      contractId: 'C-051',
      field: 'notificationId',
    );
    final _CoreExchange exchange = await _send(
      method: CoreHttpMethod.put,
      path: '/notifications/$id/read',
      authenticated: true,
      contractId: 'C-051',
    );
    return _decodeModel<Notification>(
      exchange,
      expectedStatuses: const <int>{200},
      contractId: 'C-051',
      parse: Notification.fromJson,
      path: 'notification',
    );
  }

  /// C-052 `POST /devices`.
  Future<DeviceRegistrationView> registerDevice(
    DeviceRegistrationRequest request,
  ) async {
    final _CoreExchange exchange = await _send(
      method: CoreHttpMethod.post,
      path: '/devices',
      body: request.toJson(),
      authenticated: true,
      contractId: 'C-052',
    );
    return _decodeModel<DeviceRegistrationView>(
      exchange,
      expectedStatuses: const <int>{201},
      contractId: 'C-052',
      parse: DeviceRegistrationView.fromJson,
      path: 'deviceRegistration',
    );
  }

  /// C-053 `DELETE /devices/{deviceRegistrationId}`.
  Future<void> revokeDevice(String deviceRegistrationId) async {
    final String id = _pathSegment(
      deviceRegistrationId,
      contractId: 'C-053',
      field: 'deviceRegistrationId',
    );
    final _CoreExchange exchange = await _send(
      method: CoreHttpMethod.delete,
      path: '/devices/$id',
      authenticated: true,
      contractId: 'C-053',
    );
    _expectNoContent(exchange, expectedStatus: 204, contractId: 'C-053');
  }

  /// C-054 `GET /safety-reports`.
  Future<List<SafetyReport>> listSafetyReports() async {
    final _CoreExchange exchange = await _send(
      method: CoreHttpMethod.get,
      path: '/safety-reports',
      authenticated: true,
      contractId: 'C-054',
    );
    return _decodeItems<SafetyReport>(
      exchange,
      expectedStatuses: const <int>{200},
      contractId: 'C-054',
      parse: SafetyReport.fromJson,
    );
  }

  /// C-054 `POST /safety-reports`.
  Future<SafetyReport> createSafetyReport(SafetyReportRequest request) async {
    final _CoreExchange exchange = await _send(
      method: CoreHttpMethod.post,
      path: '/safety-reports',
      body: request.toJson(),
      authenticated: true,
      contractId: 'C-054',
    );
    return _decodeModel<SafetyReport>(
      exchange,
      expectedStatuses: const <int>{201},
      contractId: 'C-054',
      parse: SafetyReport.fromJson,
      path: 'safetyReport',
    );
  }
}
