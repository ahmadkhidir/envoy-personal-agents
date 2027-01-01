/// Domain models and request payloads for Owner Session contracts:
/// C-025 (owner sessions), C-026 (owner session detail, rename, deletion), and
/// C-027 (owner session messages, search, and turns).
library;

import 'contract_enums.dart';
import 'contract_validation.dart';

/// One fresh session between an owner and that owner's personal agent
/// (`docs/Envoy/schema.md` OwnerSession; C-025, C-026, C-027).
class OwnerSession {
  const OwnerSession({
    required this.id,
    required this.accountId,
    required this.personalAgentId,
    required this.title,
    required this.status,
    required this.createdAt,
    required this.updatedAt,
    this.previewText,
    this.deletedAt,
  });

  factory OwnerSession.fromJson(
    Object? json, {
    String path = 'ownerSession',
    String? contractId,
  }) {
    final String cid = contractId ?? 'C-025';
    final ContractReader reader = ContractReader(
      json,
      contractId: cid,
      path: path,
      allowedKeys: _keys,
    );
    final OwnerSessionStatus status = reader.requiredEnum(
      'status',
      OwnerSessionStatus.byWire,
    );
    final DateTime? deletedAt = reader.optionalDateTime('deletedAt');
    // Schema condition: deletedAt is present exactly when status is deleted.
    if (status == OwnerSessionStatus.deleted && deletedAt == null) {
      failContract(cid, '$path.deletedAt', 'Required when status is deleted.');
    }
    if (status != OwnerSessionStatus.deleted && deletedAt != null) {
      failContract(
        cid,
        '$path.deletedAt',
        'Must be absent unless status is deleted.',
      );
    }
    return OwnerSession(
      id: reader.requiredString('id'),
      accountId: reader.requiredString('accountId'),
      personalAgentId: reader.requiredString('personalAgentId'),
      title: reader.requiredString('title', maxLength: 100),
      previewText: reader.optionalString('previewText', maxLength: 200),
      status: status,
      deletedAt: deletedAt,
      createdAt: reader.requiredDateTime('createdAt'),
      updatedAt: reader.requiredDateTime('updatedAt'),
    );
  }

  static const Set<String> _keys = <String>{
    'id',
    'accountId',
    'personalAgentId',
    'title',
    'previewText',
    'status',
    'deletedAt',
    'createdAt',
    'updatedAt',
  };

  final String id;
  final String accountId;
  final String personalAgentId;
  final String title;
  final String? previewText;
  final OwnerSessionStatus status;
  final DateTime? deletedAt;
  final DateTime createdAt;
  final DateTime updatedAt;

  Map<String, Object?> toJson() => withOptionalFields(<String, Object?>{
    'id': id,
    'accountId': accountId,
    'personalAgentId': personalAgentId,
    'title': title,
    'previewText': previewText,
    'status': status.wire,
    'deletedAt': deletedAt == null ? null : formatContractDateTime(deletedAt!),
    'createdAt': formatContractDateTime(createdAt),
    'updatedAt': formatContractDateTime(updatedAt),
  });
}

/// One message inside one OwnerSession; searchable only within that session
/// (`docs/Envoy/schema.md` SessionMessage; C-027).
class SessionMessage {
  const SessionMessage({
    required this.id,
    required this.ownerSessionId,
    required this.senderKind,
    required this.senderAccountId,
    required this.body,
    required this.createdAt,
    this.senderPersonalAgentId,
  });

  factory SessionMessage.fromJson(
    Object? json, {
    String path = 'sessionMessage',
    String? contractId,
  }) {
    final String cid = contractId ?? 'C-027';
    final ContractReader reader = ContractReader(
      json,
      contractId: cid,
      path: path,
      allowedKeys: _keys,
    );
    final SessionMessageSenderKind senderKind = reader.requiredEnum(
      'senderKind',
      SessionMessageSenderKind.byWire,
    );
    final String? senderPersonalAgentId = reader.optionalString(
      'senderPersonalAgentId',
    );
    // Schema condition: senderPersonalAgentId is present exactly when
    // senderKind is personalAgent.
    if (senderKind == SessionMessageSenderKind.personalAgent &&
        senderPersonalAgentId == null) {
      failContract(
        cid,
        '$path.senderPersonalAgentId',
        'Required when senderKind is personalAgent.',
      );
    }
    if (senderKind == SessionMessageSenderKind.owner &&
        senderPersonalAgentId != null) {
      failContract(
        cid,
        '$path.senderPersonalAgentId',
        'Must be absent when senderKind is owner.',
      );
    }
    return SessionMessage(
      id: reader.requiredString('id'),
      ownerSessionId: reader.requiredString('ownerSessionId'),
      senderKind: senderKind,
      senderAccountId: reader.requiredString('senderAccountId'),
      senderPersonalAgentId: senderPersonalAgentId,
      body: reader.requiredString('body', maxLength: 10000),
      createdAt: reader.requiredDateTime('createdAt'),
    );
  }

  static const Set<String> _keys = <String>{
    'id',
    'ownerSessionId',
    'senderKind',
    'senderAccountId',
    'senderPersonalAgentId',
    'body',
    'createdAt',
  };

  final String id;
  final String ownerSessionId;
  final SessionMessageSenderKind senderKind;
  final String senderAccountId;
  final String? senderPersonalAgentId;
  final String body;
  final DateTime createdAt;

  Map<String, Object?> toJson() => withOptionalFields(<String, Object?>{
    'id': id,
    'ownerSessionId': ownerSessionId,
    'senderKind': senderKind.wire,
    'senderAccountId': senderAccountId,
    'senderPersonalAgentId': senderPersonalAgentId,
    'body': body,
    'createdAt': formatContractDateTime(createdAt),
  });
}

/// Transport-only unsaved remembered-detail proposal carried in C-027
/// `SessionTurnResult`; nothing carries across sessions until confirmed via
/// C-043.
class MemoryProposal {
  const MemoryProposal({required this.label, required this.detailText});

  factory MemoryProposal.fromJson(
    Object? json, {
    String path = 'memoryProposal',
    String? contractId,
  }) {
    final ContractReader reader = ContractReader(
      json,
      contractId: contractId ?? 'C-027',
      path: path,
      allowedKeys: const <String>{'label', 'detailText'},
    );
    return MemoryProposal(
      label: reader.requiredString('label', maxLength: 100),
      detailText: reader.requiredString('detailText', maxLength: 5000),
    );
  }

  final String label;
  final String detailText;

  Map<String, Object?> toJson() => <String, Object?>{
    'label': label,
    'detailText': detailText,
  };
}

/// Transport-only participant projection in an ephemeral C-027 proposal draft.
class ProposalParticipant {
  const ProposalParticipant({
    required this.accountId,
    required this.personalAgentId,
    required this.displayName,
  });

  factory ProposalParticipant.fromJson(
    Object? json, {
    String path = 'proposalParticipant',
    String? contractId,
  }) {
    final ContractReader reader = ContractReader(
      json,
      contractId: contractId ?? 'C-027',
      path: path,
      allowedKeys: const <String>{
        'accountId',
        'personalAgentId',
        'displayName',
      },
    );
    return ProposalParticipant(
      accountId: reader.requiredString('accountId'),
      personalAgentId: reader.requiredString('personalAgentId'),
      displayName: reader.requiredString('displayName', maxLength: 100),
    );
  }

  final String accountId;
  final String personalAgentId;
  final String displayName;

  Map<String, Object?> toJson() => <String, Object?>{
    'accountId': accountId,
    'personalAgentId': personalAgentId,
    'displayName': displayName,
  };
}

/// Transport-only ephemeral friend-thread proposal draft referenced by
/// `proposalId` in C-027; no thread or invitation exists before confirmation.
class FriendThreadProposal {
  const FriendThreadProposal({
    required this.proposalId,
    required this.purpose,
    required this.participants,
  });

  factory FriendThreadProposal.fromJson(
    Object? json, {
    String path = 'friendThreadProposal',
    String? contractId,
  }) {
    final ContractReader reader = ContractReader(
      json,
      contractId: contractId ?? 'C-027',
      path: path,
      allowedKeys: const <String>{'proposalId', 'purpose', 'participants'},
    );
    return FriendThreadProposal(
      proposalId: reader.requiredString('proposalId'),
      purpose: reader.requiredString('purpose', maxLength: 500),
      participants: reader.requiredList(
        'participants',
        ProposalParticipant.fromJson,
      ),
    );
  }

  final String proposalId;
  final String purpose;
  final List<ProposalParticipant> participants;

  Map<String, Object?> toJson() => <String, Object?>{
    'proposalId': proposalId,
    'purpose': purpose,
    'participants': participants
        .map((ProposalParticipant value) => value.toJson())
        .toList(growable: false),
  };
}

/// Transport-only ephemeral add-participant proposal draft referenced by
/// `proposalId` in C-027; no participant or invitation exists before
/// confirmation.
class AddParticipantProposal {
  const AddParticipantProposal({
    required this.proposalId,
    required this.friendThreadId,
    required this.accountId,
    required this.personalAgentId,
    required this.displayName,
    required this.purpose,
    this.ownerSessionId,
  });

  factory AddParticipantProposal.fromJson(
    Object? json, {
    String path = 'addParticipantProposal',
    String? contractId,
  }) {
    final ContractReader reader = ContractReader(
      json,
      contractId: contractId ?? 'C-027',
      path: path,
      allowedKeys: const <String>{
        'proposalId',
        'friendThreadId',
        'ownerSessionId',
        'accountId',
        'personalAgentId',
        'displayName',
        'purpose',
      },
    );
    return AddParticipantProposal(
      proposalId: reader.requiredString('proposalId'),
      friendThreadId: reader.requiredString('friendThreadId'),
      ownerSessionId: reader.optionalString('ownerSessionId'),
      accountId: reader.requiredString('accountId'),
      personalAgentId: reader.requiredString('personalAgentId'),
      displayName: reader.requiredString('displayName', maxLength: 100),
      purpose: reader.requiredString('purpose', maxLength: 500),
    );
  }

  final String proposalId;
  final String friendThreadId;
  final String? ownerSessionId;
  final String accountId;
  final String personalAgentId;
  final String displayName;
  final String purpose;

  Map<String, Object?> toJson() => withOptionalFields(<String, Object?>{
    'proposalId': proposalId,
    'friendThreadId': friendThreadId,
    'ownerSessionId': ownerSessionId,
    'accountId': accountId,
    'personalAgentId': personalAgentId,
    'displayName': displayName,
    'purpose': purpose,
  });
}

/// Transport-only envelope for one owner-session turn and its structured
/// outputs (C-027 `SessionTurnResult`).
class SessionTurnResult {
  const SessionTurnResult({
    required this.status,
    required this.ownerMessage,
    this.agentMessage,
    this.searchResults,
    this.memoryProposal,
    this.friendThreadProposal,
    this.addParticipantProposal,
  });

  factory SessionTurnResult.fromJson(
    Object? json, {
    String path = 'sessionTurnResult',
    String? contractId,
  }) {
    final String cid = contractId ?? 'C-027';
    final ContractReader reader = ContractReader(
      json,
      contractId: cid,
      path: path,
      allowedKeys: _keys,
    );
    final SessionTurnStatus status = reader.requiredEnum(
      'status',
      SessionTurnStatus.byWire,
    );
    final SessionMessage ownerMessage = reader.requiredObject(
      'ownerMessage',
      SessionMessage.fromJson,
    );
    final SessionMessage? agentMessage = reader.optionalObject(
      'agentMessage',
      SessionMessage.fromJson,
    );
    final List<SessionMessage>? searchResults = reader.optionalList(
      'searchResults',
      SessionMessage.fromJson,
    );
    // C-027: searchResults lists current-session matches only.
    if (searchResults != null) {
      for (var index = 0; index < searchResults.length; index++) {
        if (searchResults[index].ownerSessionId !=
            ownerMessage.ownerSessionId) {
          failContract(
            cid,
            '$path.searchResults[$index].ownerSessionId',
            'Must match ownerMessage.ownerSessionId.',
          );
        }
      }
    }
    if (agentMessage != null &&
        agentMessage.ownerSessionId != ownerMessage.ownerSessionId) {
      failContract(
        cid,
        '$path.agentMessage.ownerSessionId',
        'Must match ownerMessage.ownerSessionId.',
      );
    }
    return SessionTurnResult(
      status: status,
      ownerMessage: ownerMessage,
      agentMessage: agentMessage,
      searchResults: searchResults,
      memoryProposal: reader.optionalObject(
        'memoryProposal',
        MemoryProposal.fromJson,
      ),
      friendThreadProposal: reader.optionalObject(
        'friendThreadProposal',
        FriendThreadProposal.fromJson,
      ),
      addParticipantProposal: reader.optionalObject(
        'addParticipantProposal',
        AddParticipantProposal.fromJson,
      ),
    );
  }

  static const Set<String> _keys = <String>{
    'status',
    'ownerMessage',
    'agentMessage',
    'searchResults',
    'memoryProposal',
    'friendThreadProposal',
    'addParticipantProposal',
  };

  final SessionTurnStatus status;
  final SessionMessage ownerMessage;
  final SessionMessage? agentMessage;
  final List<SessionMessage>? searchResults;
  final MemoryProposal? memoryProposal;
  final FriendThreadProposal? friendThreadProposal;
  final AddParticipantProposal? addParticipantProposal;

  Map<String, Object?> toJson() => withOptionalFields(<String, Object?>{
    'status': status.wire,
    'ownerMessage': ownerMessage.toJson(),
    'agentMessage': agentMessage?.toJson(),
    'searchResults': searchResults
        ?.map((SessionMessage value) => value.toJson())
        .toList(growable: false),
    'memoryProposal': memoryProposal?.toJson(),
    'friendThreadProposal': friendThreadProposal?.toJson(),
    'addParticipantProposal': addParticipantProposal?.toJson(),
  });
}

/// Page of current-session messages with the transport-only opaque cursor for
/// older entries (C-027 `GET /owner-sessions/{ownerSessionId}/messages`).
class SessionMessagePage {
  const SessionMessagePage({required this.items, this.nextCursor});

  factory SessionMessagePage.fromJson(
    Object? json, {
    String path = 'sessionMessagePage',
    String? contractId,
  }) {
    final ContractReader reader = ContractReader(
      json,
      contractId: contractId ?? 'C-027',
      path: path,
      allowedKeys: const <String>{'items', 'nextCursor'},
    );
    return SessionMessagePage(
      items: reader.requiredList('items', SessionMessage.fromJson),
      nextCursor: reader.optionalString('nextCursor'),
    );
  }

  final List<SessionMessage> items;
  final String? nextCursor;

  Map<String, Object?> toJson() => withOptionalFields(<String, Object?>{
    'items': items
        .map((SessionMessage value) => value.toJson())
        .toList(growable: false),
    'nextCursor': nextCursor,
  });
}

/// Request body for C-025 `POST /owner-sessions`; an omitted or empty title is
/// defaulted by the Core Service from the first owner message.
class OwnerSessionCreateRequest {
  const OwnerSessionCreateRequest({this.title});

  final String? title;

  Map<String, Object?> toJson() {
    if (title != null && title!.length > 100) {
      failContract('C-025', 'title', 'Must be 100 characters or fewer.');
    }
    return withOptionalFields(<String, Object?>{'title': title});
  }
}

/// Request body for C-026 `PATCH /owner-sessions/{ownerSessionId}`. An empty
/// or cleared title is refused and the previous title stays.
class OwnerSessionRenameRequest {
  const OwnerSessionRenameRequest({required this.title});

  final String title;

  Map<String, Object?> toJson() {
    requireNonEmptyRequestString(
      title,
      contractId: 'C-026',
      field: 'title',
      maxLength: 100,
    );
    return <String, Object?>{'title': title};
  }
}

/// Request body for C-027 `POST /owner-sessions/{ownerSessionId}/messages`.
class OwnerSessionMessageRequest {
  const OwnerSessionMessageRequest({required this.body});

  final String body;

  Map<String, Object?> toJson() {
    if (body.length > 10000) {
      failContract('C-027', 'body', 'Must be 10000 characters or fewer.');
    }
    return <String, Object?>{'body': body};
  }
}
