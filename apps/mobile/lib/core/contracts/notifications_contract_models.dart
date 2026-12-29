/// Domain models and request payloads for Phase 1 Notification, Device, and
/// Safety contracts: C-050 through C-054 (`docs/Envoy/features/FEAT-013.md`).
library;

import 'contract_enums.dart';
import 'contract_validation.dart';

/// One owner-visible notification (`docs/Envoy/schema.md` Notification;
/// C-050, C-051). Never carries source message bodies.
class Notification {
  const Notification({
    required this.id,
    required this.accountId,
    required this.kind,
    required this.summary,
    required this.createdAt,
    this.actingPersonalAgentId,
    this.friendshipId,
    this.friendThreadId,
    this.approvalRequestId,
    this.connectedActionId,
    this.safetyReportId,
    this.readAt,
  });

  factory Notification.fromJson(
    Object? json, {
    String path = 'notification',
    String? contractId,
  }) {
    final ContractReader reader = ContractReader(
      json,
      contractId: contractId ?? 'C-050',
      path: path,
      allowedKeys: _keys,
    );
    return Notification(
      id: reader.requiredString('id'),
      accountId: reader.requiredString('accountId'),
      kind: reader.requiredEnum('kind', NotificationKind.byWire),
      summary: reader.requiredString('summary', maxLength: 500),
      actingPersonalAgentId: reader.optionalString('actingPersonalAgentId'),
      friendshipId: reader.optionalString('friendshipId'),
      friendThreadId: reader.optionalString('friendThreadId'),
      approvalRequestId: reader.optionalString('approvalRequestId'),
      connectedActionId: reader.optionalString('connectedActionId'),
      safetyReportId: reader.optionalString('safetyReportId'),
      readAt: reader.optionalDateTime('readAt'),
      createdAt: reader.requiredDateTime('createdAt'),
    );
  }

  static const Set<String> _keys = <String>{
    'id',
    'accountId',
    'kind',
    'summary',
    'actingPersonalAgentId',
    'friendshipId',
    'friendThreadId',
    'approvalRequestId',
    'connectedActionId',
    'safetyReportId',
    'readAt',
    'createdAt',
  };

  final String id;
  final String accountId;
  final NotificationKind kind;
  final String summary;
  final String? actingPersonalAgentId;
  final String? friendshipId;
  final String? friendThreadId;
  final String? approvalRequestId;
  final String? connectedActionId;
  final String? safetyReportId;
  final DateTime? readAt;
  final DateTime createdAt;

  Map<String, Object?> toJson() => withOptionalFields(<String, Object?>{
    'id': id,
    'accountId': accountId,
    'kind': kind.wire,
    'summary': summary,
    'actingPersonalAgentId': actingPersonalAgentId,
    'friendshipId': friendshipId,
    'friendThreadId': friendThreadId,
    'approvalRequestId': approvalRequestId,
    'connectedActionId': connectedActionId,
    'safetyReportId': safetyReportId,
    'readAt': readAt == null ? null : formatContractDateTime(readAt!),
    'createdAt': formatContractDateTime(createdAt),
  });
}

/// Page of notifications plus the transport-only unread badge count
/// (C-050).
class NotificationPage {
  const NotificationPage({
    required this.items,
    required this.unreadCount,
    this.nextCursor,
  });

  factory NotificationPage.fromJson(
    Object? json, {
    String path = 'notificationPage',
    String? contractId,
  }) {
    final ContractReader reader = ContractReader(
      json,
      contractId: contractId ?? 'C-050',
      path: path,
      allowedKeys: const <String>{'items', 'nextCursor', 'unreadCount'},
    );
    return NotificationPage(
      items: reader.requiredList('items', Notification.fromJson),
      nextCursor: reader.optionalString('nextCursor'),
      unreadCount: reader.requiredInt('unreadCount', minimum: 0),
    );
  }

  final List<Notification> items;
  final String? nextCursor;
  final int unreadCount;

  Map<String, Object?> toJson() => withOptionalFields(<String, Object?>{
    'items': items
        .map((Notification value) => value.toJson())
        .toList(growable: false),
    'nextCursor': nextCursor,
    'unreadCount': unreadCount,
  });
}

/// Mobile projection of DeviceRegistration omitting `pushToken`
/// (`docs/Envoy/schema.md` DeviceRegistration; C-052, C-053).
class DeviceRegistrationView {
  const DeviceRegistrationView({
    required this.id,
    required this.accountId,
    required this.platform,
    required this.status,
    required this.createdAt,
    required this.updatedAt,
  });

  factory DeviceRegistrationView.fromJson(
    Object? json, {
    String path = 'deviceRegistration',
    String? contractId,
  }) {
    final ContractReader reader = ContractReader(
      json,
      contractId: contractId ?? 'C-052',
      path: path,
      allowedKeys: _keys,
    );
    return DeviceRegistrationView(
      id: reader.requiredString('id'),
      accountId: reader.requiredString('accountId'),
      platform: reader.requiredEnum('platform', Platform.byWire),
      status: reader.requiredEnum('status', DeviceRegistrationStatus.byWire),
      createdAt: reader.requiredDateTime('createdAt'),
      updatedAt: reader.requiredDateTime('updatedAt'),
    );
  }

  static const Set<String> _keys = <String>{
    'id',
    'accountId',
    'platform',
    'status',
    'createdAt',
    'updatedAt',
  };

  final String id;
  final String accountId;
  final Platform platform;
  final DeviceRegistrationStatus status;
  final DateTime createdAt;
  final DateTime updatedAt;

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'accountId': accountId,
    'platform': platform.wire,
    'status': status.wire,
    'createdAt': formatContractDateTime(createdAt),
    'updatedAt': formatContractDateTime(updatedAt),
  };
}

/// One owner safety report (`docs/Envoy/schema.md` SafetyReport; C-054).
class SafetyReport {
  const SafetyReport({
    required this.id,
    required this.reporterAccountId,
    required this.status,
    required this.createdAt,
    this.reportedAccountId,
    this.reportedFriendshipId,
    this.reportedPersonalAgentId,
    this.reportedFriendThreadId,
    this.reportedThreadMessageId,
    this.reportedActionLogEntryId,
    this.reasonCode,
    this.descriptionText,
    this.closedAt,
  });

  factory SafetyReport.fromJson(
    Object? json, {
    String path = 'safetyReport',
    String? contractId,
  }) {
    final ContractReader reader = ContractReader(
      json,
      contractId: contractId ?? 'C-054',
      path: path,
      allowedKeys: _keys,
    );
    return SafetyReport(
      id: reader.requiredString('id'),
      reporterAccountId: reader.requiredString('reporterAccountId'),
      reportedAccountId: reader.optionalString('reportedAccountId'),
      reportedFriendshipId: reader.optionalString('reportedFriendshipId'),
      reportedPersonalAgentId: reader.optionalString('reportedPersonalAgentId'),
      reportedFriendThreadId: reader.optionalString('reportedFriendThreadId'),
      reportedThreadMessageId: reader.optionalString('reportedThreadMessageId'),
      reportedActionLogEntryId: reader.optionalString(
        'reportedActionLogEntryId',
      ),
      reasonCode: reader.optionalEnum('reasonCode', SafetyReportReason.byWire),
      descriptionText: reader.optionalString(
        'descriptionText',
        maxLength: 2000,
      ),
      status: reader.requiredEnum('status', SafetyReportStatus.byWire),
      createdAt: reader.requiredDateTime('createdAt'),
      closedAt: reader.optionalDateTime('closedAt'),
    );
  }

  static const Set<String> _keys = <String>{
    'id',
    'reporterAccountId',
    'reportedAccountId',
    'reportedFriendshipId',
    'reportedPersonalAgentId',
    'reportedFriendThreadId',
    'reportedThreadMessageId',
    'reportedActionLogEntryId',
    'reasonCode',
    'descriptionText',
    'status',
    'createdAt',
    'closedAt',
  };

  final String id;
  final String reporterAccountId;
  final String? reportedAccountId;
  final String? reportedFriendshipId;
  final String? reportedPersonalAgentId;
  final String? reportedFriendThreadId;
  final String? reportedThreadMessageId;
  final String? reportedActionLogEntryId;
  final SafetyReportReason? reasonCode;
  final String? descriptionText;
  final SafetyReportStatus status;
  final DateTime createdAt;
  final DateTime? closedAt;

  Map<String, Object?> toJson() => withOptionalFields(<String, Object?>{
    'id': id,
    'reporterAccountId': reporterAccountId,
    'reportedAccountId': reportedAccountId,
    'reportedFriendshipId': reportedFriendshipId,
    'reportedPersonalAgentId': reportedPersonalAgentId,
    'reportedFriendThreadId': reportedFriendThreadId,
    'reportedThreadMessageId': reportedThreadMessageId,
    'reportedActionLogEntryId': reportedActionLogEntryId,
    'reasonCode': reasonCode?.wire,
    'descriptionText': descriptionText,
    'status': status.wire,
    'createdAt': formatContractDateTime(createdAt),
    'closedAt': closedAt == null ? null : formatContractDateTime(closedAt!),
  });
}

/// Request body for C-052 `POST /devices`.
class DeviceRegistrationRequest {
  const DeviceRegistrationRequest({
    required this.platform,
    required this.pushToken,
  });

  final Platform platform;
  final String pushToken;

  Map<String, Object?> toJson() {
    if (pushToken.length > 500) {
      failContract('C-052', 'pushToken', 'Must be 500 characters or fewer.');
    }
    return <String, Object?>{'platform': platform.wire, 'pushToken': pushToken};
  }
}

/// Request body for C-054 `POST /safety-reports`.
class SafetyReportRequest {
  const SafetyReportRequest({
    this.reportedAccountId,
    this.reportedFriendshipId,
    this.reportedPersonalAgentId,
    this.reportedFriendThreadId,
    this.reportedThreadMessageId,
    this.reportedActionLogEntryId,
    this.reasonCode,
    this.descriptionText,
  });

  final String? reportedAccountId;
  final String? reportedFriendshipId;
  final String? reportedPersonalAgentId;
  final String? reportedFriendThreadId;
  final String? reportedThreadMessageId;
  final String? reportedActionLogEntryId;
  final SafetyReportReason? reasonCode;
  final String? descriptionText;

  Map<String, Object?> toJson() {
    if (descriptionText != null && descriptionText!.length > 2000) {
      failContract(
        'C-054',
        'descriptionText',
        'Must be 2000 characters or fewer.',
      );
    }
    return withOptionalFields(<String, Object?>{
      'reportedAccountId': reportedAccountId,
      'reportedFriendshipId': reportedFriendshipId,
      'reportedPersonalAgentId': reportedPersonalAgentId,
      'reportedFriendThreadId': reportedFriendThreadId,
      'reportedThreadMessageId': reportedThreadMessageId,
      'reportedActionLogEntryId': reportedActionLogEntryId,
      'reasonCode': reasonCode?.wire,
      'descriptionText': descriptionText,
    });
  }
}
