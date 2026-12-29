/// Domain models and request payloads for the Phase 1 Auth and Legal
/// contracts: C-002 sign-up, C-003 sign-in, C-004 continuation, C-005
/// recovery, C-006 session rotation/sign-out, C-007 legal documents, and
/// C-008 owner legal acceptances.
library;

import 'contract_enums.dart';
import 'contract_validation.dart';

/// Mobile projection of Account from `docs/Envoy/schema.md`.
///
/// Cited by C-002, C-003, C-009, and C-011. `externalSubjectId` is omitted by
/// the contract so an Authentication Service subject never enters the app.
class AccountView {
  const AccountView({
    required this.id,
    required this.email,
    required this.displayName,
    required this.status,
    required this.locale,
    required this.createdAt,
    required this.updatedAt,
    this.pendingEmail,
    this.emailVerifiedAt,
    this.ageConfirmedAt,
    this.onboardingCompletedAt,
    this.mfaEnabled,
    this.credentialUpdatedAt,
    this.spendLimitMinor,
    this.spendCurrency,
  });

  factory AccountView.fromJson(
    Object? json, {
    String path = 'account',
    String? contractId,
  }) {
    final String cid = contractId ?? 'C-011';
    final ContractReader reader = ContractReader(
      json,
      contractId: cid,
      path: path,
      allowedKeys: _keys,
    );
    final String email = reader.requiredString(
      'email',
      pattern: contractEmailPattern,
      patternMessage: 'Must be an email address.',
    );
    final String? pendingEmail = reader.optionalString(
      'pendingEmail',
      pattern: contractEmailPattern,
      patternMessage: 'Must be an email address.',
    );
    final int? spendLimitMinor = reader.optionalInt(
      'spendLimitMinor',
      minimum: 0,
    );
    final String? spendCurrency = reader.optionalString(
      'spendCurrency',
      pattern: _currencyPattern,
      patternMessage: 'Must be a three-letter uppercase currency code.',
    );
    if ((spendLimitMinor == null) != (spendCurrency == null)) {
      failContract(
        cid,
        '$path.spendCurrency',
        'Must be present exactly when spendLimitMinor is present.',
      );
    }
    return AccountView(
      id: reader.requiredString('id'),
      email: email,
      pendingEmail: pendingEmail,
      emailVerifiedAt: reader.optionalDateTime('emailVerifiedAt'),
      ageConfirmedAt: reader.optionalDateTime('ageConfirmedAt'),
      onboardingCompletedAt: reader.optionalDateTime('onboardingCompletedAt'),
      mfaEnabled: reader.optionalBoolean('mfaEnabled'),
      credentialUpdatedAt: reader.optionalDateTime('credentialUpdatedAt'),
      displayName: reader.requiredString('displayName', maxLength: 100),
      status: reader.requiredEnum('status', AccountStatus.byWire),
      locale: reader.requiredString('locale', maxLength: 20),
      spendLimitMinor: spendLimitMinor,
      spendCurrency: spendCurrency,
      createdAt: reader.requiredDateTime('createdAt'),
      updatedAt: reader.requiredDateTime('updatedAt'),
    );
  }

  static const Set<String> _keys = <String>{
    'id',
    'email',
    'pendingEmail',
    'emailVerifiedAt',
    'ageConfirmedAt',
    'onboardingCompletedAt',
    'mfaEnabled',
    'credentialUpdatedAt',
    'displayName',
    'status',
    'locale',
    'spendLimitMinor',
    'spendCurrency',
    'createdAt',
    'updatedAt',
  };

  final String id;
  final String email;
  final String? pendingEmail;
  final DateTime? emailVerifiedAt;
  final DateTime? ageConfirmedAt;
  final DateTime? onboardingCompletedAt;
  final bool? mfaEnabled;
  final DateTime? credentialUpdatedAt;
  final String displayName;
  final AccountStatus status;
  final String locale;
  final int? spendLimitMinor;
  final String? spendCurrency;
  final DateTime createdAt;
  final DateTime updatedAt;

  Map<String, Object?> toJson() {
    return withOptionalFields(<String, Object?>{
      'id': id,
      'email': email,
      'pendingEmail': pendingEmail,
      'emailVerifiedAt': emailVerifiedAt == null
          ? null
          : formatContractDateTime(emailVerifiedAt!),
      'ageConfirmedAt': ageConfirmedAt == null
          ? null
          : formatContractDateTime(ageConfirmedAt!),
      'onboardingCompletedAt': onboardingCompletedAt == null
          ? null
          : formatContractDateTime(onboardingCompletedAt!),
      'mfaEnabled': mfaEnabled,
      'credentialUpdatedAt': credentialUpdatedAt == null
          ? null
          : formatContractDateTime(credentialUpdatedAt!),
      'displayName': displayName,
      'status': status.wire,
      'locale': locale,
      'spendLimitMinor': spendLimitMinor,
      'spendCurrency': spendCurrency,
      'createdAt': formatContractDateTime(createdAt),
      'updatedAt': formatContractDateTime(updatedAt),
    });
  }
}

/// Transport-only counterparty projection joining Account id and display name
/// (C-019, C-020, C-021, C-022, C-023, C-024).
class AccountSummary {
  const AccountSummary({required this.id, required this.displayName});

  factory AccountSummary.fromJson(
    Object? json, {
    String path = 'accountSummary',
    String? contractId,
  }) {
    final ContractReader reader = ContractReader(
      json,
      contractId: contractId ?? 'C-019',
      path: path,
      allowedKeys: const <String>{'id', 'displayName'},
    );
    return AccountSummary(
      id: reader.requiredString('id'),
      displayName: reader.requiredString('displayName', maxLength: 100),
    );
  }

  final String id;
  final String displayName;

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'displayName': displayName,
  };
}

/// The one persistent personal agent belonging to an Account
/// (`docs/Envoy/schema.md` PersonalAgent; C-002, C-003, C-010).
class PersonalAgent {
  const PersonalAgent({
    required this.id,
    required this.accountId,
    required this.status,
    required this.createdAt,
    required this.updatedAt,
  });

  factory PersonalAgent.fromJson(
    Object? json, {
    String path = 'personalAgent',
    String? contractId,
  }) {
    final ContractReader reader = ContractReader(
      json,
      contractId: contractId ?? 'C-010',
      path: path,
      allowedKeys: _keys,
    );
    return PersonalAgent(
      id: reader.requiredString('id'),
      accountId: reader.requiredString('accountId'),
      status: reader.requiredEnum('status', PersonalAgentStatus.byWire),
      createdAt: reader.requiredDateTime('createdAt'),
      updatedAt: reader.requiredDateTime('updatedAt'),
    );
  }

  static const Set<String> _keys = <String>{
    'id',
    'accountId',
    'status',
    'createdAt',
    'updatedAt',
  };

  final String id;
  final String accountId;
  final PersonalAgentStatus status;
  final DateTime createdAt;
  final DateTime updatedAt;

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'accountId': accountId,
    'status': status.wire,
    'createdAt': formatContractDateTime(createdAt),
    'updatedAt': formatContractDateTime(updatedAt),
  };
}

/// One signed-in owner session on a device
/// (`docs/Envoy/schema.md` AccountSession; C-002, C-003, C-006, C-014, C-015).
class AccountSession {
  const AccountSession({
    required this.id,
    required this.accountId,
    required this.deviceLabel,
    required this.platform,
    required this.lastActiveAt,
    required this.status,
    required this.createdAt,
    required this.updatedAt,
    this.revokedAt,
  });

  factory AccountSession.fromJson(
    Object? json, {
    String path = 'session',
    String? contractId,
  }) {
    final ContractReader reader = ContractReader(
      json,
      contractId: contractId ?? 'C-006',
      path: path,
      allowedKeys: _keys,
    );
    return AccountSession(
      id: reader.requiredString('id'),
      accountId: reader.requiredString('accountId'),
      deviceLabel: reader.requiredString('deviceLabel', maxLength: 100),
      platform: reader.requiredEnum('platform', Platform.byWire),
      lastActiveAt: reader.requiredDateTime('lastActiveAt'),
      status: reader.requiredEnum('status', AccountSessionStatus.byWire),
      revokedAt: reader.optionalDateTime('revokedAt'),
      createdAt: reader.requiredDateTime('createdAt'),
      updatedAt: reader.requiredDateTime('updatedAt'),
    );
  }

  static const Set<String> _keys = <String>{
    'id',
    'accountId',
    'deviceLabel',
    'platform',
    'lastActiveAt',
    'status',
    'revokedAt',
    'createdAt',
    'updatedAt',
  };

  final String id;
  final String accountId;
  final String deviceLabel;
  final Platform platform;
  final DateTime lastActiveAt;
  final AccountSessionStatus status;
  final DateTime? revokedAt;
  final DateTime createdAt;
  final DateTime updatedAt;

  Map<String, Object?> toJson() {
    return withOptionalFields(<String, Object?>{
      'id': id,
      'accountId': accountId,
      'deviceLabel': deviceLabel,
      'platform': platform.wire,
      'lastActiveAt': formatContractDateTime(lastActiveAt),
      'status': status.wire,
      'revokedAt': revokedAt == null
          ? null
          : formatContractDateTime(revokedAt!),
      'createdAt': formatContractDateTime(createdAt),
      'updatedAt': formatContractDateTime(updatedAt),
    });
  }
}

/// One published version of a legal document (`docs/Envoy/schema.md`
/// LegalDocument; C-003, C-004, C-007, C-008).
class LegalDocument {
  const LegalDocument({
    required this.id,
    required this.documentType,
    required this.version,
    required this.title,
    required this.bodyText,
    required this.effectiveAt,
    required this.createdAt,
    required this.updatedAt,
  });

  factory LegalDocument.fromJson(
    Object? json, {
    String path = 'legalDocument',
    String? contractId,
  }) {
    final ContractReader reader = ContractReader(
      json,
      contractId: contractId ?? 'C-007',
      path: path,
      allowedKeys: _keys,
    );
    return LegalDocument(
      id: reader.requiredString('id'),
      documentType: reader.requiredEnum(
        'documentType',
        LegalDocumentType.byWire,
      ),
      version: reader.requiredString('version', maxLength: 50),
      title: reader.requiredString('title', maxLength: 200),
      bodyText: reader.requiredString('bodyText', maxLength: 100000),
      effectiveAt: reader.requiredDateTime('effectiveAt'),
      createdAt: reader.requiredDateTime('createdAt'),
      updatedAt: reader.requiredDateTime('updatedAt'),
    );
  }

  static const Set<String> _keys = <String>{
    'id',
    'documentType',
    'version',
    'title',
    'bodyText',
    'effectiveAt',
    'createdAt',
    'updatedAt',
  };

  final String id;
  final LegalDocumentType documentType;
  final String version;
  final String title;
  final String bodyText;
  final DateTime effectiveAt;
  final DateTime createdAt;
  final DateTime updatedAt;

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'documentType': documentType.wire,
    'version': version,
    'title': title,
    'bodyText': bodyText,
    'effectiveAt': formatContractDateTime(effectiveAt),
    'createdAt': formatContractDateTime(createdAt),
    'updatedAt': formatContractDateTime(updatedAt),
  };
}

/// One owner acceptance of a legal document version (`docs/Envoy/schema.md`
/// LegalAcceptance; C-002, C-008).
class LegalAcceptance {
  const LegalAcceptance({
    required this.id,
    required this.accountId,
    required this.documentType,
    required this.documentVersion,
    required this.acceptedAt,
    required this.createdAt,
  });

  factory LegalAcceptance.fromJson(
    Object? json, {
    String path = 'legalAcceptance',
    String? contractId,
  }) {
    final ContractReader reader = ContractReader(
      json,
      contractId: contractId ?? 'C-008',
      path: path,
      allowedKeys: _keys,
    );
    return LegalAcceptance(
      id: reader.requiredString('id'),
      accountId: reader.requiredString('accountId'),
      documentType: reader.requiredEnum(
        'documentType',
        LegalDocumentType.byWire,
      ),
      documentVersion: reader.requiredString('documentVersion', maxLength: 50),
      acceptedAt: reader.requiredDateTime('acceptedAt'),
      createdAt: reader.requiredDateTime('createdAt'),
    );
  }

  static const Set<String> _keys = <String>{
    'id',
    'accountId',
    'documentType',
    'documentVersion',
    'acceptedAt',
    'createdAt',
  };

  final String id;
  final String accountId;
  final LegalDocumentType documentType;
  final String documentVersion;
  final DateTime acceptedAt;
  final DateTime createdAt;

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'accountId': accountId,
    'documentType': documentType.wire,
    'documentVersion': documentVersion,
    'acceptedAt': formatContractDateTime(acceptedAt),
    'createdAt': formatContractDateTime(createdAt),
  };
}

/// Owner legal acceptance status for one required document type
/// (transport-only read model in C-008).
class LegalAcceptanceStatus {
  const LegalAcceptanceStatus({
    required this.currentDocument,
    required this.requiresAcceptance,
    this.accepted,
  });

  factory LegalAcceptanceStatus.fromJson(
    Object? json, {
    String path = 'legalAcceptanceStatus',
    String? contractId,
  }) {
    final ContractReader reader = ContractReader(
      json,
      contractId: contractId ?? 'C-008',
      path: path,
      allowedKeys: const <String>{
        'accepted',
        'currentDocument',
        'requiresAcceptance',
      },
    );
    return LegalAcceptanceStatus(
      accepted: reader.optionalObject('accepted', LegalAcceptance.fromJson),
      currentDocument: reader.requiredObject(
        'currentDocument',
        LegalDocument.fromJson,
      ),
      requiresAcceptance: reader.requiredBoolean('requiresAcceptance'),
    );
  }

  final LegalAcceptance? accepted;
  final LegalDocument currentDocument;
  final bool requiresAcceptance;

  Map<String, Object?> toJson() => withOptionalFields(<String, Object?>{
    'accepted': accepted?.toJson(),
    'currentDocument': currentDocument.toJson(),
    'requiresAcceptance': requiresAcceptance,
  });
}

/// Transport-only envelope returned after account creation with Core Service
/// session credentials (C-002). `personalAgent` is absent while provisioning
/// is pending.
class SignUpResult {
  const SignUpResult({
    required this.account,
    required this.legalAcceptances,
    required this.accessToken,
    required this.refreshToken,
    required this.expiresAt,
    required this.session,
    this.personalAgent,
  });

  factory SignUpResult.fromJson(
    Object? json, {
    String path = 'signUpResult',
    String? contractId,
  }) {
    final ContractReader reader = ContractReader(
      json,
      contractId: contractId ?? 'C-002',
      path: path,
      allowedKeys: _keys,
    );
    return SignUpResult(
      account: reader.requiredObject('account', AccountView.fromJson),
      personalAgent: reader.optionalObject(
        'personalAgent',
        PersonalAgent.fromJson,
      ),
      legalAcceptances: reader.requiredList(
        'legalAcceptances',
        LegalAcceptance.fromJson,
      ),
      accessToken: reader.requiredString('accessToken'),
      refreshToken: reader.requiredString('refreshToken'),
      expiresAt: reader.requiredDateTime('expiresAt'),
      session: reader.requiredObject('session', AccountSession.fromJson),
    );
  }

  static const Set<String> _keys = <String>{
    'account',
    'personalAgent',
    'legalAcceptances',
    'accessToken',
    'refreshToken',
    'expiresAt',
    'session',
  };

  final AccountView account;
  final PersonalAgent? personalAgent;
  final List<LegalAcceptance> legalAcceptances;
  final String accessToken;
  final String refreshToken;
  final DateTime expiresAt;
  final AccountSession session;

  Map<String, Object?> toJson() => withOptionalFields(<String, Object?>{
    'account': account.toJson(),
    'personalAgent': personalAgent?.toJson(),
    'legalAcceptances': legalAcceptances
        .map((LegalAcceptance value) => value.toJson())
        .toList(growable: false),
    'accessToken': accessToken,
    'refreshToken': refreshToken,
    'expiresAt': formatContractDateTime(expiresAt),
    'session': session.toJson(),
  });
}

/// Transport-only sign-in step outcome from C-003 and C-004.
class SignInResult {
  const SignInResult({
    required this.status,
    this.accessToken,
    this.refreshToken,
    this.expiresAt,
    this.session,
    this.account,
    this.personalAgent,
    this.mfaChallengeId,
    this.pendingLegalDocuments,
    this.reacceptanceToken,
    this.reactivationToken,
  });

  factory SignInResult.fromJson(
    Object? json, {
    String path = 'signInResult',
    String? contractId,
  }) {
    final String cid = contractId ?? 'C-003';
    final ContractReader reader = ContractReader(
      json,
      contractId: cid,
      path: path,
      allowedKeys: _keys,
    );
    final SignInStatus status = reader.requiredEnum(
      'status',
      SignInStatus.byWire,
    );
    final SignInResult result = SignInResult(
      status: status,
      accessToken: reader.optionalString('accessToken'),
      refreshToken: reader.optionalString('refreshToken'),
      expiresAt: reader.optionalDateTime('expiresAt'),
      session: reader.optionalObject('session', AccountSession.fromJson),
      account: reader.optionalObject('account', AccountView.fromJson),
      personalAgent: reader.optionalObject(
        'personalAgent',
        PersonalAgent.fromJson,
      ),
      mfaChallengeId: reader.optionalString('mfaChallengeId'),
      pendingLegalDocuments: reader.optionalList(
        'pendingLegalDocuments',
        LegalDocument.fromJson,
      ),
      reacceptanceToken: reader.optionalString('reacceptanceToken'),
      reactivationToken: reader.optionalString('reactivationToken'),
    );
    switch (status) {
      case SignInStatus.signedIn:
        if (result.accessToken == null ||
            result.refreshToken == null ||
            result.expiresAt == null ||
            result.session == null ||
            result.account == null) {
          failContract(
            cid,
            '$path.accessToken',
            'Signed-in result requires accessToken, refreshToken, expiresAt, '
                'session, and account.',
          );
        }
      case SignInStatus.mfaRequired:
        if (result.mfaChallengeId == null) {
          failContract(
            cid,
            '$path.mfaChallengeId',
            'Required when status is mfaRequired.',
          );
        }
      case SignInStatus.legalReacceptanceRequired:
        if (result.reacceptanceToken == null ||
            result.pendingLegalDocuments == null) {
          failContract(
            cid,
            '$path.reacceptanceToken',
            'Legal re-acceptance result requires reacceptanceToken and '
                'pendingLegalDocuments.',
          );
        }
      case SignInStatus.reactivationRequired:
        if (result.reactivationToken == null) {
          failContract(
            cid,
            '$path.reactivationToken',
            'Required when status is reactivationRequired.',
          );
        }
    }
    return result;
  }

  static const Set<String> _keys = <String>{
    'status',
    'accessToken',
    'refreshToken',
    'expiresAt',
    'session',
    'account',
    'personalAgent',
    'mfaChallengeId',
    'pendingLegalDocuments',
    'reacceptanceToken',
    'reactivationToken',
  };

  final SignInStatus status;
  final String? accessToken;
  final String? refreshToken;
  final DateTime? expiresAt;
  final AccountSession? session;
  final AccountView? account;
  final PersonalAgent? personalAgent;
  final String? mfaChallengeId;
  final List<LegalDocument>? pendingLegalDocuments;
  final String? reacceptanceToken;
  final String? reactivationToken;

  Map<String, Object?> toJson() => withOptionalFields(<String, Object?>{
    'status': status.wire,
    'accessToken': accessToken,
    'refreshToken': refreshToken,
    'expiresAt': expiresAt == null ? null : formatContractDateTime(expiresAt!),
    'session': session?.toJson(),
    'account': account?.toJson(),
    'personalAgent': personalAgent?.toJson(),
    'mfaChallengeId': mfaChallengeId,
    'pendingLegalDocuments': pendingLegalDocuments
        ?.map((LegalDocument value) => value.toJson())
        .toList(growable: false),
    'reacceptanceToken': reacceptanceToken,
    'reactivationToken': reactivationToken,
  });
}

/// Transport-only envelope for rotated Core Service session credentials
/// (C-006).
class SessionCredentials {
  const SessionCredentials({
    required this.accessToken,
    required this.refreshToken,
    required this.expiresAt,
    required this.session,
  });

  factory SessionCredentials.fromJson(
    Object? json, {
    String path = 'sessionCredentials',
    String? contractId,
  }) {
    final ContractReader reader = ContractReader(
      json,
      contractId: contractId ?? 'C-006',
      path: path,
      allowedKeys: const <String>{
        'accessToken',
        'refreshToken',
        'expiresAt',
        'session',
      },
    );
    return SessionCredentials(
      accessToken: reader.requiredString('accessToken'),
      refreshToken: reader.requiredString('refreshToken'),
      expiresAt: reader.requiredDateTime('expiresAt'),
      session: reader.requiredObject('session', AccountSession.fromJson),
    );
  }

  final String accessToken;
  final String refreshToken;
  final DateTime expiresAt;
  final AccountSession session;

  Map<String, Object?> toJson() => <String, Object?>{
    'accessToken': accessToken,
    'refreshToken': refreshToken,
    'expiresAt': formatContractDateTime(expiresAt),
    'session': session.toJson(),
  };
}

/// One acceptance entry submitted with C-002.
class LegalAcceptanceSubmission {
  const LegalAcceptanceSubmission({
    required this.documentType,
    required this.documentVersion,
  });

  final LegalDocumentType documentType;
  final String documentVersion;

  Map<String, Object?> toJson() {
    if (documentVersion.isEmpty || documentVersion.length > 50) {
      failContract(
        'C-002',
        'legalAcceptances.documentVersion',
        'Must be 1 to 50 characters.',
      );
    }
    return <String, Object?>{
      'documentType': documentType.wire,
      'documentVersion': documentVersion,
    };
  }
}

/// Request body for C-002 `POST /auth/sign-up`.
class AccountSignUpRequest {
  const AccountSignUpRequest({
    required this.identityAssertion,
    required this.displayName,
    required this.locale,
    required this.ageConfirmed,
    required this.legalAcceptances,
    required this.deviceLabel,
    required this.platform,
  });

  final String identityAssertion;
  final String displayName;
  final String locale;
  final bool ageConfirmed;
  final List<LegalAcceptanceSubmission> legalAcceptances;
  final String deviceLabel;
  final Platform platform;

  Map<String, Object?> toJson() {
    if (displayName.length > 100) {
      failContract('C-002', 'displayName', 'Must be 100 characters or fewer.');
    }
    if (locale.length > 20) {
      failContract('C-002', 'locale', 'Must be 20 characters or fewer.');
    }
    if (deviceLabel.length > 100) {
      failContract('C-002', 'deviceLabel', 'Must be 100 characters or fewer.');
    }
    if (legalAcceptances.length < 3) {
      failContract(
        'C-002',
        'legalAcceptances',
        'Must contain at least 3 items.',
      );
    }
    return <String, Object?>{
      'identityAssertion': identityAssertion,
      'displayName': displayName,
      'locale': locale,
      'ageConfirmed': ageConfirmed,
      'legalAcceptances': legalAcceptances
          .map((LegalAcceptanceSubmission value) => value.toJson())
          .toList(growable: false),
      'deviceLabel': deviceLabel,
      'platform': platform.wire,
    };
  }
}

/// Request body for C-003 `POST /auth/sign-in`.
class SignInRequest {
  const SignInRequest({
    required this.identityAssertion,
    required this.deviceLabel,
    required this.platform,
  });

  final String identityAssertion;
  final String deviceLabel;
  final Platform platform;

  Map<String, Object?> toJson() {
    if (deviceLabel.length > 100) {
      failContract('C-003', 'deviceLabel', 'Must be 100 characters or fewer.');
    }
    return <String, Object?>{
      'identityAssertion': identityAssertion,
      'deviceLabel': deviceLabel,
      'platform': platform.wire,
    };
  }
}

/// Continuation step body for C-004 `POST /auth/sign-in/continuation`.
sealed class SignInContinuationRequest {
  const SignInContinuationRequest();

  Map<String, Object?> toJson();
}

/// Second-factor email code continuation (C-004).
final class MfaSignInContinuation extends SignInContinuationRequest {
  const MfaSignInContinuation({
    required this.mfaChallengeId,
    required this.code,
  });

  final String mfaChallengeId;
  final String code;

  @override
  Map<String, Object?> toJson() => <String, Object?>{
    'step': 'mfa',
    'mfaChallengeId': mfaChallengeId,
    'code': code,
  };
}

/// Legal re-acceptance continuation (C-004).
final class LegalReacceptanceSignInContinuation
    extends SignInContinuationRequest {
  const LegalReacceptanceSignInContinuation({
    required this.reacceptanceToken,
    required this.documentType,
    required this.documentVersion,
  });

  final String reacceptanceToken;
  final LegalDocumentType documentType;
  final String documentVersion;

  @override
  Map<String, Object?> toJson() {
    if (documentVersion.isEmpty || documentVersion.length > 50) {
      failContract('C-004', 'documentVersion', 'Must be 1 to 50 characters.');
    }
    return <String, Object?>{
      'step': 'legalReacceptance',
      'reacceptanceToken': reacceptanceToken,
      'documentType': documentType.wire,
      'documentVersion': documentVersion,
    };
  }
}

/// Account reactivation continuation (C-004).
final class ReactivationSignInContinuation extends SignInContinuationRequest {
  const ReactivationSignInContinuation({required this.reactivationToken});

  final String reactivationToken;

  @override
  Map<String, Object?> toJson() => <String, Object?>{
    'step': 'reactivation',
    'reactivationToken': reactivationToken,
  };
}

/// Request body for C-005 `POST /auth/recovery/complete`.
class AccountRecoveryRequest {
  const AccountRecoveryRequest({required this.identityAssertion});

  final String identityAssertion;

  Map<String, Object?> toJson() => <String, Object?>{
    'identityAssertion': identityAssertion,
  };
}

/// Request body for C-006 `DELETE /auth/session` when revoking a device.
class SignOutRequest {
  const SignOutRequest({this.deviceRegistrationId});

  final String? deviceRegistrationId;

  Map<String, Object?> toJson() {
    return withOptionalFields(<String, Object?>{
      'deviceRegistrationId': deviceRegistrationId,
    });
  }
}

/// Request body for C-008 `POST /account/legal-acceptances`.
class AcceptLegalDocumentRequest {
  const AcceptLegalDocumentRequest({
    required this.documentType,
    required this.documentVersion,
  });

  final LegalDocumentType documentType;
  final String documentVersion;

  Map<String, Object?> toJson() {
    if (documentVersion.isEmpty || documentVersion.length > 50) {
      failContract('C-008', 'documentVersion', 'Must be 1 to 50 characters.');
    }
    return <String, Object?>{
      'documentType': documentType.wire,
      'documentVersion': documentVersion,
    };
  }
}

final RegExp _currencyPattern = RegExp(r'^[A-Z]{3}$');
