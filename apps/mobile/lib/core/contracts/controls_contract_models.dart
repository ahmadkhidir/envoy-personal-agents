/// Domain models and request payloads for Owner Control contracts:
/// C-035 policy rules, C-036 conflict validation, C-037 rule edit/deletion,
/// and C-038 response design (`docs/Envoy/features/FEAT-006.md`).
library;

import 'contract_enums.dart';
import 'contract_validation.dart';

/// Validates the schema relationship between `scopeType` and its scoped id.
///
/// Schema: `scopeAccountId` is present exactly when `scopeType` is `friend`;
/// `scopeFriendGroupId` is present exactly when `scopeType` is `friendGroup`.
void _validatePolicyScope({
  required String contractId,
  required String path,
  required PolicyScopeType? scopeType,
  required String? scopeAccountId,
  required String? scopeFriendGroupId,
}) {
  String fieldPath(String key) => path.isEmpty ? key : '$path.$key';
  if (scopeAccountId != null && scopeAccountId.isEmpty) {
    failContract(contractId, fieldPath('scopeAccountId'), 'Must not be empty.');
  }
  if (scopeFriendGroupId != null && scopeFriendGroupId.isEmpty) {
    failContract(
      contractId,
      fieldPath('scopeFriendGroupId'),
      'Must not be empty.',
    );
  }
  if (scopeAccountId != null && scopeFriendGroupId != null) {
    failContract(
      contractId,
      fieldPath('scopeAccountId'),
      'Cannot supply both scopeAccountId and scopeFriendGroupId.',
    );
  }
  if (scopeType == null) {
    return;
  }
  switch (scopeType) {
    case PolicyScopeType.friend:
      if (scopeAccountId == null) {
        failContract(
          contractId,
          fieldPath('scopeAccountId'),
          'Required when scopeType is friend.',
        );
      }
      if (scopeFriendGroupId != null) {
        failContract(
          contractId,
          fieldPath('scopeFriendGroupId'),
          'Must be absent when scopeType is friend.',
        );
      }
    case PolicyScopeType.friendGroup:
      if (scopeFriendGroupId == null) {
        failContract(
          contractId,
          fieldPath('scopeFriendGroupId'),
          'Required when scopeType is friendGroup.',
        );
      }
      if (scopeAccountId != null) {
        failContract(
          contractId,
          fieldPath('scopeAccountId'),
          'Must be absent when scopeType is friendGroup.',
        );
      }
    case PolicyScopeType.allFriends:
      if (scopeAccountId != null) {
        failContract(
          contractId,
          fieldPath('scopeAccountId'),
          'Must be absent when scopeType is allFriends.',
        );
      }
      if (scopeFriendGroupId != null) {
        failContract(
          contractId,
          fieldPath('scopeFriendGroupId'),
          'Must be absent when scopeType is allFriends.',
        );
      }
  }
}

/// One owner permission rule governing an action category for one specific
/// friend, one FriendGroup, or all friends (`docs/Envoy/schema.md` PolicyRule;
/// C-035 through C-037).
class PolicyRule {
  const PolicyRule({
    required this.id,
    required this.accountId,
    required this.personalAgentId,
    required this.actionCategory,
    required this.scopeType,
    required this.effect,
    required this.createdAt,
    required this.updatedAt,
    this.scopeAccountId,
    this.scopeFriendGroupId,
  });

  factory PolicyRule.fromJson(
    Object? json, {
    String path = 'policyRule',
    String? contractId,
  }) {
    final String cid = contractId ?? 'C-035';
    final ContractReader reader = ContractReader(
      json,
      contractId: cid,
      path: path,
      allowedKeys: _keys,
    );
    final PolicyScopeType scopeType = reader.requiredEnum(
      'scopeType',
      PolicyScopeType.byWire,
    );
    final String? scopeAccountId = reader.optionalString('scopeAccountId');
    final String? scopeFriendGroupId = reader.optionalString(
      'scopeFriendGroupId',
    );
    _validatePolicyScope(
      contractId: cid,
      path: path,
      scopeType: scopeType,
      scopeAccountId: scopeAccountId,
      scopeFriendGroupId: scopeFriendGroupId,
    );
    return PolicyRule(
      id: reader.requiredString('id'),
      accountId: reader.requiredString('accountId'),
      personalAgentId: reader.requiredString('personalAgentId'),
      actionCategory: reader.requiredEnum(
        'actionCategory',
        PolicyActionCategory.byWire,
      ),
      scopeType: scopeType,
      scopeAccountId: scopeAccountId,
      scopeFriendGroupId: scopeFriendGroupId,
      effect: reader.requiredEnum('effect', PolicyEffect.byWire),
      createdAt: reader.requiredDateTime('createdAt'),
      updatedAt: reader.requiredDateTime('updatedAt'),
    );
  }

  static const Set<String> _keys = <String>{
    'id',
    'accountId',
    'personalAgentId',
    'actionCategory',
    'scopeType',
    'scopeAccountId',
    'scopeFriendGroupId',
    'effect',
    'createdAt',
    'updatedAt',
  };

  final String id;
  final String accountId;
  final String personalAgentId;
  final PolicyActionCategory actionCategory;
  final PolicyScopeType scopeType;
  final String? scopeAccountId;
  final String? scopeFriendGroupId;
  final PolicyEffect effect;
  final DateTime createdAt;
  final DateTime updatedAt;

  Map<String, Object?> toJson() => withOptionalFields(<String, Object?>{
    'id': id,
    'accountId': accountId,
    'personalAgentId': personalAgentId,
    'actionCategory': actionCategory.wire,
    'scopeType': scopeType.wire,
    'scopeAccountId': scopeAccountId,
    'scopeFriendGroupId': scopeFriendGroupId,
    'effect': effect.wire,
    'createdAt': formatContractDateTime(createdAt),
    'updatedAt': formatContractDateTime(updatedAt),
  });
}

/// One overlapping broader/narrower rule pair with different effects in a
/// C-036 validation response.
class PolicyRuleConflict {
  const PolicyRuleConflict({
    required this.broaderRule,
    required this.narrowerRule,
  });

  factory PolicyRuleConflict.fromJson(
    Object? json, {
    String path = 'policyRuleConflict',
    String? contractId,
  }) {
    final ContractReader reader = ContractReader(
      json,
      contractId: contractId ?? 'C-036',
      path: path,
      allowedKeys: const <String>{'broaderRule', 'narrowerRule'},
    );
    return PolicyRuleConflict(
      broaderRule: reader.requiredObject('broaderRule', PolicyRule.fromJson),
      narrowerRule: reader.requiredObject('narrowerRule', PolicyRule.fromJson),
    );
  }

  final PolicyRule broaderRule;
  final PolicyRule narrowerRule;

  Map<String, Object?> toJson() => <String, Object?>{
    'broaderRule': broaderRule.toJson(),
    'narrowerRule': narrowerRule.toJson(),
  };
}

/// Transport-only candidate policy rule conflict check response from C-036.
/// No rule is saved by validation; an empty list means no conflict.
class PolicyRuleValidationResult {
  const PolicyRuleValidationResult({required this.conflicts});

  factory PolicyRuleValidationResult.fromJson(
    Object? json, {
    String path = 'policyRuleValidation',
    String? contractId,
  }) {
    final ContractReader reader = ContractReader(
      json,
      contractId: contractId ?? 'C-036',
      path: path,
      allowedKeys: const <String>{'conflicts'},
    );
    return PolicyRuleValidationResult(
      conflicts: reader.requiredList('conflicts', PolicyRuleConflict.fromJson),
    );
  }

  final List<PolicyRuleConflict> conflicts;

  Map<String, Object?> toJson() => <String, Object?>{
    'conflicts': conflicts
        .map((PolicyRuleConflict value) => value.toJson())
        .toList(growable: false),
  };
}

/// The one owner-designed response instruction set for a PersonalAgent
/// (`docs/Envoy/schema.md` ResponseDesign; C-038).
class ResponseDesign {
  const ResponseDesign({
    required this.id,
    required this.accountId,
    required this.personalAgentId,
    required this.instructionText,
    required this.createdAt,
    required this.updatedAt,
  });

  factory ResponseDesign.fromJson(
    Object? json, {
    String path = 'responseDesign',
    String? contractId,
  }) {
    final ContractReader reader = ContractReader(
      json,
      contractId: contractId ?? 'C-038',
      path: path,
      allowedKeys: _keys,
    );
    return ResponseDesign(
      id: reader.requiredString('id'),
      accountId: reader.requiredString('accountId'),
      personalAgentId: reader.requiredString('personalAgentId'),
      instructionText: reader.requiredString(
        'instructionText',
        maxLength: 2000,
      ),
      createdAt: reader.requiredDateTime('createdAt'),
      updatedAt: reader.requiredDateTime('updatedAt'),
    );
  }

  static const Set<String> _keys = <String>{
    'id',
    'accountId',
    'personalAgentId',
    'instructionText',
    'createdAt',
    'updatedAt',
  };

  final String id;
  final String accountId;
  final String personalAgentId;
  final String instructionText;
  final DateTime createdAt;
  final DateTime updatedAt;

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'accountId': accountId,
    'personalAgentId': personalAgentId,
    'instructionText': instructionText,
    'createdAt': formatContractDateTime(createdAt),
    'updatedAt': formatContractDateTime(updatedAt),
  };
}

/// Request body for C-035 `POST /policy-rules`.
class PolicyRuleCreateRequest {
  const PolicyRuleCreateRequest({
    required this.actionCategory,
    required this.scopeType,
    required this.effect,
    this.scopeAccountId,
    this.scopeFriendGroupId,
  });

  final PolicyActionCategory actionCategory;
  final PolicyScopeType scopeType;
  final String? scopeAccountId;
  final String? scopeFriendGroupId;
  final PolicyEffect effect;

  Map<String, Object?> toJson() {
    _validatePolicyScope(
      contractId: 'C-035',
      path: '',
      scopeType: scopeType,
      scopeAccountId: scopeAccountId,
      scopeFriendGroupId: scopeFriendGroupId,
    );
    return withOptionalFields(<String, Object?>{
      'actionCategory': actionCategory.wire,
      'scopeType': scopeType.wire,
      'scopeAccountId': scopeAccountId,
      'scopeFriendGroupId': scopeFriendGroupId,
      'effect': effect.wire,
    });
  }
}

/// Request body for C-036 `POST /policy-rules/validation`.
class PolicyRuleValidationRequest {
  const PolicyRuleValidationRequest({
    required this.actionCategory,
    required this.scopeType,
    required this.effect,
    this.policyRuleId,
    this.scopeAccountId,
    this.scopeFriendGroupId,
  });

  final String? policyRuleId;
  final PolicyActionCategory actionCategory;
  final PolicyScopeType scopeType;
  final String? scopeAccountId;
  final String? scopeFriendGroupId;
  final PolicyEffect effect;

  Map<String, Object?> toJson() {
    if (policyRuleId != null && policyRuleId!.isEmpty) {
      failContract('C-036', 'policyRuleId', 'Must not be empty.');
    }
    _validatePolicyScope(
      contractId: 'C-036',
      path: '',
      scopeType: scopeType,
      scopeAccountId: scopeAccountId,
      scopeFriendGroupId: scopeFriendGroupId,
    );
    return withOptionalFields(<String, Object?>{
      'policyRuleId': policyRuleId,
      'actionCategory': actionCategory.wire,
      'scopeType': scopeType.wire,
      'scopeAccountId': scopeAccountId,
      'scopeFriendGroupId': scopeFriendGroupId,
      'effect': effect.wire,
    });
  }
}

/// Request body for C-037 `PATCH /policy-rules/{policyRuleId}`. At least one
/// field must be supplied (`minProperties: 1`).
class PolicyRuleUpdateRequest {
  const PolicyRuleUpdateRequest({
    this.actionCategory,
    this.scopeType,
    this.scopeAccountId,
    this.scopeFriendGroupId,
    this.effect,
  });

  final PolicyActionCategory? actionCategory;
  final PolicyScopeType? scopeType;
  final String? scopeAccountId;
  final String? scopeFriendGroupId;
  final PolicyEffect? effect;

  Map<String, Object?> toJson() {
    final bool anyField =
        actionCategory != null ||
        scopeType != null ||
        scopeAccountId != null ||
        scopeFriendGroupId != null ||
        effect != null;
    if (!anyField) {
      failContract(
        'C-037',
        '(request)',
        'At least one policy rule field must be supplied.',
      );
    }
    _validatePolicyScope(
      contractId: 'C-037',
      path: '',
      scopeType: scopeType,
      scopeAccountId: scopeAccountId,
      scopeFriendGroupId: scopeFriendGroupId,
    );
    return withOptionalFields(<String, Object?>{
      'actionCategory': actionCategory?.wire,
      'scopeType': scopeType?.wire,
      'scopeAccountId': scopeAccountId,
      'scopeFriendGroupId': scopeFriendGroupId,
      'effect': effect?.wire,
    });
  }
}

/// Request body for C-038 `PUT /response-design`.
class ResponseDesignUpdateRequest {
  const ResponseDesignUpdateRequest({required this.instructionText});

  final String instructionText;

  Map<String, Object?> toJson() {
    if (instructionText.length > 2000) {
      failContract(
        'C-038',
        'instructionText',
        'Must be 2000 characters or fewer.',
      );
    }
    return <String, Object?>{'instructionText': instructionText};
  }
}
