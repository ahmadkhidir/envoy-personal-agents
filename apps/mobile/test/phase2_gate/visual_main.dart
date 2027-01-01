// Visual gallery entrypoint used only by the Phase 2 verification gate to
// render Phase 2 screens on the Android emulator at the declared targets.
//
// It is not part of the shipped app (lib/main.dart remains the production
// entrypoint). Each gallery case builds a real Phase 2 screen and controller
// over a deterministic in-memory Core Service transport.
import 'dart:async';

import 'package:envoy/app/app_localizations.dart';
import 'package:envoy/core/contracts/contracts.dart';
import 'package:envoy/core/network/network.dart';
import 'package:envoy/core/offline/offline.dart';
import 'package:envoy/core/providers.dart';
import 'package:envoy/features/agent_controls/agent_controls.dart';
import 'package:envoy/features/approvals/approvals.dart';
import 'package:envoy/features/memory/memory.dart';
import 'package:envoy/features/profile/profile.dart';
import 'package:envoy/features/sessions/owner_session/owner_session.dart';
import 'package:envoy/features/sessions/owner_sessions/owner_sessions.dart';
import 'package:envoy/l10n/l10n.dart';
import 'package:envoy/theme/theme.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart' hide Notification;

import '../core/network/fake_core_transport.dart';

Map<String, Object?> _profileJson({
  String availabilityText = 'Weeknight evenings and weekend mornings.',
  String preferencesText = 'Keep plans short and confirm by message first.',
  String boundariesText = 'Never share my home address without asking me.',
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

class _Bundle {
  _Bundle({
    ConnectionStatus connection = ConnectionStatus.online,
    InMemoryOfflineCacheStore? store,
  }) : connectivity = ManualConnectivityMonitor(initial: connection),
       offlineStore = store ?? InMemoryOfflineCacheStore() {
    transport = FakeCoreTransport();
    final CoreSessionManager sessionManager = CoreSessionManager(
      initialSession: CoreSession(
        accessToken: 'access-visual-gate',
        refreshToken: 'refresh-visual-gate',
        expiresAt: DateTime.utc(2027),
        accountSession: AccountSession.fromJson(sessionJson()),
      ),
    );
    client = CoreServiceClient(
      baseUri: Uri.parse('https://api.visual.test'),
      transport: transport,
      sessionManager: sessionManager,
      correlationIdGenerator: () => 'corr-visual-gate',
    );
    cache = OfflineCache(store: offlineStore);
  }

  late final FakeCoreTransport transport;
  late final CoreServiceClient client;
  final ManualConnectivityMonitor connectivity;
  final InMemoryOfflineCacheStore offlineStore;
  late final OfflineCache cache;
}

class _VisualHost extends StatefulWidget {
  const _VisualHost({
    required this.bundle,
    required this.child,
    this.actions = const <Future<void> Function()>[],
  });

  final _Bundle bundle;
  final Widget child;
  final List<Future<void> Function()> actions;

  @override
  State<_VisualHost> createState() => _VisualHostState();
}

class _VisualHostState extends State<_VisualHost> {
  @override
  void initState() {
    super.initState();
    if (widget.actions.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((Duration _) async {
        for (final Future<void> Function() action in widget.actions) {
          await Future<void>.delayed(const Duration(milliseconds: 350));
          if (mounted) {
            await action();
          }
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return ProviderScope(
      overrides: [
        coreServiceClientProvider.overrideWithValue(widget.bundle.client),
        connectivityMonitorProvider.overrideWithValue(
          widget.bundle.connectivity,
        ),
        offlineCacheProvider.overrideWithValue(widget.bundle.cache),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: EnvoyTheme.light(),
        darkTheme: EnvoyTheme.dark(),
        themeMode: ThemeMode.system,
        supportedLocales: envoySupportedLocales,
        localizationsDelegates: appLocalizationsDelegates,
        home: widget.child,
      ),
    );
  }
}

void _tapElement(Element element) {
  final RenderObject? renderObject = element.renderObject;
  if (renderObject is! RenderBox || !renderObject.hasSize) {
    return;
  }
  final Offset center = renderObject.localToGlobal(
    renderObject.size.center(Offset.zero),
  );
  GestureBinding.instance.handlePointerEvent(PointerDownEvent(position: center));
  GestureBinding.instance.handlePointerEvent(PointerUpEvent(position: center));
}

Future<void> _tapKey(String key) async {
  final Element? root = WidgetsBinding.instance.rootElement;
  if (root == null) {
    return;
  }
  Element? target;
  void visit(Element element) {
    if (target != null) {
      return;
    }
    if (element.widget.key == ValueKey<String>(key)) {
      target = element;
      return;
    }
    element.visitChildren(visit);
  }

  visit(root);
  final Element? found = target;
  if (found != null) {
    _tapElement(found);
    await Future<void>.delayed(const Duration(milliseconds: 350));
  }
}

class _VisualCase {
  const _VisualCase(this.label, this.builder);

  final String label;
  final Future<Widget> Function() builder;
}

Future<Widget> _screen2Loaded() async {
  final _Bundle bundle = _Bundle();
  final OwnerSessionsController controller = OwnerSessionsController(
    coreClient: bundle.client,
    connectivityMonitor: bundle.connectivity,
    offlineCache: bundle.cache,
  );
  bundle.transport.enqueueJson(200, body: <String, Object?>{
    'items': <Object?>[
      ownerSessionJson(
        id: 'os_1',
        title: 'Weekend plans',
        previewText: 'Let us plan Saturday.',
      ),
      ownerSessionJson(
        id: 'os_2',
        title: 'Gift ideas for Sam',
        previewText: 'I have a few ideas.',
      ),
    ],
  });
  await controller.initialize();
  return _VisualHost(
    bundle: bundle,
    child: OwnerSessionsScreen(
      controller: controller,
      onNavigate: (String _) {},
    ),
  );
}

Future<Widget> _screen2Empty() async {
  final _Bundle bundle = _Bundle();
  final OwnerSessionsController controller = OwnerSessionsController(
    coreClient: bundle.client,
    connectivityMonitor: bundle.connectivity,
    offlineCache: bundle.cache,
  );
  bundle.transport.enqueueJson(200, body: <String, Object?>{'items': <Object?>[]});
  await controller.initialize();
  return _VisualHost(
    bundle: bundle,
    child: OwnerSessionsScreen(
      controller: controller,
      onNavigate: (String _) {},
    ),
  );
}

Future<Widget> _screen2Offline() async {
  final InMemoryOfflineCacheStore store = InMemoryOfflineCacheStore();
  final _Bundle online = _Bundle(store: store);
  final OwnerSessionsController onlineController = OwnerSessionsController(
    coreClient: online.client,
    connectivityMonitor: online.connectivity,
    offlineCache: online.cache,
  );
  online.transport.enqueueJson(200, body: <String, Object?>{
    'items': <Object?>[
      ownerSessionJson(id: 'os_1', title: 'Weekend plans'),
    ],
  });
  await onlineController.initialize();
  final _Bundle offline = _Bundle(
    connection: ConnectionStatus.offline,
    store: store,
  );
  final OwnerSessionsController controller = OwnerSessionsController(
    coreClient: offline.client,
    connectivityMonitor: offline.connectivity,
    offlineCache: offline.cache,
  );
  await controller.initialize();
  return _VisualHost(
    bundle: offline,
    child: OwnerSessionsScreen(
      controller: controller,
      onNavigate: (String _) {},
    ),
  );
}

Future<Widget> _screen2DeleteConfirm() async {
  final _Bundle bundle = _Bundle();
  final OwnerSessionsController controller = OwnerSessionsController(
    coreClient: bundle.client,
    connectivityMonitor: bundle.connectivity,
    offlineCache: bundle.cache,
  );
  bundle.transport.enqueueJson(200, body: <String, Object?>{
    'items': <Object?>[
      ownerSessionJson(id: 'os_1', title: 'Weekend plans'),
    ],
  });
  await controller.initialize();
  return _VisualHost(
    bundle: bundle,
    actions: <Future<void> Function()>[
      () => _tapKey('owner-session-delete-os_1'),
    ],
    child: OwnerSessionsScreen(
      controller: controller,
      onNavigate: (String _) {},
    ),
  );
}

Future<Widget> _screen3Conversation() async {
  final _Bundle bundle = _Bundle();
  final OwnerSessionController controller = OwnerSessionController(
    coreClient: bundle.client,
    sessionId: 'os_1',
    connectivityMonitor: bundle.connectivity,
    offlineCache: bundle.cache,
  );
  bundle.transport.enqueueJson(
    200,
    body: ownerSessionJson(
      id: 'os_1',
      title: 'Weekend plans',
      previewText: 'I can suggest a quiet place.',
    ),
  );
  bundle.transport.enqueueJson(200, body: <String, Object?>{
    'items': <Object?>[
      sessionMessageJson(
        id: 'sm_1',
        ownerSessionId: 'os_1',
        body: 'Plan a dinner for Saturday with a quiet table.',
      ),
      sessionMessageJson(
        id: 'sm_2',
        ownerSessionId: 'os_1',
        senderKind: 'personalAgent',
        senderAccountId: 'acc_1',
        senderPersonalAgentId: 'pa_1',
        body:
            'Acting personal agent (AI) · pa_1\n\n'
            'I can suggest a quiet place and send a draft for you to confirm.',
      ),
    ],
  });
  await controller.initialize();
  return _VisualHost(
    bundle: bundle,
    child: OwnerSessionScreen(
      sessionId: 'os_1',
      controller: controller,
      onNavigate: (String _) {},
    ),
  );
}

Future<Widget> _screen3MemoryPrompt() async {
  final _Bundle bundle = _Bundle();
  final OwnerSessionController controller = OwnerSessionController(
    coreClient: bundle.client,
    sessionId: 'os_1',
    connectivityMonitor: bundle.connectivity,
    offlineCache: bundle.cache,
  );
  bundle.transport.enqueueJson(200, body: ownerSessionJson(id: 'os_1'));
  bundle.transport.enqueueJson(200, body: <String, Object?>{'items': <Object?>[]});
  await controller.initialize();
  controller.updateComposerDraft('Remember this');
  bundle.transport.enqueueJson(
    201,
    body: sessionTurnResultJson(
      ownerSessionId: 'os_1',
      ownerMessage: sessionMessageJson(
        id: 'sm_owner',
        ownerSessionId: 'os_1',
        body: 'Remember this',
      ),
      agentMessage: sessionMessageJson(
        id: 'sm_agent',
        ownerSessionId: 'os_1',
        senderKind: 'personalAgent',
        senderAccountId: 'acc_1',
        senderPersonalAgentId: 'pa_1',
        body: 'I will remember that if you confirm it.',
      ),
      memoryProposal: memoryProposalJson(),
    ),
  );
  await controller.submitTurn();
  bundle.transport.enqueueJson(500, body: errorJson());
  await controller.saveMemory();
  return _VisualHost(
    bundle: bundle,
    child: OwnerSessionScreen(
      sessionId: 'os_1',
      controller: controller,
      onNavigate: (String _) {},
    ),
  );
}

Future<Widget> _screen3Offline() async {
  final InMemoryOfflineCacheStore store = InMemoryOfflineCacheStore();
  final _Bundle online = _Bundle(store: store);
  final OwnerSessionController onlineController = OwnerSessionController(
    coreClient: online.client,
    sessionId: 'os_1',
    connectivityMonitor: online.connectivity,
    offlineCache: online.cache,
  );
  online.transport.enqueueJson(200, body: ownerSessionJson(id: 'os_1'));
  online.transport.enqueueJson(200, body: <String, Object?>{
    'items': <Object?>[
      sessionMessageJson(
        id: 'sm_1',
        ownerSessionId: 'os_1',
        body: 'Cached owner message from this session.',
      ),
      sessionMessageJson(
        id: 'sm_2',
        ownerSessionId: 'os_1',
        senderKind: 'personalAgent',
        senderAccountId: 'acc_1',
        senderPersonalAgentId: 'pa_1',
        body: 'Cached agent reply.',
      ),
    ],
  });
  await onlineController.initialize();
  final _Bundle offline = _Bundle(
    connection: ConnectionStatus.offline,
    store: store,
  );
  final OwnerSessionController controller = OwnerSessionController(
    coreClient: offline.client,
    sessionId: 'os_1',
    connectivityMonitor: offline.connectivity,
    offlineCache: offline.cache,
  );
  await controller.initialize();
  controller.updateComposerDraft('Kept offline draft');
  return _VisualHost(
    bundle: offline,
    child: OwnerSessionScreen(
      sessionId: 'os_1',
      controller: controller,
      onNavigate: (String _) {},
    ),
  );
}

Map<String, Object?> _friendGroupView() => <String, Object?>{
  'friendGroup': <String, Object?>{
    'id': 'fg_1',
    'ownerAccountId': 'acc_1',
    'name': 'Weekend crew',
    'createdAt': '2026-12-29T09:00:00.000Z',
    'updatedAt': '2026-12-29T09:00:00.000Z',
  },
  'members': <Object?>[],
};

void _enqueueControlsLoad(_Bundle bundle, {required bool withRule}) {
  bundle.transport.enqueueJson(200, body: <String, Object?>{
    'items': <Object?>[
      if (withRule)
        policyRuleJson(
          id: 'pr_broad',
          actionCategory: 'messaging',
          scopeType: 'allFriends',
          effect: 'allow',
        ),
    ],
  });
  bundle.transport.enqueueJson(
    200,
    body: responseDesignJson(instructionText: 'Keep replies short.'),
  );
  bundle.transport.enqueueJson(
    200,
    body: accountJson(spendLimitMinor: 5000, spendCurrency: 'USD'),
  );
  bundle.transport.enqueueJson(
    200,
    body: <String, Object?>{'items': <Object?>[]},
  );
  bundle.transport.enqueueJson(
    200,
    body: <String, Object?>{
      'items': <Object?>[_friendGroupView()],
    },
  );
}

Future<Widget> _screen6Loaded() async {
  final _Bundle bundle = _Bundle();
  final AgentControlsController controller = AgentControlsController(
    coreClient: bundle.client,
    connectivityMonitor: bundle.connectivity,
    offlineCache: bundle.cache,
  );
  _enqueueControlsLoad(bundle, withRule: true);
  await controller.initialize();
  return _VisualHost(
    bundle: bundle,
    child: AgentControlsScreen(
      controller: controller,
      onNavigate: (String _) {},
    ),
  );
}

Future<Widget> _screen6Conflict() async {
  final _Bundle bundle = _Bundle();
  final AgentControlsController controller = AgentControlsController(
    coreClient: bundle.client,
    connectivityMonitor: bundle.connectivity,
    offlineCache: bundle.cache,
  );
  _enqueueControlsLoad(bundle, withRule: true);
  await controller.initialize();
  controller.openCreateRule();
  controller.setRuleScopeType(PolicyScopeType.friendGroup);
  controller.setRuleScopeFriendGroupId('fg_1');
  controller.setRuleEffect(PolicyEffect.deny);
  bundle.transport.enqueueJson(
    200,
    body: policyRuleValidationJson(
      conflicts: <Object?>[
        <String, Object?>{
          'broaderRule': policyRuleJson(
            id: 'pr_broad',
            actionCategory: 'messaging',
            scopeType: 'allFriends',
            effect: 'allow',
          ),
          'narrowerRule': policyRuleJson(
            id: 'pr_new',
            actionCategory: 'messaging',
            scopeType: 'friendGroup',
            scopeFriendGroupId: 'fg_1',
            effect: 'deny',
          ),
        },
      ],
    ),
  );
  await controller.submitRule();
  bundle.transport.enqueueJson(
    201,
    body: policyRuleJson(
      id: 'pr_new',
      actionCategory: 'messaging',
      scopeType: 'friendGroup',
      scopeFriendGroupId: 'fg_1',
      effect: 'deny',
    ),
  );
  await controller.confirmConflictedRule();
  return _VisualHost(
    bundle: bundle,
    child: AgentControlsScreen(
      controller: controller,
      onNavigate: (String _) {},
    ),
  );
}

Future<Widget> _screen7List() async {
  final _Bundle bundle = _Bundle();
  final MemoryController controller = MemoryController(
    coreClient: bundle.client,
    connectivityMonitor: bundle.connectivity,
    offlineCache: bundle.cache,
  );
  bundle.transport.enqueueJson(200, body: <String, Object?>{
    'items': <Object?>[
      confirmedMemoryJson(
        id: 'cm_1',
        label: 'Dinner preference',
        detailText: 'Prefers vegetarian restaurants.',
      ),
      confirmedMemoryJson(
        id: 'cm_2',
        label: 'Tea order',
        detailText: 'Oat milk flat white.',
      ),
    ],
  });
  await controller.initialize();
  return _VisualHost(
    bundle: bundle,
    child: MemoryScreen(controller: controller, onNavigate: (String _) {}),
  );
}

Future<Widget> _screen7DeleteConfirm() async {
  final _Bundle bundle = _Bundle();
  final MemoryController controller = MemoryController(
    coreClient: bundle.client,
    connectivityMonitor: bundle.connectivity,
    offlineCache: bundle.cache,
  );
  bundle.transport.enqueueJson(200, body: <String, Object?>{
    'items': <Object?>[
      confirmedMemoryJson(
        id: 'cm_1',
        label: 'Dinner preference',
        detailText: 'Prefers vegetarian restaurants.',
      ),
    ],
  });
  await controller.initialize();
  return _VisualHost(
    bundle: bundle,
    actions: <Future<void> Function()>[
      () => _tapKey('memory-delete-cm_1'),
    ],
    child: MemoryScreen(controller: controller, onNavigate: (String _) {}),
  );
}

Future<Widget> _screen7Offline() async {
  final InMemoryOfflineCacheStore store = InMemoryOfflineCacheStore();
  final _Bundle online = _Bundle(store: store);
  final MemoryController onlineController = MemoryController(
    coreClient: online.client,
    connectivityMonitor: online.connectivity,
    offlineCache: online.cache,
  );
  online.transport.enqueueJson(200, body: <String, Object?>{
    'items': <Object?>[
      confirmedMemoryJson(
        id: 'cm_1',
        label: 'Dinner preference',
        detailText: 'Prefers vegetarian restaurants.',
      ),
    ],
  });
  await onlineController.initialize();
  final _Bundle offline = _Bundle(
    connection: ConnectionStatus.offline,
    store: store,
  );
  final MemoryController controller = MemoryController(
    coreClient: offline.client,
    connectivityMonitor: offline.connectivity,
    offlineCache: offline.cache,
  );
  await controller.initialize();
  return _VisualHost(
    bundle: offline,
    child: MemoryScreen(controller: controller, onNavigate: (String _) {}),
  );
}

Map<String, Object?> _approvalView() => approvalRequestViewJson(
  approvalRequest: approvalRequestJson(
    id: 'ar_1',
    actionSummary: 'Buy two concert tickets.',
    counterpartyLabel: 'Ticket seller',
    amountMinor: 12000,
    amountCurrency: 'USD',
    approvalReason: 'overSpendLimit',
    ownerSessionId: 'os_1',
  ),
  requester: personalAgentActorJson(ownerDisplayName: 'Maya'),
  sourceAvailable: true,
);

Future<Widget> _screen8PendingList() async {
  final _Bundle bundle = _Bundle();
  final ApprovalsController controller = ApprovalsController(
    coreClient: bundle.client,
    connectivityMonitor: bundle.connectivity,
    offlineCache: bundle.cache,
  );
  bundle.transport.enqueueJson(
    200,
    body: approvalPageJson(items: <Object?>[_approvalView()], pendingCount: 1),
  );
  await controller.initialize();
  return _VisualHost(
    bundle: bundle,
    child: ApprovalsScreen(controller: controller, onNavigate: (String _) {}),
  );
}

Future<Widget> _screen8Overlay() async {
  final _Bundle bundle = _Bundle();
  final ApprovalsController controller = ApprovalsController(
    coreClient: bundle.client,
    connectivityMonitor: bundle.connectivity,
    offlineCache: bundle.cache,
  );
  bundle.transport.enqueueJson(
    200,
    body: approvalPageJson(items: <Object?>[_approvalView()], pendingCount: 1),
  );
  await controller.initialize();
  bundle.transport.enqueueJson(200, body: _approvalView());
  return _VisualHost(
    bundle: bundle,
    actions: <Future<void> Function()>[
      () => _tapKey('approval-ar_1'),
    ],
    child: ApprovalsScreen(controller: controller, onNavigate: (String _) {}),
  );
}

Future<Widget> _screen14Loaded() async {
  final _Bundle bundle = _Bundle();
  final ProfileController controller = ProfileController(
    coreClient: bundle.client,
    connectivityMonitor: bundle.connectivity,
    offlineCache: bundle.cache,
  );
  bundle.transport.enqueueJson(200, body: _profileJson());
  await controller.initialize();
  return _VisualHost(
    bundle: bundle,
    child: OwnerProfileScreen(
      controller: controller,
      onNavigate: (String _) {},
    ),
  );
}

Future<Widget> _screen14Empty() async {
  final _Bundle bundle = _Bundle();
  final ProfileController controller = ProfileController(
    coreClient: bundle.client,
    connectivityMonitor: bundle.connectivity,
    offlineCache: bundle.cache,
  );
  bundle.transport.enqueueJson(
    200,
    body: _profileJson(
      availabilityText: '',
      preferencesText: '',
      boundariesText: '',
    ),
  );
  await controller.initialize();
  return _VisualHost(
    bundle: bundle,
    child: OwnerProfileScreen(
      controller: controller,
      onNavigate: (String _) {},
    ),
  );
}

const List<_VisualCase> _cases = <_VisualCase>[
  _VisualCase('screen2-loaded', _screen2Loaded),
  _VisualCase('screen2-empty', _screen2Empty),
  _VisualCase('screen2-offline', _screen2Offline),
  _VisualCase('screen2-deleteConfirm', _screen2DeleteConfirm),
  _VisualCase('screen3-conversation', _screen3Conversation),
  _VisualCase('screen3-memoryPromptError', _screen3MemoryPrompt),
  _VisualCase('screen3-offline', _screen3Offline),
  _VisualCase('screen6-loaded', _screen6Loaded),
  _VisualCase('screen6-conflict', _screen6Conflict),
  _VisualCase('screen7-list', _screen7List),
  _VisualCase('screen7-deleteConfirm', _screen7DeleteConfirm),
  _VisualCase('screen7-offline', _screen7Offline),
  _VisualCase('screen8-pendingList', _screen8PendingList),
  _VisualCase('screen8-overlay', _screen8Overlay),
  _VisualCase('screen14-loaded', _screen14Loaded),
  _VisualCase('screen14-empty', _screen14Empty),
];

class _VisualGallery extends StatefulWidget {
  const _VisualGallery();

  @override
  State<_VisualGallery> createState() => _VisualGalleryState();
}

class _VisualGalleryState extends State<_VisualGallery> {
  int _index = 0;
  Widget? _current;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _load(0);
  }

  Future<void> _load(int index) async {
    _index = index;
    final _VisualCase visualCase = _cases[index];
    final Widget widget = await visualCase.builder();
    if (!mounted || _index != index) {
      return;
    }
    setState(() {
      _current = KeyedSubtree(
        key: ValueKey<String>('gallery-case-$index-${visualCase.label}'),
        child: widget,
      );
    });
    WidgetsBinding.instance.addPostFrameCallback((Duration _) async {
      await Future<void>.delayed(const Duration(milliseconds: 1100));
      if (!mounted || _index != index) {
        return;
      }
      debugPrint(
        'GATE_VISUAL_READY index=$index total=${_cases.length} label=${visualCase.label}',
      );
      _timer = Timer(const Duration(milliseconds: 2400), () {
        if (!mounted) {
          return;
        }
        _load((index + 1) % _cases.length);
      });
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return _current ?? const SizedBox.shrink();
  }
}

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const _VisualGallery());
}
