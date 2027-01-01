import 'dart:async';

import 'package:envoy/app/app_routes.dart';
import 'package:envoy/core/network/network.dart';
import 'package:envoy/core/offline/offline.dart';
import 'package:envoy/features/memory/memory.dart';
import 'package:envoy/widgets/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/network/fake_core_transport.dart';
import 'memory_test_harness.dart';

const Size _defaultSurface = Size(430, 932);

Future<void> _pumpScreen(
  WidgetTester tester,
  MemoryTestHarness harness, {
  ValueChanged<String>? onNavigate,
  Size size = _defaultSurface,
  bool settle = true,
}) async {
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await pumpMemorySurface(
    tester,
    wrapMemoryWidget(
      harness,
      MemoryScreen(controller: harness.controller, onNavigate: onNavigate),
      disableAnimations: true,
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

Finder _dialogButton(String label) => find.descendant(
  of: find.byType(AlertDialog),
  matching: find.text(label),
);

void main() {
  group('Screen 7 Memory /memory (FEAT-010, C-043, C-044)', () {
    testWidgets(
      'shows the confirmed memory list as the visual focus and adds a new detail through the editor',
      (WidgetTester tester) async {
        final MemoryTestHarness harness = MemoryTestHarness();
        addTearDown(harness.dispose);
        await harness.loadInitial(
          memories: <Map<String, Object?>>[memoryFixture()],
        );
        await _pumpScreen(tester, harness);

        expect(find.text('Confirmed memory'), findsOneWidget);
        expect(find.text('Dinner preference'), findsOneWidget);
        expect(find.text('Prefers vegetarian restaurants.'), findsOneWidget);
        expect(find.text('Add detail'), findsOneWidget);
        expect(find.text('Edit'), findsOneWidget);
        expect(find.text('Delete memory'), findsOneWidget);

        await _tap(
          tester,
          find.byKey(const ValueKey<String>('memory-add-detail')),
        );
        await _settle(tester);
        expect(
          find.byKey(const ValueKey<String>('memory-editor-new')),
          findsOneWidget,
        );
        expect(find.text('New detail'), findsOneWidget);

        await tester.enterText(
          find.byKey(const ValueKey<String>('memory-label-field')),
          'Coffee order',
        );
        await tester.enterText(
          find.byKey(const ValueKey<String>('memory-detail-field')),
          'Oat flat white.',
        );
        harness.transport.enqueueJson(
          201,
          body: memoryFixture(
            id: 'cm_new',
            label: 'Coffee order',
            detailText: 'Oat flat white.',
          ),
        );
        await _tap(
          tester,
          find.byKey(const ValueKey<String>('memory-save-button')),
        );
        await _settle(tester);

        expect(find.text('Coffee order'), findsOneWidget);
        expect(find.text('Oat flat white.'), findsOneWidget);
        expect(
          find.byKey(const ValueKey<String>('memory-editor-new')),
          findsNothing,
        );
        final CoreHttpRequest post = harness.transport.requests.last;
        expect(post.method, CoreHttpMethod.post);
        expect(jsonBodyOf(post), <String, Object?>{
          'label': 'Coffee order',
          'detailText': 'Oat flat white.',
        });
      },
    );

    testWidgets(
      'refuses empty label or detail in the editor without sending a request',
      (WidgetTester tester) async {
        final MemoryTestHarness harness = MemoryTestHarness();
        addTearDown(harness.dispose);
        await harness.loadInitial();
        await _pumpScreen(tester, harness);
        final int before = harness.transport.requests.length;

        await _tap(
          tester,
          find.byKey(const ValueKey<String>('memory-add-detail')),
        );
        await _settle(tester);
        await _tap(
          tester,
          find.byKey(const ValueKey<String>('memory-save-button')),
        );
        await _settle(tester);
        expect(find.text('Enter a label for this detail.'), findsOneWidget);
        expect(find.text('Enter the detail to remember.'), findsOneWidget);
        expect(harness.transport.requests.length, before);

        await tester.enterText(
          find.byKey(const ValueKey<String>('memory-label-field')),
          'Label only',
        );
        await _tap(
          tester,
          find.byKey(const ValueKey<String>('memory-save-button')),
        );
        await _settle(tester);
        expect(find.text('Enter the detail to remember.'), findsOneWidget);
        expect(harness.transport.requests.length, before);
      },
    );

    testWidgets(
      'edits a selected detail in place and saves the correction to C-044',
      (WidgetTester tester) async {
        final MemoryTestHarness harness = MemoryTestHarness();
        addTearDown(harness.dispose);
        await harness.loadInitial(
          memories: <Map<String, Object?>>[memoryFixture()],
        );
        await _pumpScreen(tester, harness);

        await _tap(
          tester,
          find.byKey(const ValueKey<String>('memory-edit-cm_1')),
        );
        await _settle(tester);
        expect(find.text('Correct detail'), findsOneWidget);
        expect(
          find.byKey(const ValueKey<String>('memory-editor-cm_1')),
          findsOneWidget,
        );

        await tester.enterText(
          find.byKey(const ValueKey<String>('memory-detail-field')),
          'Prefers vegan restaurants.',
        );
        harness.transport.enqueueJson(
          200,
          body: memoryFixture(detailText: 'Prefers vegan restaurants.'),
        );
        await _tap(
          tester,
          find.byKey(const ValueKey<String>('memory-save-button')),
        );
        await _settle(tester);

        expect(find.text('Prefers vegan restaurants.'), findsOneWidget);
        expect(find.text('Correct detail'), findsNothing);
        final CoreHttpRequest patch = harness.transport.requests.last;
        expect(patch.method, CoreHttpMethod.patch);
        expect(patch.uri.path, endsWith('/memories/cm_1'));
        expect(jsonBodyOf(patch), <String, Object?>{
          'label': 'Dinner preference',
          'detailText': 'Prefers vegan restaurants.',
        });
      },
    );

    testWidgets(
      'delete confirmation cancel leaves the detail active and confirm deletes via C-044',
      (WidgetTester tester) async {
        final MemoryTestHarness harness = MemoryTestHarness();
        addTearDown(harness.dispose);
        await harness.loadInitial(
          memories: <Map<String, Object?>>[memoryFixture()],
        );
        await _pumpScreen(tester, harness);

        await _tap(
          tester,
          find.byKey(const ValueKey<String>('memory-delete-cm_1')),
        );
        await _settle(tester);
        expect(find.text('Delete this detail?'), findsOneWidget);
        expect(
          find.text(
            'Delete "Dinner preference" from what your personal agent '
            'remembers? Later sessions will no longer use it.',
          ),
          findsOneWidget,
        );
        await _tap(tester, _dialogButton('Cancel'));
        await _settle(tester);
        expect(find.byType(AlertDialog), findsNothing);
        expect(find.text('Dinner preference'), findsOneWidget);
        expect(harness.controller.memories.single.id, 'cm_1');
        expect(
          harness.transport.requests.where(
            (CoreHttpRequest request) => request.method == CoreHttpMethod.delete,
          ),
          isEmpty,
        );

        await _tap(
          tester,
          find.byKey(const ValueKey<String>('memory-delete-cm_1')),
        );
        await _settle(tester);
        harness.transport.enqueueJson(
          200,
          body: memoryFixture(
            status: 'deleted',
            deletedAt: '2026-12-30T11:00:00.000Z',
          ),
        );
        await _tap(
          tester,
          find.widgetWithText(EnvoyDestructiveButton, 'Delete memory'),
        );
        await _settle(tester);
        expect(find.byType(AlertDialog), findsNothing);
        expect(find.text('Dinner preference'), findsNothing);
        expect(harness.controller.memories, isEmpty);
        final CoreHttpRequest delete = harness.transport.requests.last;
        expect(delete.method, CoreHttpMethod.delete);
        expect(delete.uri.path, endsWith('/memories/cm_1'));
      },
    );

    testWidgets(
      'delete confirmation error keeps the detail active and retries inside the overlay',
      (WidgetTester tester) async {
        final MemoryTestHarness harness = MemoryTestHarness();
        addTearDown(harness.dispose);
        await harness.loadInitial(
          memories: <Map<String, Object?>>[memoryFixture()],
        );
        await _pumpScreen(tester, harness);

        await _tap(
          tester,
          find.byKey(const ValueKey<String>('memory-delete-cm_1')),
        );
        await _settle(tester);
        harness.transport.enqueueJson(500, body: memoryCoreErrorBody(500));
        await _tap(
          tester,
          find.widgetWithText(EnvoyDestructiveButton, 'Delete memory'),
        );
        await _settle(tester);
        expect(
          find.text(
            "We couldn't delete that detail. It is still active. Try again.",
          ),
          findsOneWidget,
        );
        expect(find.byType(AlertDialog), findsOneWidget);
        expect(find.text('Dinner preference'), findsWidgets);
        expect(harness.controller.memories.single.id, 'cm_1');

        harness.transport.enqueueJson(
          200,
          body: memoryFixture(
            status: 'deleted',
            deletedAt: '2026-12-30T11:00:00.000Z',
          ),
        );
        await _tap(tester, _dialogButton('Retry'));
        await _settle(tester);
        expect(find.byType(AlertDialog), findsNothing);
        expect(harness.controller.memories, isEmpty);
      },
    );

    testWidgets(
      'memory editor save error keeps previous detail and retries with the same drafts',
      (WidgetTester tester) async {
        final MemoryTestHarness harness = MemoryTestHarness();
        addTearDown(harness.dispose);
        await harness.loadInitial(
          memories: <Map<String, Object?>>[memoryFixture()],
        );
        await _pumpScreen(tester, harness);

        await _tap(
          tester,
          find.byKey(const ValueKey<String>('memory-edit-cm_1')),
        );
        await _settle(tester);
        await tester.enterText(
          find.byKey(const ValueKey<String>('memory-detail-field')),
          'Prefers quiet restaurants.',
        );
        harness.transport.enqueueJson(500, body: memoryCoreErrorBody(500));
        await _tap(
          tester,
          find.byKey(const ValueKey<String>('memory-save-button')),
        );
        await _settle(tester);
        expect(find.text("We couldn't save that detail"), findsOneWidget);
        expect(
          find.text("Envoy is having trouble right now. Try again in a moment."),
          findsOneWidget,
        );
        expect(
          harness.controller.memoryById('cm_1')?.detailText,
          'Prefers vegetarian restaurants.',
        );

        harness.transport.enqueueJson(
          200,
          body: memoryFixture(detailText: 'Prefers quiet restaurants.'),
        );
        await _tap(tester, find.widgetWithText(TextButton, 'Retry'));
        await _settle(tester);
        expect(find.text('Prefers quiet restaurants.'), findsOneWidget);
        expect(find.text('Correct detail'), findsNothing);
      },
    );

    testWidgets(
      'empty state shows the no-confirmed-memory route illustration and starts an owner session',
      (WidgetTester tester) async {
        final MemoryTestHarness harness = MemoryTestHarness();
        addTearDown(harness.dispose);
        await harness.loadInitial();
        final List<String> navigated = <String>[];
        await _pumpScreen(tester, harness, onNavigate: navigated.add);

        expect(find.text('No confirmed memory yet'), findsOneWidget);
        expect(
          find.text(
            'Only details you confirm carry into later sessions. Start an '
            'owner session to talk something through.',
          ),
          findsOneWidget,
        );
        expect(find.byType(EnvoyRouteIllustration), findsOneWidget);
        await _tap(tester, find.text('Start an owner session'));
        await _settle(tester);
        expect(navigated.last, AppRoutes.ownerSessions);
      },
    );

    testWidgets(
      'loading shows progress and load error retries while keeping any existing detail',
      (WidgetTester tester) async {
        final MemoryTestHarness harness = MemoryTestHarness();
        addTearDown(harness.dispose);
        final Completer<CoreHttpResponse> pending =
            Completer<CoreHttpResponse>();
        harness.transport.handler = (CoreHttpRequest request, int _) =>
            pending.future;
        await _pumpScreen(tester, harness, settle: false);
        expect(
          find.byKey(const ValueKey<String>('memory-loading')),
          findsOneWidget,
        );
        expect(find.text('Loading confirmed memory…'), findsOneWidget);
        pending.complete(
          memoryJsonResponse(500, memoryCoreErrorBody(500)),
        );
        await _settle(tester);
        expect(find.text("We couldn't load your confirmed memory"), findsOneWidget);
        expect(find.text('Retry'), findsOneWidget);

        harness.transport.handler = null;
        harness.transport.enqueueJson(
          200,
          body: <String, Object?>{
            'items': <Map<String, Object?>>[memoryFixture()],
          },
        );
        await _tap(tester, find.text('Retry'));
        await _settle(tester);
        expect(find.text('Dinner preference'), findsOneWidget);

        harness.transport.enqueueJson(500, body: memoryCoreErrorBody(500));
        await harness.controller.refresh();
        await _settle(tester);
        expect(
          find.text("We couldn't refresh your confirmed memory"),
          findsOneWidget,
        );
        expect(find.text('Dinner preference'), findsOneWidget);
      },
    );

    testWidgets(
      'offline cached memory is read-only and delete confirmation stays disabled until reconnected',
      (WidgetTester tester) async {
        final MemoryTestHarness online = MemoryTestHarness();
        await online.loadInitial(
          memories: <Map<String, Object?>>[memoryFixture()],
        );
        await online.dispose();
        final MemoryTestHarness harness = MemoryTestHarness(
          connection: ConnectionStatus.offline,
          cacheStore: online.offlineStore,
        );
        addTearDown(harness.dispose);
        await harness.controller.initialize();
        await _pumpScreen(tester, harness);

        expect(find.text("You're offline"), findsOneWidget);
        expect(
          find.text(
            'Showing the confirmed memory saved on this device. Reconnect to '
            'add, correct, or delete details.',
          ),
          findsOneWidget,
        );
        expect(find.text('Dinner preference'), findsOneWidget);
        expect(
          find.text(
            'Adding, correcting, and deleting details are unavailable until '
            'you reconnect.',
          ),
          findsOneWidget,
        );
        final EnvoySecondaryButton addButton = tester.widget(
          find.byKey(const ValueKey<String>('memory-add-detail')),
        );
        expect(addButton.onPressed, isNull);
        final EnvoyTextButton editButton = tester.widget(
          find.byKey(const ValueKey<String>('memory-edit-cm_1')),
        );
        expect(editButton.onPressed, isNull);

        await _tap(
          tester,
          find.byKey(const ValueKey<String>('memory-delete-cm_1')),
        );
        await _settle(tester);
        expect(find.text('Reconnect to delete this detail.'), findsOneWidget);
        EnvoyDestructiveButton confirmButton = tester.widget(
          find.widgetWithText(EnvoyDestructiveButton, 'Delete memory'),
        );
        expect(confirmButton.onPressed, isNull);

        harness.transport.enqueueJson(
          200,
          body: <String, Object?>{
            'items': <Map<String, Object?>>[memoryFixture()],
          },
        );
        harness.connectivity.setStatus(ConnectionStatus.online);
        await _settle(tester);
        await _settle(tester);
        confirmButton = tester.widget(
          find.widgetWithText(EnvoyDestructiveButton, 'Delete memory'),
        );
        expect(confirmButton.onPressed, isNotNull);

        harness.transport.enqueueJson(
          200,
          body: memoryFixture(
            status: 'deleted',
            deletedAt: '2026-12-30T11:00:00.000Z',
          ),
        );
        await _tap(
          tester,
          find.widgetWithText(EnvoyDestructiveButton, 'Delete memory'),
        );
        await _settle(tester);
        expect(find.byType(AlertDialog), findsNothing);
        expect(harness.controller.memories, isEmpty);
      },
    );
  });
}
