import 'dart:async';

import 'package:envoy/core/network/network.dart';
import 'package:envoy/core/offline/offline.dart';
import 'package:envoy/features/sessions/owner_session/owner_session.dart';
import 'package:envoy/widgets/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/network/fake_core_transport.dart';
import 'owner_session_test_harness.dart';

const Size _defaultSurface = Size(430, 932);

Future<void> _pumpScreen(
  WidgetTester tester,
  OwnerSessionTestHarness harness, {
  Key? key,
  ValueChanged<String>? onNavigate,
  Size size = _defaultSurface,
  ThemeMode themeMode = ThemeMode.light,
  double textScale = 1.0,
  bool disableAnimations = true,
}) async {
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await pumpOwnerSessionSurface(
    tester,
    wrapOwnerSessionWidget(
      harness,
      OwnerSessionScreen(
        key: key,
        sessionId: harness.sessionId,
        controller: harness.controller,
        onNavigate: onNavigate,
      ),
      themeMode: themeMode,
      textScale: textScale,
      disableAnimations: disableAnimations,
    ),
    size: size,
  );
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.tap(finder);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 250));
}

Future<void> _enterText(WidgetTester tester, Finder finder, String text) async {
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.enterText(finder, text);
  await tester.pump();
}

TextField _innerTextField(WidgetTester tester, Key key) {
  return tester.widget<TextField>(
    find.descendant(of: find.byKey(key), matching: find.byType(TextField)),
  );
}

Text _textByKey(WidgetTester tester, Key key) {
  return tester.widget<Text>(find.byKey(key));
}

void main() {
  group('Screen 3 Owner Session /sessions/:id (FEAT-003, FEAT-010, C-026, C-027, '
      'C-043)', () {
    testWidgets(
      'loading state shows progress in the message region and no placeholder '
      'proposal controls',
      (WidgetTester tester) async {
        final OwnerSessionTestHarness harness = OwnerSessionTestHarness();
        addTearDown(harness.dispose);
        final Completer<CoreHttpResponse> gate = Completer<CoreHttpResponse>();
        harness.transport.handler = (CoreHttpRequest request, int _) =>
            gate.future;
        addTearDown(() {
          if (!gate.isCompleted) {
            gate.complete(
              ownerSessionJsonResponse(
                500,
                errorJson(code: 'error', message: 'failed'),
              ),
            );
          }
        });

        await _pumpScreen(tester, harness);

        expect(find.text('Owner Session'), findsOneWidget);
        expect(find.text('Loading this session…'), findsOneWidget);
        expect(find.byType(CircularProgressIndicator), findsOneWidget);
        expect(
          find.byKey(const ValueKey<String>('owner-session-composer')),
          findsNothing,
        );
        expect(find.textContaining('Join confirmation'), findsNothing);
        expect(find.textContaining('Add participant'), findsNothing);
      },
    );

    testWidgets(
      'empty session shows the goal prompt, composer, and no dead proposal '
      'controls, and navigates through the shell',
      (WidgetTester tester) async {
        final OwnerSessionTestHarness harness = OwnerSessionTestHarness();
        addTearDown(harness.dispose);
        await harness.loadInitial();
        final List<String> navigated = <String>[];
        await _pumpScreen(tester, harness, onNavigate: navigated.add);

        expect(find.text('Owner Session'), findsNothing);
        expect(
          find.descendant(
            of: find.byType(AppBar),
            matching: find.text('Weekend plans'),
          ),
          findsOneWidget,
        );
        expect(
          _textByKey(
            tester,
            const ValueKey<String>('owner-session-title'),
          ).data,
          'Weekend plans',
        );
        expect(
          find.text('State a goal for your personal agent'),
          findsOneWidget,
        );
        expect(
          find.text(
            'Tell your personal agent what you want to do. It answers here, '
            'searches this session only when you ask, and proposes details '
            'only if you confirm them.',
          ),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey<String>('owner-session-composer-field')),
          findsOneWidget,
        );
        expect(
          tester
              .widget<EnvoyIconButton>(
                find.byKey(const ValueKey<String>('owner-session-send')),
              )
              .onPressed,
          isNull,
        );
        expect(find.textContaining('Join confirmation'), findsNothing);
        expect(find.textContaining('Add participant'), findsNothing);

        await _tap(tester, find.byTooltip('Open navigation menu'));
        expect(find.text('Owner Sessions'), findsWidgets);
        expect(find.text('Friend Connections'), findsWidgets);
        expect(find.text('Approvals'), findsWidgets);
        expect(find.text('Action Log'), findsWidgets);
        expect(find.text('Notifications'), findsWidgets);
        expect(find.text('Settings'), findsWidgets);
        await _tap(
          tester,
          find.descendant(
            of: find.byType(Drawer),
            matching: find.text('Settings'),
          ),
        );
        expect(navigated.last, '/settings');
      },
    );

    testWidgets(
      'conversation renders owner and personal-agent disclosure with AI '
      'marker visible and screen-reader announced',
      (WidgetTester tester) async {
        final OwnerSessionTestHarness harness = OwnerSessionTestHarness();
        addTearDown(harness.dispose);
        await harness.loadInitial(
          messages: <Map<String, Object?>>[
            sessionMessageJson(
              id: 'sm_owner',
              body: 'Can you plan Saturday dinner?',
            ),
            sessionMessageJson(
              id: 'sm_agent',
              senderKind: 'personalAgent',
              senderAccountId: 'acc_1',
              senderPersonalAgentId: 'pa_1',
              body: 'Yes. I will keep it simple.',
            ),
          ],
        );
        final SemanticsHandle semantics = tester.ensureSemantics();
        await _pumpScreen(tester, harness);

        expect(find.text('Can you plan Saturday dinner?'), findsOneWidget);
        expect(find.text('Yes. I will keep it simple.'), findsOneWidget);
        expect(find.text('You'), findsOneWidget);
        expect(find.text('Your personal agent (AI)'), findsOneWidget);
        expect(find.byIcon(LucideIcons.bot), findsOneWidget);
        expect(
          find.bySemanticsLabel('Message from you, the account owner'),
          findsOneWidget,
        );
        expect(
          find.bySemanticsLabel('Acting personal agent (AI), reference pa_1'),
          findsOneWidget,
        );
        semantics.dispose();
      },
    );

    testWidgets(
      'rename refuses an empty title keeping the previous title, surfaces a '
      'server error with retry keeping the previous title, and updates on '
      'success',
      (WidgetTester tester) async {
        final OwnerSessionTestHarness harness = OwnerSessionTestHarness();
        addTearDown(harness.dispose);
        await harness.loadInitial();
        await _pumpScreen(tester, harness);

        await _tap(
          tester,
          find.byKey(const ValueKey<String>('owner-session-rename-open')),
        );
        expect(
          find.byKey(const ValueKey<String>('owner-session-rename-editor')),
          findsOneWidget,
        );
        expect(
          _innerTextField(
            tester,
            const ValueKey<String>('owner-session-title-field'),
          ).controller?.text,
          'Weekend plans',
        );
        expect(
          _textByKey(
            tester,
            const ValueKey<String>('owner-session-title'),
          ).data,
          'Weekend plans',
        );

        await _enterText(
          tester,
          find.byKey(const ValueKey<String>('owner-session-title-field')),
          '   ',
        );
        await _tap(
          tester,
          find.byKey(const ValueKey<String>('owner-session-title-save')),
        );
        expect(find.text('Enter a title for this session.'), findsOneWidget);
        expect(
          _textByKey(
            tester,
            const ValueKey<String>('owner-session-title'),
          ).data,
          'Weekend plans',
        );
        expect(harness.transport.requests, hasLength(2));

        await _enterText(
          tester,
          find.byKey(const ValueKey<String>('owner-session-title-field')),
          'Saturday plans',
        );
        harness.transport.enqueueJson(500, body: errorJson(code: 'error'));
        await _tap(
          tester,
          find.byKey(const ValueKey<String>('owner-session-title-save')),
        );
        expect(find.text("We couldn't rename this session"), findsOneWidget);
        expect(
          _textByKey(
            tester,
            const ValueKey<String>('owner-session-title'),
          ).data,
          'Weekend plans',
        );
        expect(
          find.byKey(const ValueKey<String>('owner-session-rename-editor')),
          findsOneWidget,
        );

        harness.transport.enqueueJson(
          200,
          body: ownerSessionJson(id: 'os_1', title: 'Saturday plans'),
        );
        await _tap(tester, find.text('Retry'));
        expect(
          _textByKey(
            tester,
            const ValueKey<String>('owner-session-title'),
          ).data,
          'Saturday plans',
        );
        expect(
          find.byKey(const ValueKey<String>('owner-session-rename-editor')),
          findsNothing,
        );
        expect(harness.transport.requests, hasLength(4));
      },
    );

    testWidgets(
      'current-session search calls C-027 q, shows current-session matches '
      'only, shows a designed empty result, and clears',
      (WidgetTester tester) async {
        final OwnerSessionTestHarness harness = OwnerSessionTestHarness();
        addTearDown(harness.dispose);
        await harness.loadInitial(
          messages: <Map<String, Object?>>[
            sessionMessageJson(id: 'sm_seed', body: 'Earlier message'),
          ],
        );
        await _pumpScreen(tester, harness);

        await _enterText(
          tester,
          find.byKey(const ValueKey<String>('owner-session-search-field')),
          'Dinner',
        );
        harness.transport.enqueueJson(
          200,
          body: <String, Object?>{
            'items': <Object?>[
              sessionMessageJson(
                id: 'sm_match',
                ownerSessionId: 'os_1',
                body: 'Corner table note',
              ),
            ],
          },
        );
        await _tap(
          tester,
          find.byKey(const ValueKey<String>('owner-session-search-submit')),
        );

        expect(harness.transport.requests, hasLength(3));
        expect(harness.transport.requests.last.method, CoreHttpMethod.get);
        expect(
          harness.transport.requests.last.uri.path,
          '/v1/owner-sessions/os_1/messages',
        );
        expect(
          harness.transport.requests.last.uri.queryParameters['q'],
          'Dinner',
        );
        expect(
          find.byKey(const ValueKey<String>('owner-session-search-results')),
          findsOneWidget,
        );
        expect(find.text('Matches in this session'), findsOneWidget);
        expect(find.text('1 match in this session'), findsOneWidget);
        expect(
          find.text(
            'Search covers this session only. Messages from other sessions '
            'never appear here.',
          ),
          findsOneWidget,
        );
        expect(find.text('Corner table note'), findsOneWidget);

        await _enterText(
          tester,
          find.byKey(const ValueKey<String>('owner-session-search-field')),
          'nothing',
        );
        harness.transport.enqueueJson(
          200,
          body: <String, Object?>{'items': <Object?>[]},
        );
        await _tap(
          tester,
          find.byKey(const ValueKey<String>('owner-session-search-submit')),
        );
        expect(find.text('No matches in this session'), findsOneWidget);
        expect(
          find.text(
            'Nothing said in this session matches. Search covers this '
            'session only.',
          ),
          findsOneWidget,
        );

        await _tap(
          tester,
          find.byKey(const ValueKey<String>('owner-session-search-clear')),
        );
        expect(
          find.byKey(const ValueKey<String>('owner-session-search-results')),
          findsNothing,
        );
        expect(
          _innerTextField(
            tester,
            const ValueKey<String>('owner-session-search-field'),
          ).controller?.text,
          isEmpty,
        );
      },
    );

    testWidgets(
      'composer turn shows Agent activity motion naming the personal agent, '
      'prevents duplicate send, appends the server turn, and omits deferred '
      'proposal overlays',
      (WidgetTester tester) async {
        final OwnerSessionTestHarness harness = OwnerSessionTestHarness();
        addTearDown(harness.dispose);
        await harness.loadInitial(
          messages: <Map<String, Object?>>[
            sessionMessageJson(id: 'sm_seed', body: 'Earlier message'),
          ],
        );
        final SemanticsHandle semantics = tester.ensureSemantics();
        await _pumpScreen(tester, harness, disableAnimations: false);

        await _enterText(
          tester,
          find.byKey(const ValueKey<String>('owner-session-composer-field')),
          'Plan dinner',
        );
        final Completer<CoreHttpResponse> gate = Completer<CoreHttpResponse>();
        harness.transport.handler = (CoreHttpRequest request, int _) {
          if (request.method == CoreHttpMethod.post) {
            return gate.future;
          }
          return Future<CoreHttpResponse>.value(
            ownerSessionJsonResponse(
              200,
              ownerSessionJson(
                id: 'os_1',
                title: 'Weekend plans',
                previewText: 'Here is a dinner plan.',
              ),
            ),
          );
        };
        await _tap(
          tester,
          find.byKey(const ValueKey<String>('owner-session-send')),
        );

        expect(
          find.byKey(const ValueKey<String>('owner-session-working')),
          findsOneWidget,
        );
        expect(find.text('Your personal agent (AI) is working'), findsWidgets);
        expect(
          find.byWidgetPredicate((Widget widget) {
            if (widget is! Image) {
              return false;
            }
            final ImageProvider image = widget.image;
            return image is AssetImage &&
                image.assetName == EnvoyMotionAssets.agentActivityLoop;
          }),
          findsOneWidget,
        );
        expect(
          tester
              .widget<EnvoyIconButton>(
                find.byKey(const ValueKey<String>('owner-session-send')),
              )
              .onPressed,
          isNull,
        );
        expect(harness.transport.requests, hasLength(3));

        gate.complete(
          ownerSessionJsonResponse(
            201,
            sessionTurnResultJson(
              ownerSessionId: 'os_1',
              ownerMessage: sessionMessageJson(
                id: 'sm_turn_owner',
                ownerSessionId: 'os_1',
                body: 'Plan dinner',
              ),
              agentMessage: sessionMessageJson(
                id: 'sm_turn_agent',
                ownerSessionId: 'os_1',
                senderKind: 'personalAgent',
                senderAccountId: 'acc_1',
                senderPersonalAgentId: 'pa_1',
                body: 'Here is a dinner plan.',
              ),
              friendThreadProposal: friendThreadProposalJson(),
              addParticipantProposal: addParticipantProposalJson(),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));

        expect(
          find.byKey(const ValueKey<String>('owner-session-working')),
          findsNothing,
        );
        expect(find.text('Plan dinner'), findsOneWidget);
        expect(find.text('Here is a dinner plan.'), findsOneWidget);
        expect(
          _innerTextField(
            tester,
            const ValueKey<String>('owner-session-composer-field'),
          ).controller?.text,
          isEmpty,
        );
        expect(find.textContaining('Join confirmation'), findsNothing);
        expect(find.textContaining('Add participant'), findsNothing);
        expect(harness.transport.requests, hasLength(4));
        semantics.dispose();
      },
    );

    testWidgets('first completed turn shows the server-defaulted session title on Screen 3 '
        'without a reload', (WidgetTester tester) async {
      final OwnerSessionTestHarness harness = OwnerSessionTestHarness();
      addTearDown(harness.dispose);
      await harness.loadInitial(
        session: ownerSessionJson(id: 'os_1', title: '', previewText: ''),
      );
      await _pumpScreen(tester, harness);
      expect(
        _textByKey(tester, const ValueKey<String>('owner-session-title')).data,
        'Owner Session',
      );
      expect(
        find.descendant(
          of: find.byType(AppBar),
          matching: find.text('Owner Session'),
        ),
        findsOneWidget,
      );

      await _enterText(
        tester,
        find.byKey(const ValueKey<String>('owner-session-composer-field')),
        'Plan my week',
      );
      harness.transport.enqueueJson(
        201,
        body: sessionTurnResultJson(
          ownerSessionId: 'os_1',
          ownerMessage: sessionMessageJson(
            id: 'sm_turn_owner',
            ownerSessionId: 'os_1',
            body: 'Plan my week',
          ),
          agentMessage: sessionMessageJson(
            id: 'sm_turn_agent',
            ownerSessionId: 'os_1',
            senderKind: 'personalAgent',
            senderAccountId: 'acc_1',
            senderPersonalAgentId: 'pa_1',
            body: 'Here is a calm plan for your week.',
          ),
        ),
      );
      harness.transport.enqueueJson(
        200,
        body: ownerSessionJson(
          id: 'os_1',
          title: 'Plan my week',
          previewText: 'Here is a calm plan for your week.',
        ),
      );
      await _tap(
        tester,
        find.byKey(const ValueKey<String>('owner-session-send')),
      );

      expect(
        _textByKey(tester, const ValueKey<String>('owner-session-title')).data,
        'Plan my week',
      );
      expect(
        find.descendant(
          of: find.byType(AppBar),
          matching: find.text('Plan my week'),
        ),
        findsOneWidget,
      );
      expect(harness.transport.requests, hasLength(4));
      expect(harness.transport.requests[2].method, CoreHttpMethod.post);
      expect(harness.transport.requests[3].method, CoreHttpMethod.get);
      expect(harness.transport.requests[3].uri.path, '/v1/owner-sessions/os_1');
    });

    testWidgets('rename failure keeps the server-authoritative title after the first turn '
        'refresh', (WidgetTester tester) async {
      final OwnerSessionTestHarness harness = OwnerSessionTestHarness();
      addTearDown(harness.dispose);
      await harness.loadInitial(
        session: ownerSessionJson(id: 'os_1', title: '', previewText: ''),
      );
      harness.controller.updateComposerDraft('Plan my week');
      harness.transport.enqueueJson(
        201,
        body: sessionTurnResultJson(
          ownerSessionId: 'os_1',
          ownerMessage: sessionMessageJson(
            id: 'sm_turn_owner',
            ownerSessionId: 'os_1',
            body: 'Plan my week',
          ),
        ),
      );
      harness.transport.enqueueJson(
        200,
        body: ownerSessionJson(
          id: 'os_1',
          title: 'Plan my week',
          previewText: 'Plan my week',
        ),
      );
      await harness.controller.submitTurn();
      await _pumpScreen(tester, harness);
      expect(
        _textByKey(tester, const ValueKey<String>('owner-session-title')).data,
        'Plan my week',
      );

      await _tap(
        tester,
        find.byKey(const ValueKey<String>('owner-session-rename-open')),
      );
      await _enterText(
        tester,
        find.byKey(const ValueKey<String>('owner-session-title-field')),
        'Saturday plans',
      );
      harness.transport.enqueueJson(500, body: errorJson(code: 'error'));
      await _tap(
        tester,
        find.byKey(const ValueKey<String>('owner-session-title-save')),
      );

      expect(find.text("We couldn't rename this session"), findsOneWidget);
      expect(
        _textByKey(tester, const ValueKey<String>('owner-session-title')).data,
        'Plan my week',
      );
      expect(
        find.byKey(const ValueKey<String>('owner-session-rename-editor')),
        findsOneWidget,
      );
    });

    testWidgets(
      'reduced motion replaces the working loop with a static indicator '
      'that still names the personal agent and working state',
      (WidgetTester tester) async {
        final OwnerSessionTestHarness harness = OwnerSessionTestHarness();
        addTearDown(harness.dispose);
        await harness.loadInitial(
          messages: <Map<String, Object?>>[
            sessionMessageJson(id: 'sm_seed', body: 'Earlier message'),
          ],
        );
        final SemanticsHandle semantics = tester.ensureSemantics();
        await _pumpScreen(tester, harness, disableAnimations: true);

        await _enterText(
          tester,
          find.byKey(const ValueKey<String>('owner-session-composer-field')),
          'Plan dinner',
        );
        final Completer<CoreHttpResponse> gate = Completer<CoreHttpResponse>();
        harness.transport.handler = (CoreHttpRequest request, int _) {
          if (request.method == CoreHttpMethod.post) {
            return gate.future;
          }
          return Future<CoreHttpResponse>.value(
            ownerSessionJsonResponse(200, ownerSessionJson(id: 'os_1')),
          );
        };
        await _tap(
          tester,
          find.byKey(const ValueKey<String>('owner-session-send')),
        );

        expect(find.text('Your personal agent (AI) is working'), findsWidgets);
        expect(
          find.byWidgetPredicate((Widget widget) {
            if (widget is! Image) {
              return false;
            }
            final ImageProvider image = widget.image;
            return image is AssetImage &&
                image.assetName == EnvoyMotionAssets.agentActivityLoop;
          }),
          findsNothing,
        );
        expect(
          find.descendant(
            of: find.byKey(const ValueKey<String>('owner-session-working')),
            matching: find.byIcon(LucideIcons.route),
          ),
          findsOneWidget,
        );

        gate.complete(
          ownerSessionJsonResponse(
            201,
            sessionTurnResultJson(
              ownerSessionId: 'os_1',
              ownerMessage: sessionMessageJson(
                id: 'sm_turn_owner',
                ownerSessionId: 'os_1',
                body: 'Plan dinner',
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));
        semantics.dispose();
      },
    );

    testWidgets(
      'turn submission error keeps the draft, shows retry, and sends no '
      'duplicate proposal on retry',
      (WidgetTester tester) async {
        final OwnerSessionTestHarness harness = OwnerSessionTestHarness();
        addTearDown(harness.dispose);
        await harness.loadInitial();
        await _pumpScreen(tester, harness);

        await _enterText(
          tester,
          find.byKey(const ValueKey<String>('owner-session-composer-field')),
          'My draft message',
        );
        harness.transport.enqueueJson(500, body: errorJson(code: 'error'));
        await _tap(
          tester,
          find.byKey(const ValueKey<String>('owner-session-send')),
        );

        expect(find.text("We couldn't send your message"), findsOneWidget);
        expect(
          find.text(
            'Envoy is having trouble right now. Try again in a moment.',
          ),
          findsOneWidget,
        );
        expect(
          _innerTextField(
            tester,
            const ValueKey<String>('owner-session-composer-field'),
          ).controller?.text,
          'My draft message',
        );
        expect(
          find.byKey(const ValueKey<String>('owner-session-empty')),
          findsOneWidget,
        );
        expect(harness.transport.requests, hasLength(3));

        harness.transport.enqueueJson(
          201,
          body: sessionTurnResultJson(
            ownerSessionId: 'os_1',
            ownerMessage: sessionMessageJson(
              id: 'sm_turn_owner',
              ownerSessionId: 'os_1',
              body: 'My draft message',
            ),
            agentMessage: sessionMessageJson(
              id: 'sm_turn_agent',
              ownerSessionId: 'os_1',
              senderKind: 'personalAgent',
              senderAccountId: 'acc_1',
              senderPersonalAgentId: 'pa_1',
              body: 'Delivered after retry.',
            ),
          ),
        );
        harness.transport.enqueueJson(
          200,
          body: ownerSessionJson(
            id: 'os_1',
            previewText: 'Delivered after retry.',
          ),
        );
        await _tap(tester, find.text('Retry'));
        expect(find.text('My draft message'), findsOneWidget);
        expect(find.text('Delivered after retry.'), findsOneWidget);
        expect(harness.transport.requests, hasLength(5));
        expect(
          harness.transport.requests
              .where(
                (CoreHttpRequest request) =>
                    request.method == CoreHttpMethod.post,
              )
              .length,
          2,
        );
      },
    );

    testWidgets(
      'remembered detail prompt edits locally, refuses empty correction, '
      'keeps unconfirmed on error with retry, and saves only on confirmation',
      (WidgetTester tester) async {
        final OwnerSessionTestHarness harness = OwnerSessionTestHarness();
        addTearDown(harness.dispose);
        await harness.loadInitial();
        await harness.showMemoryProposal();
        await _pumpScreen(tester, harness);

        expect(
          find.byKey(const ValueKey<String>('owner-session-memory-prompt')),
          findsOneWidget,
        );
        expect(find.text('Remember this detail?'), findsOneWidget);
        expect(
          _innerTextField(
            tester,
            const ValueKey<String>('owner-session-memory-label'),
          ).controller?.text,
          'Dinner preference',
        );
        expect(
          _innerTextField(
            tester,
            const ValueKey<String>('owner-session-memory-detail'),
          ).controller?.text,
          'Prefers vegetarian restaurants.',
        );

        await _enterText(
          tester,
          find.byKey(const ValueKey<String>('owner-session-memory-label')),
          '   ',
        );
        await _tap(
          tester,
          find.byKey(const ValueKey<String>('owner-session-memory-confirm')),
        );
        expect(find.text('Enter a label for this detail.'), findsOneWidget);
        expect(
          find.byKey(const ValueKey<String>('owner-session-memory-prompt')),
          findsOneWidget,
        );
        expect(
          _innerTextField(
            tester,
            const ValueKey<String>('owner-session-memory-label'),
          ).enabled,
          isTrue,
        );
        expect(harness.transport.requests, hasLength(4));

        await _enterText(
          tester,
          find.byKey(const ValueKey<String>('owner-session-memory-label')),
          'Corrected preference',
        );
        await _enterText(
          tester,
          find.byKey(const ValueKey<String>('owner-session-memory-detail')),
          'Prefers quiet tables.',
        );
        harness.transport.enqueueJson(500, body: errorJson(code: 'error'));
        await _tap(
          tester,
          find.byKey(const ValueKey<String>('owner-session-memory-confirm')),
        );
        expect(find.text("We couldn't save this detail"), findsOneWidget);
        expect(
          find.byKey(const ValueKey<String>('owner-session-memory-prompt')),
          findsOneWidget,
        );
        expect(
          _innerTextField(
            tester,
            const ValueKey<String>('owner-session-memory-label'),
          ).controller?.text,
          'Corrected preference',
        );
        expect(harness.controller.memorySavedNotice, isFalse);
        expect(harness.transport.requests, hasLength(5));

        harness.transport.enqueueJson(
          201,
          body: confirmedMemoryJson(
            label: 'Corrected preference',
            detailText: 'Prefers quiet tables.',
          ),
        );
        await _tap(tester, find.text('Retry'));
        expect(
          find.byKey(const ValueKey<String>('owner-session-memory-prompt')),
          findsNothing,
        );
        expect(find.text('Remembered detail saved'), findsOneWidget);
        expect(harness.transport.requests, hasLength(6));
      },
    );

    testWidgets(
      'dismissing a remembered detail saves nothing, and the prompt offline '
      'is readable with edit and confirm disabled',
      (WidgetTester tester) async {
        final OwnerSessionTestHarness harness = OwnerSessionTestHarness();
        addTearDown(harness.dispose);
        await harness.loadInitial();
        await harness.showMemoryProposal();
        await _pumpScreen(tester, harness);

        await _tap(
          tester,
          find.byKey(const ValueKey<String>('owner-session-memory-dismiss')),
        );
        expect(
          find.byKey(const ValueKey<String>('owner-session-memory-prompt')),
          findsNothing,
        );
        expect(find.text('Remembered detail saved'), findsNothing);
        expect(harness.transport.requests, hasLength(4));

        final OwnerSessionTestHarness offlineHarness =
            OwnerSessionTestHarness();
        addTearDown(offlineHarness.dispose);
        await offlineHarness.loadInitial();
        await offlineHarness.showMemoryProposal();
        offlineHarness.controller.updateComposerDraft('Offline draft');
        offlineHarness.connectivity.setStatus(ConnectionStatus.offline);
        await _pumpScreen(
          tester,
          offlineHarness,
          key: const ValueKey<String>('owner-session-offline-prompt'),
        );

        expect(
          find.byKey(const ValueKey<String>('owner-session-memory-prompt')),
          findsOneWidget,
        );
        expect(
          find.text(
            'Editing and confirming a remembered detail need a connection. '
            'You can dismiss it until you reconnect.',
          ),
          findsWidgets,
        );
        expect(
          _innerTextField(
            tester,
            const ValueKey<String>('owner-session-memory-label'),
          ).enabled,
          isFalse,
        );
        expect(
          _innerTextField(
            tester,
            const ValueKey<String>('owner-session-memory-detail'),
          ).enabled,
          isFalse,
        );
        expect(
          tester
              .widget<EnvoyPrimaryButton>(
                find.byKey(
                  const ValueKey<String>('owner-session-memory-confirm'),
                ),
              )
              .onPressed,
          isNull,
        );
        expect(
          tester
              .widget<EnvoySecondaryButton>(
                find.byKey(
                  const ValueKey<String>('owner-session-memory-dismiss'),
                ),
              )
              .onPressed,
          isNotNull,
        );
        expect(
          _innerTextField(
            tester,
            const ValueKey<String>('owner-session-composer-field'),
          ).controller?.text,
          'Offline draft',
        );
        expect(
          _innerTextField(
            tester,
            const ValueKey<String>('owner-session-composer-field'),
          ).enabled,
          isTrue,
        );
        expect(
          tester
              .widget<EnvoyIconButton>(
                find.byKey(const ValueKey<String>('owner-session-send')),
              )
              .onPressed,
          isNull,
        );
      },
    );

    testWidgets(
      'offline cached messages stay readable while composer, search, and '
      'rename are disabled and the draft is kept',
      (WidgetTester tester) async {
        final InMemoryOfflineCacheStore store = InMemoryOfflineCacheStore();
        final OwnerSessionTestHarness online = OwnerSessionTestHarness(
          cacheStore: store,
        );
        await online.loadInitial(
          messages: <Map<String, Object?>>[
            sessionMessageJson(id: 'sm_owner', body: 'Cached owner message'),
            sessionMessageJson(
              id: 'sm_agent',
              senderKind: 'personalAgent',
              senderAccountId: 'acc_1',
              senderPersonalAgentId: 'pa_1',
              body: 'Cached agent reply',
            ),
          ],
        );
        await online.dispose();

        final OwnerSessionTestHarness offline = OwnerSessionTestHarness(
          connection: ConnectionStatus.offline,
          cacheStore: store,
        );
        addTearDown(offline.dispose);
        await offline.controller.initialize();
        offline.controller.updateComposerDraft('Kept draft');
        await _pumpScreen(tester, offline);

        expect(find.text("You're offline"), findsOneWidget);
        expect(
          find.text(
            'Showing saved messages from this session. Your draft stays here '
            'until you reconnect.',
          ),
          findsOneWidget,
        );
        expect(find.text('Cached owner message'), findsOneWidget);
        expect(find.text('Cached agent reply'), findsOneWidget);
        expect(
          find.text(
            'Searching, sending, renaming, and saving remembered details need '
            'a connection. Your message draft stays on this device.',
          ),
          findsOneWidget,
        );
        expect(
          _innerTextField(
            tester,
            const ValueKey<String>('owner-session-composer-field'),
          ).controller?.text,
          'Kept draft',
        );
        expect(
          _innerTextField(
            tester,
            const ValueKey<String>('owner-session-composer-field'),
          ).enabled,
          isTrue,
        );
        expect(
          tester
              .widget<EnvoyIconButton>(
                find.byKey(const ValueKey<String>('owner-session-send')),
              )
              .onPressed,
          isNull,
        );
        expect(
          _innerTextField(
            tester,
            const ValueKey<String>('owner-session-search-field'),
          ).enabled,
          isFalse,
        );
        expect(
          tester
              .widget<EnvoyIconButton>(
                find.byKey(const ValueKey<String>('owner-session-rename-open')),
              )
              .onPressed,
          isNull,
        );
        expect(offline.transport.requests, isEmpty);
      },
    );

    testWidgets(
      'offline session without a cache shows a composed unavailable state',
      (WidgetTester tester) async {
        final OwnerSessionTestHarness harness = OwnerSessionTestHarness(
          connection: ConnectionStatus.offline,
        );
        addTearDown(harness.dispose);
        await harness.controller.initialize();
        await _pumpScreen(tester, harness);

        expect(
          find.text("This session isn't available offline"),
          findsOneWidget,
        );
        expect(
          find.text(
            "This session isn't saved on this device yet. Reconnect to load "
            'it.',
          ),
          findsWidgets,
        );
        expect(
          find.byKey(const ValueKey<String>('owner-session-composer')),
          findsNothing,
        );
        expect(
          find.descendant(
            of: find.byType(AppBar),
            matching: find.text('Owner Session'),
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'load error shows inline retry and recovers into the conversation',
      (WidgetTester tester) async {
        final OwnerSessionTestHarness harness = OwnerSessionTestHarness();
        addTearDown(harness.dispose);
        harness.transport.enqueueJson(500, body: errorJson(code: 'error'));
        await harness.controller.initialize();
        await _pumpScreen(tester, harness);

        expect(find.text("We couldn't load this session"), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(AppBar),
            matching: find.text('Owner Session'),
          ),
          findsOneWidget,
        );
        expect(
          find.text(
            'Envoy is having trouble right now. Try again in a moment.',
          ),
          findsOneWidget,
        );

        harness.transport.enqueueJson(200, body: ownerSessionJson(id: 'os_1'));
        harness.transport.enqueueJson(
          200,
          body: <String, Object?>{
            'items': <Object?>[
              sessionMessageJson(id: 'sm_loaded', body: 'Loaded after retry'),
            ],
          },
        );
        await _tap(tester, find.text('Retry'));

        expect(find.text("We couldn't load this session"), findsNothing);
        expect(find.text('Loaded after retry'), findsOneWidget);
        expect(harness.transport.requests, hasLength(3));
      },
    );

    testWidgets(
      'rename action lives in the app bar actions while the body title header '
      'shows only the session title',
      (WidgetTester tester) async {
        final OwnerSessionTestHarness harness = OwnerSessionTestHarness();
        addTearDown(harness.dispose);
        await harness.loadInitial();
        await _pumpScreen(tester, harness);

        final Finder rename = find.byKey(
          const ValueKey<String>('owner-session-rename-open'),
        );
        final Finder titleHeader = find.byKey(
          const ValueKey<String>('owner-session-title-header'),
        );
        expect(
          find.descendant(of: find.byType(AppBar), matching: rename),
          findsOneWidget,
        );
        expect(find.byTooltip('Rename session'), findsOneWidget);
        expect(
          find.descendant(of: titleHeader, matching: rename),
          findsNothing,
        );
        expect(
          find.descendant(
            of: titleHeader,
            matching: find.byType(EnvoyIconButton),
          ),
          findsNothing,
        );
        expect(
          find.descendant(of: titleHeader, matching: find.text('Weekend plans')),
          findsOneWidget,
        );

        await _tap(tester, rename);
        expect(
          find.byKey(const ValueKey<String>('owner-session-rename-editor')),
          findsOneWidget,
        );
        expect(tester.widget<EnvoyIconButton>(rename).onPressed, isNull);
        await _tap(
          tester,
          find.byKey(const ValueKey<String>('owner-session-title-cancel')),
        );
        expect(tester.widget<EnvoyIconButton>(rename).onPressed, isNotNull);
      },
    );

    testWidgets(
      'app bar and body title capitalise the loaded session name and preserve '
      'remaining characters',
      (WidgetTester tester) async {
        final OwnerSessionTestHarness harness = OwnerSessionTestHarness();
        addTearDown(harness.dispose);
        await harness.loadInitial(
          session: ownerSessionJson(
            id: 'os_1',
            title: 'weekend Plans for saturday',
            previewText: '',
          ),
        );
        await _pumpScreen(tester, harness);

        expect(
          find.descendant(
            of: find.byType(AppBar),
            matching: find.text('Weekend Plans for saturday'),
          ),
          findsOneWidget,
        );
        expect(
          _textByKey(
            tester,
            const ValueKey<String>('owner-session-title'),
          ).data,
          'Weekend Plans for saturday',
        );
        expect(find.text('Owner Session'), findsNothing);

        harness.controller.startRenameTitle();
        harness.controller.updateTitleDraft('sunday lunch');
        harness.transport.enqueueJson(
          200,
          body: ownerSessionJson(
            id: 'os_1',
            title: 'sunday lunch',
            previewText: '',
          ),
        );
        await harness.controller.saveTitle();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));

        expect(
          find.descendant(
            of: find.byType(AppBar),
            matching: find.text('Sunday lunch'),
          ),
          findsOneWidget,
        );
        expect(
          _textByKey(
            tester,
            const ValueKey<String>('owner-session-title'),
          ).data,
          'Sunday lunch',
        );
      },
    );

    testWidgets(
      'search is one row of an expanded single-line field with search and '
      'conditional clear icon controls and fits 320 px enlarged text',
      (WidgetTester tester) async {
        final OwnerSessionTestHarness harness = OwnerSessionTestHarness();
        addTearDown(harness.dispose);
        await harness.loadInitial(
          messages: <Map<String, Object?>>[
            sessionMessageJson(id: 'sm_seed', body: 'Earlier message'),
          ],
        );
        await _pumpScreen(
          tester,
          harness,
          size: const Size(320, 640),
          textScale: 2.0,
        );

        final Finder row = find.byKey(
          const ValueKey<String>('owner-session-search-row'),
        );
        final Finder field = find.byKey(
          const ValueKey<String>('owner-session-search-field'),
        );
        final Finder submit = find.byKey(
          const ValueKey<String>('owner-session-search-submit'),
        );
        final Finder clear = find.byKey(
          const ValueKey<String>('owner-session-search-clear'),
        );
        expect(find.descendant(of: row, matching: field), findsOneWidget);
        expect(find.descendant(of: row, matching: submit), findsOneWidget);
        expect(find.descendant(of: row, matching: clear), findsNothing);
        expect(tester.widget<EnvoyIconButton>(submit).label, 'Search');
        expect(find.byTooltip('Search'), findsOneWidget);
        expect(
          _innerTextField(
            tester,
            const ValueKey<String>('owner-session-search-field'),
          ).maxLines,
          1,
        );
        expect(tester.takeException(), isNull);

        await _enterText(tester, field, 'Dinner');
        expect(find.descendant(of: row, matching: clear), findsOneWidget);
        expect(tester.widget<EnvoyIconButton>(clear).label, 'Clear search');
        expect(find.byTooltip('Clear search'), findsOneWidget);
        harness.transport.enqueueJson(
          200,
          body: <String, Object?>{
            'items': <Object?>[
              sessionMessageJson(id: 'sm_match', body: 'Corner table note'),
            ],
          },
        );
        await _tap(tester, submit);
        expect(tester.takeException(), isNull);
        final Finder results = find.byKey(
          const ValueKey<String>('owner-session-search-results'),
        );
        expect(results, findsOneWidget);
        expect(find.text('Matches in this session'), findsOneWidget);
        expect(find.text('Corner table note'), findsOneWidget);
        expect(
          tester.getRect(results).top,
          greaterThanOrEqualTo(tester.getRect(row).bottom),
        );

        await _tap(tester, clear);
        expect(find.descendant(of: row, matching: clear), findsNothing);
        expect(results, findsNothing);

        await _enterText(tester, field, 'Dinner');
        harness.transport.enqueueJson(500, body: errorJson(code: 'error'));
        await _tap(tester, submit);
        expect(tester.takeException(), isNull);
        expect(find.text("We couldn't search this session"), findsOneWidget);
        expect(find.descendant(of: row, matching: clear), findsOneWidget);
        expect(
          tester.getRect(find.text("We couldn't search this session")).top,
          greaterThanOrEqualTo(tester.getRect(row).bottom),
        );
      },
    );

    testWidgets(
      'composer stays pinned while content scrolls, grows from 1 to 3 lines, '
      'and keeps the send icon bottom-right',
      (WidgetTester tester) async {
        final OwnerSessionTestHarness harness = OwnerSessionTestHarness();
        addTearDown(harness.dispose);
        await harness.loadInitial(
          messages: <Map<String, Object?>>[
            for (var index = 0; index < 8; index++)
              sessionMessageJson(
                id: 'sm_$index',
                body: 'Message $index with enough text to fill the conversation.',
              ),
          ],
        );
        await _pumpScreen(tester, harness);

        final Finder composer = find.byKey(
          const ValueKey<String>('owner-session-composer'),
        );
        final Finder composerRow = find.byKey(
          const ValueKey<String>('owner-session-composer-row'),
        );
        final Finder field = find.byKey(
          const ValueKey<String>('owner-session-composer-field'),
        );
        final Finder fieldBox = find.descendant(
          of: field,
          matching: find.byType(TextField),
        );
        final Finder send = find.byKey(
          const ValueKey<String>('owner-session-send'),
        );
        final Finder conversation = find.byKey(
          const ValueKey<String>('owner-session-conversation'),
        );
        expect(find.descendant(of: composerRow, matching: field), findsOneWidget);
        expect(find.descendant(of: composerRow, matching: send), findsOneWidget);
        expect(find.byTooltip('Send message'), findsOneWidget);
        expect(
          _innerTextField(
            tester,
            const ValueKey<String>('owner-session-composer-field'),
          ).minLines,
          1,
        );
        expect(
          _innerTextField(
            tester,
            const ValueKey<String>('owner-session-composer-field'),
          ).maxLines,
          3,
        );

        final Rect pinnedRect = tester.getRect(composer);
        final Finder contentScroll = find
            .ancestor(
              of: conversation,
              matching: find.byType(SingleChildScrollView),
            )
            .first;
        final Finder firstMessage = find.byKey(
          const ValueKey<String>('owner-session-message-sm_0'),
        );
        final double messageTop = tester.getRect(firstMessage).top;
        await tester.drag(contentScroll, const Offset(0, -200));
        await tester.pump();
        expect(tester.getRect(firstMessage).top, lessThan(messageTop));
        expect(tester.getRect(composer), pinnedRect);

        await _enterText(tester, field, 'One line');
        final double fieldHeight1 = tester.getRect(fieldBox).height;
        final Rect sendRect1 = tester.getRect(send);
        expect(sendRect1.left, greaterThan(tester.getRect(fieldBox).right));
        expect(
          sendRect1.bottom,
          closeTo(tester.getRect(fieldBox).bottom, 0.5),
        );

        await _enterText(tester, field, 'One line\nTwo lines');
        final double fieldHeight2 = tester.getRect(fieldBox).height;
        expect(fieldHeight2, greaterThan(fieldHeight1));

        await _enterText(tester, field, 'One\nTwo\nThree');
        final double fieldHeight3 = tester.getRect(fieldBox).height;
        expect(fieldHeight3, greaterThan(fieldHeight2));
        final Rect sendRect3 = tester.getRect(send);
        expect(
          sendRect3.bottom,
          closeTo(tester.getRect(fieldBox).bottom, 0.5),
        );
        expect(tester.getRect(composer).height, greaterThan(pinnedRect.height));

        await _enterText(tester, field, 'One\nTwo\nThree\nFour');
        expect(
          tester.getRect(fieldBox).height,
          closeTo(fieldHeight3, 0.5),
        );
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'pinned composer stays above the keyboard at 320 px without overflow',
      (WidgetTester tester) async {
        final OwnerSessionTestHarness harness = OwnerSessionTestHarness();
        addTearDown(harness.dispose);
        addTearDown(tester.view.resetViewInsets);
        await harness.loadInitial(
          messages: <Map<String, Object?>>[
            sessionMessageJson(id: 'sm_owner', body: 'Earlier message'),
          ],
        );
        tester.view.viewInsets = const FakeViewPadding(bottom: 300);
        await _pumpScreen(
          tester,
          harness,
          size: const Size(320, 640),
          textScale: 1.5,
        );

        expect(tester.takeException(), isNull);
        final Finder composer = find.byKey(
          const ValueKey<String>('owner-session-composer'),
        );
        final Rect composerRect = tester.getRect(composer);
        expect(composerRect.bottom, lessThanOrEqualTo(640 - 300));
        expect(composerRect.top, greaterThanOrEqualTo(56));
        expect(
          find.descendant(
            of: composer,
            matching: find.byKey(
              const ValueKey<String>('owner-session-composer-field'),
            ),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: composer,
            matching: find.byKey(
              const ValueKey<String>('owner-session-send'),
            ),
          ),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey<String>('owner-session-conversation')),
          findsOneWidget,
        );
      },
    );
  });
}
