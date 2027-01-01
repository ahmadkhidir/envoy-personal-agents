/// Domain models and request payloads for Confirmed Memory contracts:
/// C-043 (list and create), C-044 (correct and delete)
/// (`docs/Envoy/features/FEAT-010.md`).
library;

import 'contract_enums.dart';
import 'contract_validation.dart';

/// One owner-confirmed detail carried across sessions until the owner corrects
/// or deletes it (`docs/Envoy/schema.md` ConfirmedMemory; C-043, C-044).
class ConfirmedMemory {
  const ConfirmedMemory({
    required this.id,
    required this.accountId,
    required this.personalAgentId,
    required this.label,
    required this.detailText,
    required this.status,
    required this.confirmedAt,
    required this.updatedAt,
    this.sourceOwnerSessionId,
    this.deletedAt,
  });

  factory ConfirmedMemory.fromJson(
    Object? json, {
    String path = 'confirmedMemory',
    String? contractId,
  }) {
    final String cid = contractId ?? 'C-043';
    final ContractReader reader = ContractReader(
      json,
      contractId: cid,
      path: path,
      allowedKeys: _keys,
    );
    final ConfirmedMemoryStatus status = reader.requiredEnum(
      'status',
      ConfirmedMemoryStatus.byWire,
    );
    final DateTime? deletedAt = reader.optionalDateTime('deletedAt');
    // Schema condition: deletedAt is present exactly when status is deleted.
    if (status == ConfirmedMemoryStatus.deleted && deletedAt == null) {
      failContract(cid, '$path.deletedAt', 'Required when status is deleted.');
    }
    if (status != ConfirmedMemoryStatus.deleted && deletedAt != null) {
      failContract(
        cid,
        '$path.deletedAt',
        'Must be absent unless status is deleted.',
      );
    }
    return ConfirmedMemory(
      id: reader.requiredString('id'),
      accountId: reader.requiredString('accountId'),
      personalAgentId: reader.requiredString('personalAgentId'),
      sourceOwnerSessionId: reader.optionalString('sourceOwnerSessionId'),
      label: reader.requiredString('label', maxLength: 100),
      detailText: reader.requiredString('detailText', maxLength: 5000),
      status: status,
      confirmedAt: reader.requiredDateTime('confirmedAt'),
      deletedAt: deletedAt,
      updatedAt: reader.requiredDateTime('updatedAt'),
    );
  }

  static const Set<String> _keys = <String>{
    'id',
    'accountId',
    'personalAgentId',
    'sourceOwnerSessionId',
    'label',
    'detailText',
    'status',
    'confirmedAt',
    'deletedAt',
    'updatedAt',
  };

  final String id;
  final String accountId;
  final String personalAgentId;
  final String? sourceOwnerSessionId;
  final String label;
  final String detailText;
  final ConfirmedMemoryStatus status;
  final DateTime confirmedAt;
  final DateTime? deletedAt;
  final DateTime updatedAt;

  Map<String, Object?> toJson() => withOptionalFields(<String, Object?>{
    'id': id,
    'accountId': accountId,
    'personalAgentId': personalAgentId,
    'sourceOwnerSessionId': sourceOwnerSessionId,
    'label': label,
    'detailText': detailText,
    'status': status.wire,
    'confirmedAt': formatContractDateTime(confirmedAt),
    'deletedAt': deletedAt == null ? null : formatContractDateTime(deletedAt!),
    'updatedAt': formatContractDateTime(updatedAt),
  });
}

/// Request body for C-043 `POST /memories`. Empty label or detail text is
/// refused and unconfirmed session content is never saved as memory.
class ConfirmedMemoryCreateRequest {
  const ConfirmedMemoryCreateRequest({
    required this.label,
    required this.detailText,
    this.sourceOwnerSessionId,
  });

  final String label;
  final String detailText;
  final String? sourceOwnerSessionId;

  Map<String, Object?> toJson() {
    requireNonEmptyRequestString(
      label,
      contractId: 'C-043',
      field: 'label',
      maxLength: 100,
    );
    requireNonEmptyRequestString(
      detailText,
      contractId: 'C-043',
      field: 'detailText',
      maxLength: 5000,
    );
    if (sourceOwnerSessionId != null && sourceOwnerSessionId!.isEmpty) {
      failContract(
        'C-043',
        'sourceOwnerSessionId',
        'Must not be empty when present.',
      );
    }
    return withOptionalFields(<String, Object?>{
      'label': label,
      'detailText': detailText,
      'sourceOwnerSessionId': sourceOwnerSessionId,
    });
  }
}

/// Request body for C-044 `PATCH /memories/{memoryId}`. At least one of
/// [label] or [detailText] is required; an empty correction is refused.
class ConfirmedMemoryUpdateRequest {
  const ConfirmedMemoryUpdateRequest({this.label, this.detailText});

  final String? label;
  final String? detailText;

  Map<String, Object?> toJson() {
    if (label == null && detailText == null) {
      failContract(
        'C-044',
        '(request)',
        'At least one of label or detailText must be supplied.',
      );
    }
    if (label != null) {
      requireNonEmptyRequestString(
        label!,
        contractId: 'C-044',
        field: 'label',
        maxLength: 100,
      );
    }
    if (detailText != null) {
      requireNonEmptyRequestString(
        detailText!,
        contractId: 'C-044',
        field: 'detailText',
        maxLength: 5000,
      );
    }
    return withOptionalFields(<String, Object?>{
      'label': label,
      'detailText': detailText,
    });
  }
}
