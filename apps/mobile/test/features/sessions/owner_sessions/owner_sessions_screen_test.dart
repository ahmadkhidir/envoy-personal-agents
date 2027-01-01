import 'dart:async';

import 'package:envoy/app/app_routes.dart';
import 'package:envoy/core/network/network.dart';
import 'package:envoy/core/offline/offline.dart';
import 'package:envoy/features/sessions/owner_sessions/owner_sessions.dart';
import 'package:envoy/l10n/l10n.dart';
import 'package:envoy/widgets/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'owner_sessions_test_harness.dart';

const Size _defaultSurface = Size(430, 932);
const Size _narrowSurface = Size(320, 640);

Future<void> _pumpScreen(
  WidgetTester tester,
  OwnerSessionsTestHarness harness, {
  ValueChanged<String>? onNavigate,
  Size size = _defaultSurface,
  bool settle = true,
  double textScale = 1.0,
  bool disableAnimations = true,
  Locale locale = const Locale('en'),
}) async {
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await pumpOwnerSessionsSurface(
    tester,
    wrapOwnerSessionsWidget(
      harness,
      OwnerSessionsScreen(
        controller: harness.controller,
        onNavigate: onNavigate,
      ),
      textScale: textScale,
      disableAnimations: disableAnimations,
      locale: locale,
    ),
    size: size,
  );
  if (settle) {
    await tester.pumpAndSettle();
  }
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pump();
}

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pump();
}

Future<void> _openSessionMenu(WidgetTester tester, String id) async {
  await _tap(
    tester,
    find.byKey(ValueKey<String>('owner-session-menu-$id')),
  );
  await _settle(tester);
}

Future<void> _openEditModal(WidgetTester tester, String id) async {
  await _openSessionMenu(tester, id);
  await _tap(tester, find.byKey(ValueKey<String>('owner-session-edit-$id')));
  await _settle(tester);
}

Future<void> _tapSessionDelete(WidgetTester tester, String id) async {
  await _openSessionMenu(tester, id);
  await _tap(tester, find.byKey(ValueKey<String>('owner-session-delete-$id')));
  await _settle(tester);
}

Finder _primaryButton(String label) =>
    find.widgetWithText(EnvoyPrimaryButton, label);

Finder _destructiveButton(String label) =>
    find.widgetWithText(EnvoyDestructiveButton, label);

Finder _dialogTextButton(String label) => find.descendant(
  of: find.byType(AlertDialog),
  matching: find.widgetWithText(TextButton, label),
);

void main() {
  group('Screen 2 Owner Sessions /sessions (FEAT-003, C-025, C-026)', () {
    testWidgets(
      'renders session cards with title, status, date time, and an actions menu, '
      'and opens the declared /sessions/:id route',
      (WidgetTester tester) async {
        final OwnerSessionsTestHarness harness = OwnerSessionsTestHarness();
        addTearDown(harness.dispose);
        await harness.loadInitial(
          sessions: <Map<String, Object?>>[
            ownerSessionFixture(
              id: 'os_1',
              title: 'Weekend plans',
              previewText: 'Let us plan Saturday.',
              updatedAt: '2026-12-30T09:05:00.000Z',
              status: 'active',
            ),
          ],
        );
        final List<String> navigated = <String>[];
        final SemanticsHandle semantics = tester.ensureSemantics();
        await _pumpScreen(tester, harness, onNavigate: navigated.add);

        expect(find.text('Owner Sessions'), findsOneWidget);
        expect(_primaryButton('New session'), findsOneWidget);
        expect(find.text('Weekend plans'), findsOneWidget);
        expect(find.text('Let us plan Saturday.'), findsNothing);
        expect(find.text('Active'), findsNothing);
        final String expectedTime = const EnvoyLocaleFormatters(Locale('en'))
            .dateTime(DateTime.parse('2026-12-30T09:05:00.000Z'));
        expect(find.text(expectedTime), findsNothing);
        final String expectedDate = const EnvoyLocaleFormatters(Locale('en'))
            .date(DateTime.parse('2026-12-30T09:05:00.000Z'));
        expect(find.text(expectedDate), findsOneWidget);
        expect(
          find.byKey(const ValueKey<String>('owner-session-menu-os_1')),
          findsOneWidget,
        );
        expect(find.byTooltip('Actions for Weekend plans'), findsOneWidget);
        expect(
          find.byKey(const ValueKey<String>('owner-session-rename-os_1')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey<String>('owner-session-delete-os_1')),
          findsNothing,
        );

        await _tap(
          tester,
          find.byKey(const ValueKey<String>('owner-session-menu-os_1')),
        );
        await _settle(tester);
        expect(
          find.byKey(const ValueKey<String>('owner-session-edit-os_1')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey<String>('owner-session-delete-os_1')),
          findsOneWidget,
        );
        expect(navigated, isEmpty);
        await _tap(
          tester,
          find.byKey(const ValueKey<String>('owner-session-edit-os_1')),
        );
        await _settle(tester);
        expect(find.byType(AlertDialog), findsOneWidget);
        await _tap(
          tester,
          find.byKey(const ValueKey<String>('owner-session-rename-cancel')),
        );
        await _settle(tester);
        expect(navigated, isEmpty);

        await _tap(
          tester,
          find.byKey(const ValueKey<String>('owner-session-open-os_1')),
        );
        await _settle(tester);
        expect(navigated, <String>[AppRoutes.ownerSession('os_1')]);
        expect(navigated.single, '/sessions/os_1');
        semantics.dispose();
      },
    );

    testWidgets(
      'groups session cards by activity date, shows status only when not '
      'active, and places status beside the title',
      (WidgetTester tester) async {
        final OwnerSessionsTestHarness harness = OwnerSessionsTestHarness();
        addTearDown(harness.dispose);
        await harness.loadInitial(
          sessions: <Map<String, Object?>>[
            ownerSessionFixture(
              id: 'os_new',
              title: 'Newest active',
              status: 'active',
              updatedAt: '2026-12-30T12:00:00.000Z',
            ),
            ownerSessionFixture(
              id: 'os_closed',
              title: 'Closed session',
              status: 'closed',
              updatedAt: '2026-12-30T10:00:00.000Z',
            ),
            ownerSessionFixture(
              id: 'os_old',
              title: 'Older active',
              status: 'active',
              updatedAt: '2026-12-29T12:00:00.000Z',
            ),
          ],
        );
        await _pumpScreen(tester, harness);

        final String newerDate = const EnvoyLocaleFormatters(Locale('en'))
            .date(DateTime.parse('2026-12-30T12:00:00.000Z'));
        final String olderDate = const EnvoyLocaleFormatters(Locale('en'))
            .date(DateTime.parse('2026-12-29T12:00:00.000Z'));
        expect(find.text(newerDate), findsOneWidget);
        expect(find.text(olderDate), findsOneWidget);
        expect(
          tester.getTopLeft(find.text(newerDate)).dy,
          lessThan(tester.getTopLeft(find.text(olderDate)).dy),
        );
        expect(find.text('Active'), findsNothing);
        expect(find.text('Closed'), findsOneWidget);
        expect(
          find.descendant(
            of: find.byKey(const ValueKey<String>('owner-session-os_closed')),
            matching: find.text('Closed session'),
          ),
          findsOneWidget,
        );
        final Finder titleRow = find
            .ancestor(
              of: find.text('Closed session'),
              matching: find.byType(Row),
            )
            .first;
        expect(
          find.descendant(of: titleRow, matching: find.text('Closed')),
          findsOneWidget,
        );
        expect(
          find.text(
            const EnvoyLocaleFormatters(Locale('en')).dateTime(
              DateTime.parse('2026-12-30T12:00:00.000Z'),
            ),
          ),
          findsNothing,
        );
      },
    );

    testWidgets('loading state shows progress over the list region and then '
        'the loaded sessions', (WidgetTester tester) async {
      final OwnerSessionsTestHarness harness = OwnerSessionsTestHarness();
      addTearDown(harness.dispose);
      final Completer<CoreHttpResponse> gate = Completer<CoreHttpResponse>();
      harness.transport.handler = (CoreHttpRequest request, int _) =>
          gate.future;
      await _pumpScreen(tester, harness, settle: false);
      await tester.pump();

      expect(
        find.byKey(const ValueKey<String>('owner-sessions-loading')),
        findsOneWidget,
      );
      expect(find.text('Loading your owner sessions…'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      gate.complete(
        ownerSessionsJsonResponse(200, <String, Object?>{
          'items': <Object?>[
            ownerSessionFixture(id: 'os_1', title: 'Weekend plans'),
          ],
        }),
      );
      await _settle(tester);
      expect(find.text('Weekend plans'), findsOneWidget);
      expect(
        find.byKey(const ValueKey<String>('owner-sessions-loading')),
        findsNothing,
      );
    });

    testWidgets(
      'empty state shows the No owner sessions route illustration and starts a '
      'fresh session through C-025 before navigating',
      (WidgetTester tester) async {
        final OwnerSessionsTestHarness harness = OwnerSessionsTestHarness();
        addTearDown(harness.dispose);
        await harness.loadInitial();
        final List<String> navigated = <String>[];
        final SemanticsHandle semantics = tester.ensureSemantics();
        await _pumpScreen(tester, harness, onNavigate: navigated.add);

        expect(
          find.byKey(const ValueKey<String>('owner-sessions-empty')),
          findsOneWidget,
        );
        expect(find.text('No owner sessions yet'), findsOneWidget);
        expect(
          find.text(
            'Start a session with your personal agent to state a goal, ask a '
            'question, or search what you said.',
          ),
          findsOneWidget,
        );
        expect(
          find.byWidgetPredicate(
            (Widget widget) =>
                widget is Semantics &&
                widget.properties.label ==
                    'An open route from a personal agent waiting for a first '
                        'session, pointing toward starting a new session.',
          ),
          findsOneWidget,
        );
        expect(_primaryButton('Start a new session'), findsOneWidget);

        harness.transport.enqueueJson(
          201,
          body: ownerSessionFixture(id: 'os_new', title: 'New session'),
        );
        harness.transport.enqueueJson(
          200,
          body: <String, Object?>{
            'items': <Object?>[
              ownerSessionFixture(id: 'os_new', title: 'New session'),
            ],
          },
        );
        await _tap(tester, _primaryButton('Start a new session'));
        await _settle(tester);

        expect(navigated, <String>[AppRoutes.ownerSession('os_new')]);
        expect(harness.transport.requests[1].method, CoreHttpMethod.post);
        expect(harness.transport.requests[1].uri.path, '/v1/owner-sessions');
        expect(harness.transport.requests[2].method, CoreHttpMethod.get);
        semantics.dispose();
      },
    );

    testWidgets('error state shows an inline error with retry and recovers', (
      WidgetTester tester,
    ) async {
      final OwnerSessionsTestHarness harness = OwnerSessionsTestHarness();
      addTearDown(harness.dispose);
      harness.transport.enqueueJson(500, body: ownerSessionsCoreErrorBody(500));
      await harness.controller.initialize();
      await _pumpScreen(tester, harness);

      expect(
        find.byKey(const ValueKey<String>('owner-sessions-error')),
        findsOneWidget,
      );
      expect(find.text("We couldn't load your owner sessions"), findsOneWidget);
      expect(
        find.text('Envoy is having trouble right now. Try again in a moment.'),
        findsOneWidget,
      );

      harness.transport.enqueueJson(
        200,
        body: <String, Object?>{
          'items': <Object?>[
            ownerSessionFixture(id: 'os_1', title: 'Weekend plans'),
          ],
        },
      );
      await _tap(tester, find.widgetWithText(EnvoySecondaryButton, 'Retry'));
      await _settle(tester);
      expect(
        find.byKey(const ValueKey<String>('owner-sessions-error')),
        findsNothing,
      );
      expect(find.text('Weekend plans'), findsOneWidget);
    });

    testWidgets(
      'offline state shows the cached list read-only with a stated reason and '
      'reconnect refreshes before enabling actions',
      (WidgetTester tester) async {
        final InMemoryOfflineCacheStore store = InMemoryOfflineCacheStore();
        final OwnerSessionsTestHarness online = OwnerSessionsTestHarness(
          cacheStore: store,
        );
        await online.loadInitial(
          sessions: <Map<String, Object?>>[
            ownerSessionFixture(id: 'os_1', title: 'Weekend plans'),
          ],
        );
        await online.dispose();

        final OwnerSessionsTestHarness offline = OwnerSessionsTestHarness(
          connection: ConnectionStatus.offline,
          cacheStore: store,
        );
        addTearDown(offline.dispose);
        await offline.controller.initialize();
        final List<String> navigated = <String>[];
        await _pumpScreen(tester, offline, onNavigate: navigated.add);

        expect(find.text("You're offline"), findsOneWidget);
        expect(
          find.text(
            'Showing saved owner sessions. Reconnect to open, rename, delete, '
            'or start a session.',
          ),
          findsOneWidget,
        );
        expect(
          find.text(
            'Opening, renaming, deleting, and starting sessions are '
            'unavailable until you reconnect.',
          ),
          findsOneWidget,
        );
        expect(find.text('Weekend plans'), findsOneWidget);

        expect(
          tester
              .widget<EnvoyPrimaryButton>(
                find.byKey(const ValueKey<String>('owner-sessions-new-action')),
              )
              .onPressed,
          isNull,
        );
        expect(
          find.byKey(const ValueKey<String>('owner-session-menu-os_1')),
          findsOneWidget,
        );
        await _tap(
          tester,
          find.byKey(const ValueKey<String>('owner-session-menu-os_1')),
        );
        await _settle(tester);
        expect(
          find.byKey(const ValueKey<String>('owner-session-edit-os_1')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey<String>('owner-session-delete-os_1')),
          findsNothing,
        );
        await _tap(
          tester,
          find.byKey(const ValueKey<String>('owner-session-open-os_1')),
        );
        await _settle(tester);
        expect(navigated, isEmpty);
        expect(offline.transport.requests, isEmpty);

        offline.transport.enqueueJson(
          200,
          body: <String, Object?>{
            'items': <Object?>[
              ownerSessionFixture(id: 'os_1', title: 'Updated after reconnect'),
            ],
          },
        );
        offline.connectivity.setStatus(ConnectionStatus.online);
        await _settle(tester);

        expect(find.text("You're offline"), findsNothing);
        expect(find.text('Updated after reconnect'), findsOneWidget);
        expect(
          tester
              .widget<EnvoyPrimaryButton>(
                find.byKey(const ValueKey<String>('owner-sessions-new-action')),
              )
              .onPressed,
          isNotNull,
        );
        await _tap(
          tester,
          find.byKey(const ValueKey<String>('owner-session-open-os_1')),
        );
        await _settle(tester);
        expect(navigated, <String>[AppRoutes.ownerSession('os_1')]);
      },
    );

    testWidgets(
      'rename validates an empty title, preserves the previous title on error '
      'with retry, and updates the title after server confirmation',
      (WidgetTester tester) async {
        final OwnerSessionsTestHarness harness = OwnerSessionsTestHarness();
        addTearDown(harness.dispose);
        await harness.loadInitial(
          sessions: <Map<String, Object?>>[
            ownerSessionFixture(id: 'os_1', title: 'Weekend plans'),
          ],
        );
        await _pumpScreen(tester, harness);

        await _openEditModal(tester, 'os_1');
        expect(find.byType(AlertDialog), findsOneWidget);
        expect(find.text('Edit session'), findsOneWidget);
        final Finder renameField = find.byKey(
          const ValueKey<String>('owner-session-rename-field-os_1'),
        );
        expect(renameField, findsOneWidget);
        expect(
          tester.widget<EnvoyTextField>(renameField).controller!.text,
          'Weekend plans',
        );

        await tester.enterText(renameField, '   ');
        await _tap(tester, _primaryButton('Save title'));
        await _settle(tester);
        expect(find.text('Enter a session title.'), findsOneWidget);
        expect(harness.transport.requests, hasLength(1));
        expect(find.text('Weekend plans'), findsOneWidget);

        await tester.enterText(renameField, 'Saturday plans');
        harness.transport.enqueueJson(
          500,
          body: ownerSessionsCoreErrorBody(500),
        );
        await _tap(tester, _primaryButton('Save title'));
        await _settle(tester);
        expect(find.text("We couldn't rename this session"), findsOneWidget);
        expect(
          find.text(
            'Envoy is having trouble right now. Try again in a moment.',
          ),
          findsOneWidget,
        );
        expect(find.text('Weekend plans'), findsOneWidget);
        expect(find.text('Saturday plans'), findsOneWidget);
        expect(harness.transport.requests, hasLength(2));

        harness.transport.enqueueJson(
          200,
          body: ownerSessionFixture(id: 'os_1', title: 'Saturday plans'),
        );
        harness.transport.enqueueJson(
          200,
          body: <String, Object?>{
            'items': <Object?>[
              ownerSessionFixture(id: 'os_1', title: 'Saturday plans'),
            ],
          },
        );
        await _tap(tester, find.widgetWithText(TextButton, 'Retry'));
        await _settle(tester);

        expect(find.byType(AlertDialog), findsNothing);
        expect(find.text('Saturday plans'), findsOneWidget);
        expect(find.text('Weekend plans'), findsNothing);
        expect(
          find.text('Renamed the session to "Saturday plans".'),
          findsOneWidget,
        );
        expect(harness.transport.requests, hasLength(4));
      },
    );

    testWidgets(
      'delete confirmation shows the title and consequence, keeps the session '
      'on error with retry, cancels safely, and removes it on success',
      (WidgetTester tester) async {
        final OwnerSessionsTestHarness harness = OwnerSessionsTestHarness();
        addTearDown(harness.dispose);
        await harness.loadInitial(
          sessions: <Map<String, Object?>>[
            ownerSessionFixture(id: 'os_1', title: 'Weekend plans'),
          ],
        );
        await _pumpScreen(tester, harness);

        await _tapSessionDelete(tester, 'os_1');
        expect(find.byType(AlertDialog), findsOneWidget);
        expect(find.text('Delete this session?'), findsOneWidget);
        expect(
          find.text(
            'This deletes the session "Weekend plans" and all its messages.',
          ),
          findsOneWidget,
        );
        expect(
          find.text(
            'Its content stops appearing in Owner Sessions and in later '
            "session searches. This can't be undone.",
          ),
          findsOneWidget,
        );
        await _tap(tester, _dialogTextButton('Cancel'));
        await _settle(tester);
        expect(find.byType(AlertDialog), findsNothing);
        expect(find.text('Weekend plans'), findsOneWidget);
        expect(harness.transport.requests, hasLength(1));

        await _tapSessionDelete(tester, 'os_1');
        harness.transport.enqueueJson(
          500,
          body: ownerSessionsCoreErrorBody(500),
        );
        await _tap(tester, _destructiveButton('Delete session'));
        await _settle(tester);
        expect(find.byType(AlertDialog), findsOneWidget);
        expect(
          find.text('We couldn\'t delete "Weekend plans". Try again.'),
          findsOneWidget,
        );
        expect(find.text('Weekend plans'), findsWidgets);
        expect(harness.controller.sessions, hasLength(1));

        harness.transport.enqueueJson(
          200,
          body: ownerSessionFixture(
            id: 'os_1',
            title: 'Weekend plans',
            status: 'deleted',
            deletedAt: '2026-12-30T10:00:00.000Z',
          ),
        );
        harness.transport.enqueueJson(
          200,
          body: <String, Object?>{'items': <Object?>[]},
        );
        await _tap(tester, _dialogTextButton('Retry'));
        await _settle(tester);
        expect(find.byType(AlertDialog), findsNothing);
        expect(find.text('No owner sessions yet'), findsOneWidget);
        expect(
          find.text('Deleted the session "Weekend plans".'),
          findsOneWidget,
        );
        expect(harness.controller.sessions, isEmpty);
        expect(harness.transport.requests, hasLength(4));
      },
    );

    testWidgets(
      'delete confirmation disables confirm with a stated reason while offline '
      'and re-enables it after reconnecting',
      (WidgetTester tester) async {
        final OwnerSessionsTestHarness harness = OwnerSessionsTestHarness();
        addTearDown(harness.dispose);
        await harness.loadInitial(
          sessions: <Map<String, Object?>>[
            ownerSessionFixture(id: 'os_1', title: 'Weekend plans'),
          ],
        );
        await _pumpScreen(tester, harness);

        await _tapSessionDelete(tester, 'os_1');
        expect(
          tester
              .widget<EnvoyDestructiveButton>(
                _destructiveButton('Delete session'),
              )
              .onPressed,
          isNotNull,
        );

        harness.connectivity.setStatus(ConnectionStatus.offline);
        await _settle(tester);
        expect(
          find.text("You're offline. Reconnect to delete this session."),
          findsOneWidget,
        );
        expect(
          tester
              .widget<EnvoyDestructiveButton>(
                _destructiveButton('Delete session'),
              )
              .onPressed,
          isNull,
        );

        harness.transport.enqueueJson(
          200,
          body: <String, Object?>{
            'items': <Object?>[
              ownerSessionFixture(id: 'os_1', title: 'Weekend plans'),
            ],
          },
        );
        harness.connectivity.setStatus(ConnectionStatus.online);
        await _settle(tester);
        expect(
          find.text("You're offline. Reconnect to delete this session."),
          findsNothing,
        );
        expect(
          tester
              .widget<EnvoyDestructiveButton>(
                _destructiveButton('Delete session'),
              )
              .onPressed,
          isNotNull,
        );
        await _tap(tester, _dialogTextButton('Cancel'));
        await _settle(tester);
      },
    );

    testWidgets(
      'feature copy resolves and an unsupported locale falls back to English',
      (WidgetTester tester) async {
        final OwnerSessionsLocalizations english =
            lookupOwnerSessionsLocalizations(const Locale('en'));
        expect(english.ownerSessionsTitle, 'Owner Sessions');
        expect(english.ownerSessionsNewAction, 'New session');
        expect(
          ownerSessionsLocalizationsDelegates,
          contains(OwnerSessionsLocalizations.delegate),
        );
        for (final OwnerSessionsIssueKind kind
            in OwnerSessionsIssueKind.values) {
          expect(
            ownerSessionsIssueMessage(english, OwnerSessionsIssue(kind)),
            isNotEmpty,
            reason: kind.name,
          );
        }

        final OwnerSessionsTestHarness harness = OwnerSessionsTestHarness();
        addTearDown(harness.dispose);
        await harness.loadInitial();
        await _pumpScreen(tester, harness, locale: const Locale('fr'));

        expect(find.text('Owner Sessions'), findsOneWidget);
        expect(find.text('No owner sessions yet'), findsOneWidget);
      },
    );

    testWidgets(
      'session list, rename composer, and delete overlay render at the '
      'narrowest width with enlarged text without layout exceptions',
      (WidgetTester tester) async {
        final OwnerSessionsTestHarness harness = OwnerSessionsTestHarness();
        addTearDown(harness.dispose);
        await harness.loadInitial(
          sessions: <Map<String, Object?>>[
            ownerSessionFixture(
              id: 'os_1',
              title: 'A very long session title for the narrowest target',
              previewText:
                  'A long latest-message preview that wraps across the '
                  'narrowest mobile target.',
            ),
          ],
        );
        await _pumpScreen(
          tester,
          harness,
          size: _narrowSurface,
          textScale: 2.0,
        );
        expect(tester.takeException(), isNull);
        expect(
          find.text('A very long session title for the narrowest target'),
          findsOneWidget,
        );

        await _openEditModal(tester, 'os_1');
        expect(tester.takeException(), isNull);
        expect(find.byType(AlertDialog), findsOneWidget);
        expect(find.text('Edit session'), findsOneWidget);
        await _tap(
          tester,
          find.byKey(const ValueKey<String>('owner-session-rename-cancel')),
        );
        await _settle(tester);
        expect(find.byType(AlertDialog), findsNothing);

        await _tapSessionDelete(tester, 'os_1');
        expect(tester.takeException(), isNull);
        expect(find.byType(AlertDialog), findsOneWidget);
        await _tap(tester, _dialogTextButton('Cancel'));
        await _settle(tester);
      },
    );
  });
}
