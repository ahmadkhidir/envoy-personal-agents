/// Domain models and request payloads for Phase 1 Friend contracts:
/// C-019 through C-024 (`docs/Envoy/features/FEAT-002.md`).
library;

import 'auth_contract_models.dart';
import 'contract_enums.dart';
import 'contract_validation.dart';

/// One mutual-friend relationship between two accounts (`docs/Envoy/schema.md`
/// Friendship; C-019 through C-022).
class Friendship {
  const Friendship({
    required this.id,
    required this.accountAId,
    required this.accountBId,
    required this.accountAConsentStatus,
    required this.accountBConsentStatus,
    required this.status,
    required this.createdAt,
    required this.updatedAt,
    this.blockedByAccountId,
  });

  factory Friendship.fromJson(
    Object? json, {
    String path = 'friendship',
    String? contractId,
  }) {
    final ContractReader reader = ContractReader(
      json,
      contractId: contractId ?? 'C-019',
      path: path,
      allowedKeys: _keys,
    );
    return Friendship(
      id: reader.requiredString('id'),
      accountAId: reader.requiredString('accountAId'),
      accountBId: reader.requiredString('accountBId'),
      accountAConsentStatus: reader.requiredEnum(
        'accountAConsentStatus',
        ConsentStatus.byWire,
      ),
      accountBConsentStatus: reader.requiredEnum(
        'accountBConsentStatus',
        ConsentStatus.byWire,
      ),
      blockedByAccountId: reader.optionalString('blockedByAccountId'),
      status: reader.requiredEnum('status', FriendshipStatus.byWire),
      createdAt: reader.requiredDateTime('createdAt'),
      updatedAt: reader.requiredDateTime('updatedAt'),
    );
  }

  static const Set<String> _keys = <String>{
    'id',
    'accountAId',
    'accountBId',
    'accountAConsentStatus',
    'accountBConsentStatus',
    'blockedByAccountId',
    'status',
    'createdAt',
    'updatedAt',
  };

  final String id;
  final String accountAId;
  final String accountBId;
  final ConsentStatus accountAConsentStatus;
  final ConsentStatus accountBConsentStatus;
  final String? blockedByAccountId;
  final FriendshipStatus status;
  final DateTime createdAt;
  final DateTime updatedAt;

  Map<String, Object?> toJson() => withOptionalFields(<String, Object?>{
    'id': id,
    'accountAId': accountAId,
    'accountBId': accountBId,
    'accountAConsentStatus': accountAConsentStatus.wire,
    'accountBConsentStatus': accountBConsentStatus.wire,
    'blockedByAccountId': blockedByAccountId,
    'status': status.wire,
    'createdAt': formatContractDateTime(createdAt),
    'updatedAt': formatContractDateTime(updatedAt),
  });
}

/// Transport-only projection of a Friendship with the other owner and side
/// (C-019 through C-022).
class FriendshipView {
  const FriendshipView({
    required this.friendship,
    required this.otherAccount,
    required this.direction,
  });

  factory FriendshipView.fromJson(
    Object? json, {
    String path = 'friendshipView',
    String? contractId,
  }) {
    final ContractReader reader = ContractReader(
      json,
      contractId: contractId ?? 'C-019',
      path: path,
      allowedKeys: const <String>{'friendship', 'otherAccount', 'direction'},
    );
    return FriendshipView(
      friendship: reader.requiredObject('friendship', Friendship.fromJson),
      otherAccount: reader.requiredObject(
        'otherAccount',
        AccountSummary.fromJson,
      ),
      direction: reader.requiredEnum('direction', FriendshipDirection.byWire),
    );
  }

  final Friendship friendship;
  final AccountSummary otherAccount;
  final FriendshipDirection direction;

  Map<String, Object?> toJson() => <String, Object?>{
    'friendship': friendship.toJson(),
    'otherAccount': otherAccount.toJson(),
    'direction': direction.wire,
  };
}

/// One owner-defined group of friend accounts (`docs/Envoy/schema.md`
/// FriendGroup; C-023, C-024).
class FriendGroup {
  const FriendGroup({
    required this.id,
    required this.ownerAccountId,
    required this.name,
    required this.createdAt,
    required this.updatedAt,
  });

  factory FriendGroup.fromJson(
    Object? json, {
    String path = 'friendGroup',
    String? contractId,
  }) {
    final ContractReader reader = ContractReader(
      json,
      contractId: contractId ?? 'C-023',
      path: path,
      allowedKeys: _keys,
    );
    return FriendGroup(
      id: reader.requiredString('id'),
      ownerAccountId: reader.requiredString('ownerAccountId'),
      name: reader.requiredString('name', maxLength: 50),
      createdAt: reader.requiredDateTime('createdAt'),
      updatedAt: reader.requiredDateTime('updatedAt'),
    );
  }

  static const Set<String> _keys = <String>{
    'id',
    'ownerAccountId',
    'name',
    'createdAt',
    'updatedAt',
  };

  final String id;
  final String ownerAccountId;
  final String name;
  final DateTime createdAt;
  final DateTime updatedAt;

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'ownerAccountId': ownerAccountId,
    'name': name,
    'createdAt': formatContractDateTime(createdAt),
    'updatedAt': formatContractDateTime(updatedAt),
  };
}

/// One membership of an account in one FriendGroup (`docs/Envoy/schema.md`
/// FriendGroupMember; C-023, C-024).
class FriendGroupMember {
  const FriendGroupMember({
    required this.id,
    required this.friendGroupId,
    required this.memberAccountId,
    required this.createdAt,
  });

  factory FriendGroupMember.fromJson(
    Object? json, {
    String path = 'friendGroupMember',
    String? contractId,
  }) {
    final ContractReader reader = ContractReader(
      json,
      contractId: contractId ?? 'C-023',
      path: path,
      allowedKeys: _keys,
    );
    return FriendGroupMember(
      id: reader.requiredString('id'),
      friendGroupId: reader.requiredString('friendGroupId'),
      memberAccountId: reader.requiredString('memberAccountId'),
      createdAt: reader.requiredDateTime('createdAt'),
    );
  }

  static const Set<String> _keys = <String>{
    'id',
    'friendGroupId',
    'memberAccountId',
    'createdAt',
  };

  final String id;
  final String friendGroupId;
  final String memberAccountId;
  final DateTime createdAt;

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'friendGroupId': friendGroupId,
    'memberAccountId': memberAccountId,
    'createdAt': formatContractDateTime(createdAt),
  };
}

/// One member row inside a C-023/C-024 `FriendGroupView`.
class FriendGroupMemberView {
  const FriendGroupMemberView({required this.membership, required this.member});

  factory FriendGroupMemberView.fromJson(
    Object? json, {
    String path = 'friendGroupMemberView',
    String? contractId,
  }) {
    final ContractReader reader = ContractReader(
      json,
      contractId: contractId ?? 'C-023',
      path: path,
      allowedKeys: const <String>{'membership', 'member'},
    );
    return FriendGroupMemberView(
      membership: reader.requiredObject(
        'membership',
        FriendGroupMember.fromJson,
      ),
      member: reader.requiredObject('member', AccountSummary.fromJson),
    );
  }

  final FriendGroupMember membership;
  final AccountSummary member;

  Map<String, Object?> toJson() => <String, Object?>{
    'membership': membership.toJson(),
    'member': member.toJson(),
  };
}

/// Transport-only projection of a FriendGroup with its member accounts
/// (C-023, C-024).
class FriendGroupView {
  const FriendGroupView({required this.friendGroup, required this.members});

  factory FriendGroupView.fromJson(
    Object? json, {
    String path = 'friendGroupView',
    String? contractId,
  }) {
    final ContractReader reader = ContractReader(
      json,
      contractId: contractId ?? 'C-023',
      path: path,
      allowedKeys: const <String>{'friendGroup', 'members'},
    );
    return FriendGroupView(
      friendGroup: reader.requiredObject('friendGroup', FriendGroup.fromJson),
      members: reader.requiredList('members', FriendGroupMemberView.fromJson),
    );
  }

  final FriendGroup friendGroup;
  final List<FriendGroupMemberView> members;

  Map<String, Object?> toJson() => <String, Object?>{
    'friendGroup': friendGroup.toJson(),
    'members': members
        .map((FriendGroupMemberView value) => value.toJson())
        .toList(growable: false),
  };
}

/// Request body for C-019 `POST /friendships`.
class FriendInviteRequest {
  const FriendInviteRequest({required this.email});

  final String email;

  Map<String, Object?> toJson() {
    if (!contractEmailPattern.hasMatch(email)) {
      failContract('C-019', 'email', 'Must be an email address.');
    }
    return <String, Object?>{'email': email};
  }
}

/// Request body for C-020 `POST /friendships/{friendshipId}/consent`.
class FriendshipConsentRequest {
  const FriendshipConsentRequest({required this.decision});

  final FriendshipConsentDecision decision;

  Map<String, Object?> toJson() => <String, Object?>{'decision': decision.wire};
}

/// Request body for C-023 `POST /friend-groups`.
class FriendGroupCreateRequest {
  const FriendGroupCreateRequest({
    required this.name,
    required this.memberAccountIds,
  });

  final String name;
  final List<String> memberAccountIds;

  Map<String, Object?> toJson() {
    if (name.length > 50) {
      failContract('C-023', 'name', 'Must be 50 characters or fewer.');
    }
    return <String, Object?>{
      'name': name,
      'memberAccountIds': List<String>.unmodifiable(memberAccountIds),
    };
  }
}

/// Request body for C-024 `PATCH /friend-groups/{friendGroupId}`. At least
/// one of [name] or [memberAccountIds] must be supplied.
class FriendGroupUpdateRequest {
  const FriendGroupUpdateRequest({this.name, this.memberAccountIds});

  final String? name;
  final List<String>? memberAccountIds;

  Map<String, Object?> toJson() {
    if (name == null && memberAccountIds == null) {
      failContract(
        'C-024',
        '(request)',
        'At least one of name or memberAccountIds must be supplied.',
      );
    }
    if (name != null && name!.length > 50) {
      failContract('C-024', 'name', 'Must be 50 characters or fewer.');
    }
    return <String, Object?>{
      if (name != null) 'name': name,
      if (memberAccountIds != null)
        'memberAccountIds': List<String>.unmodifiable(memberAccountIds!),
    };
  }
}
