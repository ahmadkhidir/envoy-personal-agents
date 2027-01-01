import 'dart:async';

import 'package:envoy/core/network/network.dart';
import 'package:envoy/core/offline/offline.dart';
import 'package:envoy/features/sessions/owner_session/owner_session.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/network/fake_core_transport.dart';
import 'owner_session_test_harness.dart';

const List<Size> _targets = <Size>[Size(320, 640), Size(430, 932)];
const List<ThemeMode> _modes = <ThemeMode>[ThemeMode.light, ThemeMode.dark];
const List<double> _scales = <double>[1.0, 2.0];

class _RenderState {
  _RenderState(this.harness, {this.release});

  final OwnerSessionTestHarness harness;
  final Future<void> Function()? release;

  Future<void> dispose() async {
    await release?.call();
    await harness.dispose();
  }
}

Future<_RenderState> _buildState(String state) async {
  switch (state) {
    case 'loading':
      final OwnerSessionTestHarness harness = OwnerSessionTestHarness();
      final Completer<CoreHttpResponse> gate = Completer<CoreHttpResponse>();
      harness.transport.handler = (CoreHttpRequest request, int _) =>
          gate.future;
      return _RenderState(
        harness,
        release: () async {
          if (!gate.isCompleted) {
            gate.complete(
              ownerSessionJsonResponse(
                500,
                errorJson(code: 'error', message: 'failed'),
              ),
            );
          }
        },
      );
    case 'empty':
      final OwnerSessionTestHarness harness = OwnerSessionTestHarness();
      await harness.loadInitial();
      return _RenderState(harness);
    case 'error':
      final OwnerSessionTestHarness harness = OwnerSessionTestHarness();
      harness.transport.enqueueJson(500, body: errorJson(code: 'error'));
      await harness.controller.initialize();
      return _RenderState(harness);
    case 'offlineCached':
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
      await offline.controller.initialize();
      offline.controller.updateComposerDraft('Kept offline draft');
      return _RenderState(offline);
    case 'conversation':
      final OwnerSessionTestHarness harness = OwnerSessionTestHarness();
      await harness.loadInitial(
        messages: <Map<String, Object?>>[
          sessionMessageJson(
            id: 'sm_owner',
            body: 'Plan a dinner for Saturday with a quiet table.',
          ),
          sessionMessageJson(
            id: 'sm_agent',
            senderKind: 'personalAgent',
            senderAccountId: 'acc_1',
            senderPersonalAgentId: 'pa_1',
            body: 'I can keep it simple and suggest a quiet place.',
          ),
        ],
      );
      return _RenderState(harness);
    case 'searchResults':
      final OwnerSessionTestHarness harness = OwnerSessionTestHarness();
      await harness.loadInitial(
        messages: <Map<String, Object?>>[
          sessionMessageJson(id: 'sm_seed', body: 'Earlier message'),
        ],
      );
      harness.controller.updateSearchQuery('Dinner');
      harness.transport.enqueueJson(
        200,
        body: <String, Object?>{
          'items': <Object?>[
            sessionMessageJson(id: 'sm_match', body: 'Corner table note'),
          ],
        },
      );
      await harness.controller.submitSearch();
      return _RenderState(harness);
    case 'working':
      final OwnerSessionTestHarness harness = OwnerSessionTestHarness();
      await harness.loadInitial(
        messages: <Map<String, Object?>>[
          sessionMessageJson(id: 'sm_owner', body: 'Plan a dinner.'),
        ],
      );
      harness.controller.updateComposerDraft('Plan dinner for Saturday.');
      final Completer<CoreHttpResponse> gate = Completer<CoreHttpResponse>();
      harness.transport.handler = (CoreHttpRequest request, int _) =>
          gate.future;
      unawaited(harness.controller.submitTurn());
      return _RenderState(
        harness,
        release: () async {
          if (!gate.isCompleted) {
            gate.complete(
              ownerSessionJsonResponse(
                201,
                sessionTurnResultJson(
                  ownerSessionId: harness.sessionId,
                  ownerMessage: sessionMessageJson(
                    id: 'sm_turn_owner',
                    ownerSessionId: harness.sessionId,
                    body: 'Plan dinner for Saturday.',
                  ),
                ),
              ),
            );
          }
        },
      );
    case 'memoryPrompt':
      final OwnerSessionTestHarness harness = OwnerSessionTestHarness();
      await harness.loadInitial();
      await harness.showMemoryProposal(
        label: 'Dinner preference',
        detailText: 'Prefers vegetarian restaurants.',
      );
      return _RenderState(harness);
    case 'offlinePrompt':
      final OwnerSessionTestHarness harness = OwnerSessionTestHarness();
      await harness.loadInitial();
      await harness.showMemoryProposal();
      harness.connectivity.setStatus(ConnectionStatus.offline);
      return _RenderState(harness);
    case 'turnError':
      final OwnerSessionTestHarness harness = OwnerSessionTestHarness();
      await harness.loadInitial();
      harness.controller.updateComposerDraft('A long draft message.');
      harness.transport.enqueueJson(500, body: errorJson(code: 'error'));
      await harness.controller.submitTurn();
      return _RenderState(harness);
    default:
      throw ArgumentError.value(state, 'state', 'Unknown render state.');
  }
}

String _expectedAppTitleFor(String state) {
  return switch (state) {
    'loading' || 'error' => 'Owner Session',
    _ => 'Weekend plans',
  };
}

String _expectedTextFor(String state) {
  return switch (state) {
    'loading' => 'Loading this session…',
    'empty' => 'State a goal for your personal agent',
    'error' => "We couldn't load this session",
    'offlineCached' =>
      'Showing saved messages from this session. Your draft stays here until '
          'you reconnect.',
    'conversation' => 'I can keep it simple and suggest a quiet place.',
    'searchResults' => 'Matches in this session',
    'working' => 'Your personal agent (AI) is working',
    'memoryPrompt' => 'Remember this detail?',
    'offlinePrompt' =>
      'Editing and confirming a remembered detail need a connection.',
    'turnError' => "We couldn't send your message",
    _ => 'Owner Session',
  };
}

void main() {
  testWidgets(
    'every declared Screen 3 Phase 2 state renders at 320 and 430 px portrait, '
    'light and dark, with enlarged text without overflow',
    (WidgetTester tester) async {
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      const List<String> states = <String>[
        'loading',
        'empty',
        'error',
        'offlineCached',
        'conversation',
        'searchResults',
        'working',
        'memoryPrompt',
        'offlinePrompt',
        'turnError',
      ];
      for (final String state in states) {
        final _RenderState renderState = await _buildState(state);
        for (final Size size in _targets) {
          for (final ThemeMode mode in _modes) {
            for (final double scale in _scales) {
              final String reason =
                  '$state @ ${size.width.toInt()}px ${mode.name} x$scale';
              await pumpOwnerSessionSurface(
                tester,
                wrapOwnerSessionWidget(
                  renderState.harness,
                  OwnerSessionScreen(
                    key: ValueKey<String>(
                      'owner-session-$state-${size.width}-${mode.name}-$scale',
                    ),
                    sessionId: renderState.harness.sessionId,
                    controller: renderState.harness.controller,
                    onNavigate: (String _) {},
                  ),
                  themeMode: mode,
                  textScale: scale,
                  disableAnimations: true,
                ),
                size: size,
              );
              if (state == 'searchResults') {
                await tester.tap(
                  find.byKey(
                    const ValueKey<String>('owner-session-search-open'),
                  ),
                );
                await tester.pumpAndSettle();
              }
              expect(tester.takeException(), isNull, reason: reason);
              expect(
                find.textContaining(_expectedTextFor(state)),
                findsWidgets,
                reason: reason,
              );
              expect(
                find.text(_expectedAppTitleFor(state)),
                findsWidgets,
                reason: reason,
              );
              if (_expectedAppTitleFor(state) != 'Owner Session') {
                expect(
                  find.text('Owner Session'),
                  findsNothing,
                  reason: reason,
                );
              }
              if (state == 'searchResults') {
                await tester.tap(
                  find.byKey(
                    const ValueKey<String>('owner-session-search-close'),
                  ),
                );
                await tester.pumpAndSettle();
              }
            }
          }
        }
        await renderState.dispose();
      }
    },
  );
}
