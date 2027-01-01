import 'dart:convert';

import 'package:envoy/core/network/network.dart';

import '../core/network/fake_core_transport.dart';

CoreHttpResponse phase2Json(int status, Object? body) {
  return CoreHttpResponse(
    statusCode: status,
    headers: const <String, String>{'content-type': 'application/json'},
    body: body == null ? '' : jsonEncode(body),
  );
}

CoreHttpResponse phase2NoContent() {
  return CoreHttpResponse(
    statusCode: 204,
    headers: const <String, String>{},
    body: '',
  );
}

CoreHttpResponse phase2Error(int status, {String code = 'request_failed'}) {
  return phase2Json(status, <String, Object?>{
    'code': code,
    'message': 'Phase 2 gate backend error ($status).',
  });
}

Map<String, Object?> _bodyOf(CoreHttpRequest request) {
  final String? raw = request.body;
  if (raw == null || raw.isEmpty) {
    return <String, Object?>{};
  }
  return Map<String, Object?>.from(jsonDecode(raw) as Map);
}

Map<String, Object?> phase2OwnerProfile({
  String availabilityText = 'Weekday evenings',
  String preferencesText = 'Short replies',
  String boundariesText = 'No purchases without asking',
}) {
  return <String, Object?>{
    'id': 'op_1',
    'accountId': 'acc_1',
    'availabilityText': availabilityText,
    'preferencesText': preferencesText,
    'boundariesText': boundariesText,
    'createdAt': '2026-12-29T09:00:00.000Z',
    'updatedAt': '2026-12-29T09:00:00.000Z',
  };
}

/// Stateful in-memory Phase 2 Core Service stub for full-app gate flows.
///
/// It answers C-025–C-027, C-035–C-038, C-043–C-044, and C-045–C-046 with
/// contract-valid payloads and mimics server-owned state: session title
/// defaulting, memory confirmation, policy conflict validation, controls
/// save, and approval decisions.
class Phase2GateBackend {
  Phase2GateBackend();

  final Map<String, Map<String, Object?>> sessions =
      <String, Map<String, Object?>>{};
  final List<Map<String, Object?>> messages = <Map<String, Object?>>[];
  final Map<String, Map<String, Object?>> memories =
      <String, Map<String, Object?>>{};
  final List<Map<String, Object?>> policyRules = <Map<String, Object?>>[];
  Map<String, Object?> responseDesign = responseDesignJson(
    instructionText: '',
  );
  Map<String, Object?> account = accountJson(
    spendLimitMinor: 5000,
    spendCurrency: 'USD',
  );
  Map<String, Object?> profile = phase2OwnerProfile();
  final List<Map<String, Object?>> approvals = <Map<String, Object?>>[];
  final List<Map<String, Object?>> friendGroups = <Map<String, Object?>>[];
  final List<Map<String, Object?>> friendships = <Map<String, Object?>>[];

  /// When set, the next C-027 turn returns this remembered-detail proposal.
  Map<String, Object?>? nextMemoryProposal;
  String nextAgentAnswer = 'I can help with that.';
  int _counter = 0;

  String _nextId(String prefix) => '${prefix}_${++_counter}';

  void seedApproval(Map<String, Object?> view) {
    approvals.add(view);
  }

  void seedRule(Map<String, Object?> rule) {
    policyRules.add(rule);
  }

  CoreHttpResponse? handle(CoreHttpRequest request) {
    final List<String> segments = request.uri.pathSegments;
    final String method = request.method.wire;
    if (segments.isEmpty) {
      return null;
    }
    if (segments.first != 'owner-sessions' &&
        segments.first != 'memories' &&
        segments.first != 'policy-rules' &&
        segments.first != 'response-design' &&
        segments.first != 'approvals' &&
        segments.first != 'account' &&
        segments.first != 'friendships' &&
        segments.first != 'friend-groups') {
      return null;
    }
    if (segments.first == 'account' &&
        segments.length > 1 &&
        segments[1] != 'profile') {
      // Let the shell harness answer legal, agent, and onboarding reads.
      return null;
    }
    if (segments.first == 'owner-sessions') {
      return _handleSessions(method, segments, request);
    }
    if (segments.first == 'memories') {
      return _handleMemories(method, segments, request);
    }
    if (segments.first == 'policy-rules') {
      return _handlePolicyRules(method, segments, request);
    }
    if (segments.first == 'response-design') {
      return _handleResponseDesign(method, request);
    }
    if (segments.first == 'approvals') {
      return _handleApprovals(method, segments, request);
    }
    if (segments.first == 'account') {
      return _handleAccount(method, segments, request);
    }
    if (segments.first == 'friendships') {
      return phase2Json(200, <String, Object?>{'items': friendships});
    }
    if (segments.first == 'friend-groups') {
      return phase2Json(200, <String, Object?>{'items': friendGroups});
    }
    return null;
  }

  CoreHttpResponse _handleSessions(
    String method,
    List<String> segments,
    CoreHttpRequest request,
  ) {
    if (segments.length == 1 && method == 'GET') {
      return phase2Json(200, <String, Object?>{
        'items': sessions.values
            .where((session) => session['status'] != 'deleted')
            .toList(growable: false),
      });
    }
    if (segments.length == 1 && method == 'POST') {
      final Map<String, Object?> body = _bodyOf(request);
      final String id = _nextId('os');
      final String title = (body['title'] as String?)?.trim() ?? '';
      final Map<String, Object?> session = ownerSessionJson(
        id: id,
        title: title,
        previewText: '',
      );
      sessions[id] = session;
      return phase2Json(201, session);
    }
    final String id = segments[1];
    final Map<String, Object?>? session = sessions[id];
    if (session == null) {
      return phase2Error(404, code: 'owner_session_not_found');
    }
    if (segments.length == 2 && method == 'GET') {
      return phase2Json(200, session);
    }
    if (segments.length == 2 && method == 'PATCH') {
      final Map<String, Object?> body = _bodyOf(request);
      final String title = (body['title'] as String? ?? '').trim();
      if (title.isEmpty) {
        return phase2Error(422, code: 'required_value_missing');
      }
      session['title'] = title;
      return phase2Json(200, session);
    }
    if (segments.length == 2 && method == 'DELETE') {
      session['status'] = 'deleted';
      session['deletedAt'] = '2026-12-30T09:00:00.000Z';
      return phase2Json(200, session);
    }
    if (segments.length == 3 && segments[2] == 'messages') {
      if (method == 'GET') {
        final String? q = request.uri.queryParameters['q']?.toLowerCase();
        final List<Map<String, Object?>> matched = messages
            .where((message) => message['ownerSessionId'] == id)
            .where(
              (message) =>
                  q == null ||
                  q.isEmpty ||
                  (message['body'] as String).toLowerCase().contains(q),
            )
            .toList(growable: false);
        return phase2Json(200, <String, Object?>{'items': matched});
      }
      if (method == 'POST') {
        final Map<String, Object?> body = _bodyOf(request);
        final String text = body['body'] as String;
        final Map<String, Object?> ownerMessage = sessionMessageJson(
          id: _nextId('sm'),
          ownerSessionId: id,
          senderKind: 'owner',
          body: text,
        );
        messages.add(ownerMessage);
        if ((session['title'] as String).trim().isEmpty) {
          final String title = text.trim();
          session['title'] = title.length > 100 ? title.substring(0, 100) : title;
        }
        final String agentText =
            'Acting personal agent (AI) · pa_1\n\n$nextAgentAnswer';
        final Map<String, Object?> agentMessage = sessionMessageJson(
          id: _nextId('sm'),
          ownerSessionId: id,
          senderKind: 'personalAgent',
          senderAccountId: 'acc_1',
          senderPersonalAgentId: 'pa_1',
          body: agentText,
        );
        messages.add(agentMessage);
        session['previewText'] = agentText.length > 200
            ? agentText.substring(0, 200)
            : agentText;
        final Map<String, Object?>? proposal = nextMemoryProposal;
        nextMemoryProposal = null;
        return phase2Json(
          201,
          sessionTurnResultJson(
            ownerSessionId: id,
            ownerMessage: ownerMessage,
            agentMessage: agentMessage,
            memoryProposal: proposal,
          ),
        );
      }
    }
    return phase2Error(404);
  }

  CoreHttpResponse _handleMemories(
    String method,
    List<String> segments,
    CoreHttpRequest request,
  ) {
    if (segments.length == 1 && method == 'GET') {
      final String status =
          request.uri.queryParameters['status'] ?? 'active';
      return phase2Json(200, <String, Object?>{
        'items': memories.values
            .where((memory) => memory['status'] == status)
            .toList(growable: false),
      });
    }
    if (segments.length == 1 && method == 'POST') {
      final Map<String, Object?> body = _bodyOf(request);
      final String id = _nextId('cm');
      final Map<String, Object?> memory = confirmedMemoryJson(
        id: id,
        label: (body['label'] as String).trim(),
        detailText: (body['detailText'] as String).trim(),
        sourceOwnerSessionId: body['sourceOwnerSessionId'] as String?,
      );
      memories[id] = memory;
      return phase2Json(201, memory);
    }
    if (segments.length == 2) {
      final String id = segments[1];
      final Map<String, Object?>? memory = memories[id];
      if (memory == null) {
        return phase2Error(404, code: 'memory_not_found');
      }
      if (method == 'PATCH') {
        final Map<String, Object?> body = _bodyOf(request);
        if (body['label'] != null) {
          memory['label'] = (body['label'] as String).trim();
        }
        if (body['detailText'] != null) {
          memory['detailText'] = (body['detailText'] as String).trim();
        }
        return phase2Json(200, memory);
      }
      if (method == 'DELETE') {
        memory['status'] = 'deleted';
        memory['deletedAt'] = '2026-12-30T09:30:00.000Z';
        return phase2Json(200, memory);
      }
    }
    return phase2Error(404);
  }

  int _scopeRank(String? scopeType) {
    return switch (scopeType) {
      'friend' => 0,
      'friendGroup' => 1,
      _ => 2,
    };
  }

  CoreHttpResponse _handlePolicyRules(
    String method,
    List<String> segments,
    CoreHttpRequest request,
  ) {
    if (segments.length == 1 && method == 'GET') {
      return phase2Json(200, <String, Object?>{'items': policyRules});
    }
    if (segments.length == 1 && method == 'POST') {
      final Map<String, Object?> body = _bodyOf(request);
      final Map<String, Object?> rule = policyRuleJson(
        id: _nextId('pr'),
        actionCategory: body['actionCategory'] as String,
        scopeType: body['scopeType'] as String,
        scopeAccountId: body['scopeAccountId'] as String?,
        scopeFriendGroupId: body['scopeFriendGroupId'] as String?,
        effect: body['effect'] as String,
      );
      policyRules.add(rule);
      return phase2Json(201, rule);
    }
    if (segments.length == 2 && segments[1] == 'validation' && method == 'POST') {
      final Map<String, Object?> body = _bodyOf(request);
      final String? candidateId = body['policyRuleId'] as String?;
      final String candidateAction = body['actionCategory'] as String;
      final String candidateScope = body['scopeType'] as String;
      final String candidateEffect = body['effect'] as String;
      final List<Object?> conflicts = <Object?>[];
      for (final Map<String, Object?> existing in policyRules) {
        if (candidateId != null && existing['id'] == candidateId) {
          continue;
        }
        if (existing['actionCategory'] != candidateAction ||
            existing['effect'] == candidateEffect) {
          continue;
        }
        final bool overlaps =
            candidateScope == 'allFriends' ||
            existing['scopeType'] == 'allFriends' ||
            (candidateScope == existing['scopeType'] &&
                ((candidateScope == 'friend' &&
                        body['scopeAccountId'] ==
                            existing['scopeAccountId']) ||
                    (candidateScope == 'friendGroup' &&
                        body['scopeFriendGroupId'] ==
                            existing['scopeFriendGroupId'])));
        if (!overlaps) {
          continue;
        }
        final Map<String, Object?> candidate = policyRuleJson(
          id: candidateId ?? 'pr_new',
          actionCategory: candidateAction,
          scopeType: candidateScope,
          scopeAccountId: body['scopeAccountId'] as String?,
          scopeFriendGroupId: body['scopeFriendGroupId'] as String?,
          effect: candidateEffect,
        );
        final int candidateRank = _scopeRank(candidateScope);
        final int existingRank = _scopeRank(existing['scopeType'] as String?);
        final bool candidateNarrower = candidateRank < existingRank;
        conflicts.add(<String, Object?>{
          'broaderRule': candidateNarrower ? existing : candidate,
          'narrowerRule': candidateNarrower ? candidate : existing,
        });
      }
      return phase2Json(200, policyRuleValidationJson(conflicts: conflicts));
    }
    if (segments.length == 2 && method == 'PATCH') {
      final String id = segments[1];
      final int index = policyRules.indexWhere((rule) => rule['id'] == id);
      if (index < 0) {
        return phase2Error(404, code: 'policy_rule_not_found');
      }
      final Map<String, Object?> body = _bodyOf(request);
      final Map<String, Object?> updated =
          Map<String, Object?>.from(policyRules[index]);
      for (final String key in <String>[
        'actionCategory',
        'scopeType',
        'scopeAccountId',
        'scopeFriendGroupId',
        'effect',
      ]) {
        if (body.containsKey(key)) {
          updated[key] = body[key];
        }
      }
      policyRules[index] = updated;
      return phase2Json(200, updated);
    }
    if (segments.length == 2 && method == 'DELETE') {
      final String id = segments[1];
      final int before = policyRules.length;
      policyRules.removeWhere((rule) => rule['id'] == id);
      if (policyRules.length == before) {
        return phase2Error(404, code: 'policy_rule_not_found');
      }
      return phase2NoContent();
    }
    return phase2Error(404);
  }

  CoreHttpResponse _handleResponseDesign(
    String method,
    CoreHttpRequest request,
  ) {
    if (method == 'GET') {
      return phase2Json(200, responseDesign);
    }
    if (method == 'PUT') {
      final Map<String, Object?> body = _bodyOf(request);
      responseDesign = responseDesignJson(
        id: responseDesign['id'] as String,
        instructionText: body['instructionText'] as String,
      );
      return phase2Json(200, responseDesign);
    }
    return phase2Error(404);
  }

  CoreHttpResponse _handleApprovals(
    String method,
    List<String> segments,
    CoreHttpRequest request,
  ) {
    int pendingCount() => approvals
        .where(
          (view) =>
              (view['approvalRequest'] as Map<String, Object?>)['status'] ==
              'pending',
        )
        .length;
    if (segments.length == 1 && method == 'GET') {
      final String? status = request.uri.queryParameters['status'];
      final List<Map<String, Object?>> items = approvals
          .where(
            (view) =>
                status == null ||
                (view['approvalRequest'] as Map<String, Object?>)['status'] ==
                    status,
          )
          .toList(growable: false);
      return phase2Json(200, <String, Object?>{
        'items': items,
        'pendingCount': pendingCount(),
      });
    }
    if (segments.length == 2) {
      final String id = segments[1];
      final int index = approvals.indexWhere(
        (view) => (view['approvalRequest'] as Map<String, Object?>)['id'] == id,
      );
      if (index < 0) {
        return phase2Error(404, code: 'approval_request_not_found');
      }
      if (method == 'GET') {
        return phase2Json(200, approvals[index]);
      }
      if (method == 'PATCH') {
        final Map<String, Object?> view = approvals[index];
        final Map<String, Object?> requestMap =
            Map<String, Object?>.from(
              view['approvalRequest'] as Map<String, Object?>,
            );
        if (requestMap['status'] != 'pending') {
          return phase2Error(409, code: 'approval_already_decided');
        }
        final Map<String, Object?> body = _bodyOf(request);
        final bool approve = body['decision'] == 'approve';
        requestMap['status'] = approve ? 'approved' : 'denied';
        requestMap['decidedAt'] = '2026-12-30T10:00:00.000Z';
        approvals[index] = <String, Object?>{
          ...view,
          'approvalRequest': requestMap,
        };
        return phase2Json(200, <String, Object?>{
          'approvalRequest': requestMap,
        });
      }
    }
    return phase2Error(404);
  }

  CoreHttpResponse _handleAccount(
    String method,
    List<String> segments,
    CoreHttpRequest request,
  ) {
    if (segments.length == 2 && segments[1] == 'profile') {
      if (method == 'GET') {
        return phase2Json(200, profile);
      }
      if (method == 'PUT') {
        final Map<String, Object?> body = _bodyOf(request);
        profile = phase2OwnerProfile(
          availabilityText: body['availabilityText'] as String,
          preferencesText: body['preferencesText'] as String,
          boundariesText: body['boundariesText'] as String,
        );
        return phase2Json(200, profile);
      }
    }
    if (segments.length == 1) {
      if (method == 'GET') {
        return phase2Json(200, account);
      }
      if (method == 'PATCH') {
        final Map<String, Object?> body = _bodyOf(request);
        final Map<String, Object?> updated = Map<String, Object?>.from(account);
        if (body.containsKey('spendLimitMinor')) {
          if (body['spendLimitMinor'] == null) {
            updated.remove('spendLimitMinor');
          } else {
            updated['spendLimitMinor'] = body['spendLimitMinor'];
          }
        }
        if (body.containsKey('spendCurrency')) {
          if (body['spendCurrency'] == null) {
            updated.remove('spendCurrency');
          } else {
            updated['spendCurrency'] = body['spendCurrency'];
          }
        }
        if (body.containsKey('displayName')) {
          updated['displayName'] = body['displayName'];
        }
        account = updated;
        return phase2Json(200, account);
      }
    }
    return phase2Error(404);
  }
}
