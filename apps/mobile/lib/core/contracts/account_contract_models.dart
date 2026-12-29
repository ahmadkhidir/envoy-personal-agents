/// Domain models and request payloads for Phase 1 Account, Legal acceptance,
/// Onboarding, Privacy, and Profile contracts: C-008 through C-018.
library;

import 'auth_contract_models.dart';
import 'contract_enums.dart';
import 'contract_validation.dart';

/// One checklist step inside C-009 `OnboardingState`.
class OnboardingStepState {
  const OnboardingStepState({required this.step, required this.complete});

  factory OnboardingStepState.fromJson(
    Object? json, {
    String path = 'onboardingStep',
    String? contractId,
  }) {
    final ContractReader reader = ContractReader(
      json,
      contractId: contractId ?? 'C-009',
      path: path,
      allowedKeys: const <String>{'step', 'complete'},
    );
    return OnboardingStepState(
      step: reader.requiredEnum('step', OnboardingStepKey.byWire),
      complete: reader.requiredBoolean('complete'),
    );
  }

  final OnboardingStepKey step;
  final bool complete;

  Map<String, Object?> toJson() => <String, Object?>{
    'step': step.wire,
    'complete': complete,
  };
}

/// Transport-only onboarding checklist state returned by C-009.
class OnboardingState {
  const OnboardingState({required this.steps, this.onboardingCompletedAt});

  factory OnboardingState.fromJson(
    Object? json, {
    String path = 'onboardingState',
    String? contractId,
  }) {
    final ContractReader reader = ContractReader(
      json,
      contractId: contractId ?? 'C-009',
      path: path,
      allowedKeys: const <String>{'onboardingCompletedAt', 'steps'},
    );
    return OnboardingState(
      onboardingCompletedAt: reader.optionalDateTime('onboardingCompletedAt'),
      steps: reader.requiredList('steps', OnboardingStepState.fromJson),
    );
  }

  final DateTime? onboardingCompletedAt;
  final List<OnboardingStepState> steps;

  Map<String, Object?> toJson() => withOptionalFields(<String, Object?>{
    'onboardingCompletedAt': onboardingCompletedAt == null
        ? null
        : formatContractDateTime(onboardingCompletedAt!),
    'steps': steps
        .map((OnboardingStepState value) => value.toJson())
        .toList(growable: false),
  });
}

/// The owner profile carried by the personal agent (`docs/Envoy/schema.md`
/// OwnerProfile; C-018).
class OwnerProfile {
  const OwnerProfile({
    required this.id,
    required this.accountId,
    required this.availabilityText,
    required this.preferencesText,
    required this.boundariesText,
    required this.createdAt,
    required this.updatedAt,
  });

  factory OwnerProfile.fromJson(
    Object? json, {
    String path = 'ownerProfile',
    String? contractId,
  }) {
    final ContractReader reader = ContractReader(
      json,
      contractId: contractId ?? 'C-018',
      path: path,
      allowedKeys: _keys,
    );
    return OwnerProfile(
      id: reader.requiredString('id'),
      accountId: reader.requiredString('accountId'),
      availabilityText: reader.requiredString(
        'availabilityText',
        maxLength: 2000,
      ),
      preferencesText: reader.requiredString(
        'preferencesText',
        maxLength: 2000,
      ),
      boundariesText: reader.requiredString('boundariesText', maxLength: 2000),
      createdAt: reader.requiredDateTime('createdAt'),
      updatedAt: reader.requiredDateTime('updatedAt'),
    );
  }

  static const Set<String> _keys = <String>{
    'id',
    'accountId',
    'availabilityText',
    'preferencesText',
    'boundariesText',
    'createdAt',
    'updatedAt',
  };

  final String id;
  final String accountId;
  final String availabilityText;
  final String preferencesText;
  final String boundariesText;
  final DateTime createdAt;
  final DateTime updatedAt;

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'accountId': accountId,
    'availabilityText': availabilityText,
    'preferencesText': preferencesText,
    'boundariesText': boundariesText,
    'createdAt': formatContractDateTime(createdAt),
    'updatedAt': formatContractDateTime(updatedAt),
  };
}

/// One owner request for access, export, correction, or erasure
/// (`docs/Envoy/schema.md` PrivacyRequest; C-016).
class PrivacyRequest {
  const PrivacyRequest({
    required this.id,
    required this.accountId,
    required this.requestType,
    required this.status,
    required this.requestedAt,
    required this.updatedAt,
    this.completedAt,
  });

  factory PrivacyRequest.fromJson(
    Object? json, {
    String path = 'privacyRequest',
    String? contractId,
  }) {
    final ContractReader reader = ContractReader(
      json,
      contractId: contractId ?? 'C-016',
      path: path,
      allowedKeys: _keys,
    );
    return PrivacyRequest(
      id: reader.requiredString('id'),
      accountId: reader.requiredString('accountId'),
      requestType: reader.requiredEnum(
        'requestType',
        PrivacyRequestType.byWire,
      ),
      status: reader.requiredEnum('status', PrivacyRequestStatus.byWire),
      requestedAt: reader.requiredDateTime('requestedAt'),
      completedAt: reader.optionalDateTime('completedAt'),
      updatedAt: reader.requiredDateTime('updatedAt'),
    );
  }

  static const Set<String> _keys = <String>{
    'id',
    'accountId',
    'requestType',
    'status',
    'requestedAt',
    'completedAt',
    'updatedAt',
  };

  final String id;
  final String accountId;
  final PrivacyRequestType requestType;
  final PrivacyRequestStatus status;
  final DateTime requestedAt;
  final DateTime? completedAt;
  final DateTime updatedAt;

  Map<String, Object?> toJson() => withOptionalFields(<String, Object?>{
    'id': id,
    'accountId': accountId,
    'requestType': requestType.wire,
    'status': status.wire,
    'requestedAt': formatContractDateTime(requestedAt),
    'completedAt': completedAt == null
        ? null
        : formatContractDateTime(completedAt!),
    'updatedAt': formatContractDateTime(updatedAt),
  });
}

/// Transport-only completed privacy export envelope from C-017
/// (`docs/Envoy/features/FEAT-014.md`).
///
/// The contract carries owner data in entity categories that span later
/// phases; this model validates the envelope shape, every required category,
/// and the FEAT-014 exclusion boundary (no provider secrets, payment-method
/// provider references, push tokens, or short-lived auth artifacts).
class PrivacyExport {
  PrivacyExport({
    required this.exportedAt,
    required Map<String, Object?> categories,
  }) : _categories = Map<String, Object?>.unmodifiable(categories);

  factory PrivacyExport.fromJson(
    Object? json, {
    String path = 'privacyExport',
    String? contractId,
  }) {
    final String cid = contractId ?? 'C-017';
    final ContractReader reader = ContractReader(
      json,
      contractId: cid,
      path: path,
      allowedKeys: _exportKeys,
    );
    final DateTime exportedAt = reader.requiredDateTime('exportedAt');
    for (final String objectKey in _exportObjectKeys) {
      final Object? raw = reader.requiredRaw(objectKey);
      if (raw is! Map) {
        failContract(cid, '$path.$objectKey', 'Must be a JSON object.');
      }
    }
    for (final String arrayKey in _exportArrayKeys) {
      final Object? raw = reader.requiredRaw(arrayKey);
      if (raw is! List) {
        failContract(cid, '$path.$arrayKey', 'Must be an array.');
      }
    }
    _assertNoExcludedKeys(json, contractId: cid, path: path);
    final Map<String, Object?> categories = <String, Object?>{
      for (final String key in _exportKeys)
        if (key != 'exportedAt') key: reader.requiredRaw(key),
    };
    return PrivacyExport(exportedAt: exportedAt, categories: categories);
  }

  static const Set<String> _exportObjectKeys = <String>{
    'account',
    'personalAgent',
    'ownerProfile',
    'responseDesign',
  };

  static const List<String> _exportArrayKeys = <String>[
    'legalAcceptances',
    'friendships',
    'friendGroups',
    'friendGroupMembers',
    'ownerSessions',
    'sessionMessages',
    'friendThreads',
    'threadParticipants',
    'threadMessages',
    'confirmedMemories',
    'policyRules',
    'approvals',
    'connectedAccounts',
    'connectedActions',
    'actionLogEntries',
    'notifications',
    'safetyReports',
    'privacyRequests',
    'paymentMethods',
    'modelUsageRecords',
  ];

  static const Set<String> _exportKeys = <String>{
    'exportedAt',
    'account',
    'personalAgent',
    'ownerProfile',
    'responseDesign',
    ..._exportArrayKeys,
  };

  static const Set<String> _excludedKeyNames = <String>{
    'pushToken',
    'secretReference',
    'providerReference',
    'refreshToken',
    'accessToken',
    'identityAssertion',
    'mfaChallengeId',
    'reacceptanceToken',
    'reactivationToken',
    'verificationCode',
    'passwordHash',
    'credentialVerifier',
    'signingSecret',
  };

  static void _assertNoExcludedKeys(
    Object? value, {
    required String contractId,
    required String path,
  }) {
    if (value is Map) {
      for (final MapEntry<Object?, Object?> entry in value.entries) {
        final String key = entry.key is String ? entry.key as String : '';
        if (_excludedKeyNames.contains(key)) {
          failContract(
            contractId,
            '$path.$key',
            'Excluded by FEAT-014 from the privacy export.',
          );
        }
        _assertNoExcludedKeys(
          entry.value,
          contractId: contractId,
          path: '$path.$key',
        );
      }
    } else if (value is List) {
      for (var index = 0; index < value.length; index++) {
        _assertNoExcludedKeys(
          value[index],
          contractId: contractId,
          path: '$path[$index]',
        );
      }
    }
  }

  final DateTime exportedAt;
  final Map<String, Object?> _categories;

  /// Validated entity categories keyed by the contract property name.
  Map<String, Object?> get categories => _categories;

  /// Category value by contract property name.
  Object? operator [](String category) => _categories[category];

  Map<String, Object?> toJson() => <String, Object?>{
    'exportedAt': formatContractDateTime(exportedAt),
    ..._categories,
  };
}

/// Completed privacy export plus the attachment filename from the C-017
/// `Content-Disposition` header.
class PrivacyExportDownload {
  const PrivacyExportDownload({required this.export, required this.fileName});

  final PrivacyExport export;
  final String fileName;

  /// Saves under the name defined by FEAT-014 and C-017.
  String get fileNameForRequest => fileName;
}

/// Request body for C-008 `POST /account/legal-acceptances`.
///
/// Re-exported alias keeps the legal acceptance request next to its account
/// models for consumers importing this library.
typedef LegalAcceptanceRequest = AcceptLegalDocumentRequest;

/// Request body for C-011 `PATCH /account`.
///
/// `spendLimitMinor` and `spendCurrency` are supplied together; set
/// [clearSpendLimit] to send the contract's explicit null pair. At least one
/// mutation must be present.
class AccountSettingsUpdate {
  const AccountSettingsUpdate({
    this.displayName,
    this.locale,
    this.mfaEnabled,
    this.newCredential,
    this.spendLimitMinor,
    this.spendCurrency,
    this.clearSpendLimit = false,
  });

  final String? displayName;
  final String? locale;
  final bool? mfaEnabled;
  final String? newCredential;
  final int? spendLimitMinor;
  final String? spendCurrency;
  final bool clearSpendLimit;

  Map<String, Object?> toJson() {
    final bool hasLimit = spendLimitMinor != null || spendCurrency != null;
    if (clearSpendLimit && hasLimit) {
      failContract(
        'C-011',
        'spendLimitMinor',
        'Cannot clear and set the spend limit in the same request.',
      );
    }
    if ((spendLimitMinor == null) != (spendCurrency == null)) {
      failContract(
        'C-011',
        'spendCurrency',
        'Must be supplied together with spendLimitMinor.',
      );
    }
    if (displayName != null) {
      if (displayName!.isEmpty) {
        failContract('C-011', 'displayName', 'Must not be empty.');
      }
      if (displayName!.length > 100) {
        failContract(
          'C-011',
          'displayName',
          'Must be 100 characters or fewer.',
        );
      }
    }
    if (locale != null) {
      if (locale!.isEmpty) {
        failContract('C-011', 'locale', 'Must not be empty.');
      }
      if (locale!.length > 20) {
        failContract('C-011', 'locale', 'Must be 20 characters or fewer.');
      }
    }
    if (spendLimitMinor != null && spendLimitMinor! < 0) {
      failContract('C-011', 'spendLimitMinor', 'Must be at least 0.');
    }
    if (spendCurrency != null &&
        !RegExp(r'^[A-Z]{3}$').hasMatch(spendCurrency!)) {
      failContract(
        'C-011',
        'spendCurrency',
        'Must be a three-letter uppercase currency code.',
      );
    }
    final bool anyField =
        displayName != null ||
        locale != null ||
        mfaEnabled != null ||
        newCredential != null ||
        hasLimit ||
        clearSpendLimit;
    if (!anyField) {
      failContract(
        'C-011',
        '(request)',
        'At least one account setting must be supplied.',
      );
    }
    return <String, Object?>{
      if (displayName != null) 'displayName': displayName,
      if (locale != null) 'locale': locale,
      if (mfaEnabled != null) 'mfaEnabled': mfaEnabled,
      if (newCredential != null) 'newCredential': newCredential,
      if (clearSpendLimit) 'spendLimitMinor': null,
      if (clearSpendLimit) 'spendCurrency': null,
      if (hasLimit) 'spendLimitMinor': spendLimitMinor,
      if (hasLimit) 'spendCurrency': spendCurrency,
    };
  }
}

/// Request body for C-013 `POST /account/email-change`.
class EmailChangeRequest {
  const EmailChangeRequest({required this.email});

  final String email;

  Map<String, Object?> toJson() {
    if (!contractEmailPattern.hasMatch(email)) {
      failContract('C-013', 'email', 'Must be an email address.');
    }
    return <String, Object?>{'email': email};
  }
}

/// Request body for C-013 `PUT /account/email-change`.
class VerifyEmailChangeRequest {
  const VerifyEmailChangeRequest({required this.verificationCode});

  final String verificationCode;

  Map<String, Object?> toJson() => <String, Object?>{
    'verificationCode': verificationCode,
  };
}

/// Request body for C-018 `PUT /account/profile`.
class OwnerProfileUpdate {
  const OwnerProfileUpdate({
    required this.availabilityText,
    required this.preferencesText,
    required this.boundariesText,
  });

  final String availabilityText;
  final String preferencesText;
  final String boundariesText;

  Map<String, Object?> toJson() {
    void check(String field, String value) {
      if (value.length > 2000) {
        failContract('C-018', field, 'Must be 2000 characters or fewer.');
      }
    }

    check('availabilityText', availabilityText);
    check('preferencesText', preferencesText);
    check('boundariesText', boundariesText);
    return <String, Object?>{
      'availabilityText': availabilityText,
      'preferencesText': preferencesText,
      'boundariesText': boundariesText,
    };
  }
}
