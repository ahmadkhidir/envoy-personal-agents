import 'package:envoy/core/contracts/contracts.dart';
import 'package:envoy/core/network/network.dart';
import 'package:envoy/core/offline/offline.dart';
import 'package:envoy/features/memory/memory.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../core/network/fake_core_transport.dart';
import 'memory_test_harness.dart';

void main() {
  group('Screen 7 Memory controller (FEAT-010, C-043, C-044)', () {
    test('loads active confirmed memory and caches it for offline display', () async {
      final MemoryTestHarness harness = MemoryTestHarness();
      addTearDown(harness.dispose);
      await harness.loadInitial(
        memories: <Map<String, Object?>>[
          memoryFixture(id: 'cm_1', label: 'Dinner preference'),
          memoryFixture(
            id: 'cm_deleted',
            label: 'Old detail',
            status: 'deleted',
            deletedAt: '2026-12-30T09:00:00.000Z',
          ),
        ],
      );

      expect(harness.controller.hasLoaded, isTrue);
      expect(harness.controller.loadIssue, isNull);
      expect(
        harness.controller.memories.map((ConfirmedMemory m) => m.id),
        <String>['cm_1'],
      );
      expect(harness.transport.requests.single.uri.path, endsWith('/memories'));
      final OfflineCacheEntry? cached = await harness.offlineCache!.readReadView(
        'memory.list.v1',
      );
      expect(cached, isNotNull);
      expect((cached!.payload['memories'] as List).length, 1);
    });

    test('creates a new detail through C-043 with validation and server error mapping', () async {
      final MemoryTestHarness harness = MemoryTestHarness();
      addTearDown(harness.dispose);
      await harness.loadInitial();

      harness.controller.startCreate();
      await harness.controller.saveEditor();
      expect(harness.controller.labelIssue?.kind, MemoryIssueKind.labelRequired);
      expect(
        harness.controller.detailIssue?.kind,
        MemoryIssueKind.detailRequired,
      );
      expect(harness.transport.requests.length, 1);

      harness.controller.updateLabelDraft('   ');
      harness.controller.updateDetailDraft('Likes quiet mornings.');
      final MemoryActionResult invalid = await harness.controller.saveEditor();
      expect(invalid.isSuccess, isFalse);
      expect(invalid.issue?.kind, MemoryIssueKind.labelRequired);
      expect(harness.transport.requests.length, 1);

      harness.controller.updateLabelDraft('Morning routine');
      harness.transport.enqueueJson(
        400,
        body: memoryCoreErrorBody(400),
      );
      final MemoryActionResult refused = await harness.controller.saveEditor();
      expect(refused.isSuccess, isFalse);
      expect(refused.issue?.kind, MemoryIssueKind.validation);
      expect(harness.controller.memories, isEmpty);
      expect(harness.controller.isEditorOpen, isTrue);
      expect(harness.controller.labelDraft, 'Morning routine');

      harness.transport.enqueueJson(
        201,
        body: memoryFixture(
          id: 'cm_new',
          label: 'Morning routine',
          detailText: 'Likes quiet mornings.',
        ),
      );
      final MemoryActionResult saved = await harness.controller.retrySave();
      expect(saved.isSuccess, isTrue);
      expect(harness.controller.memories.single.id, 'cm_new');
      expect(harness.controller.isEditorOpen, isFalse);
      final CoreHttpRequest post = harness.transport.requests.last;
      expect(post.method, CoreHttpMethod.post);
      expect(post.uri.path, endsWith('/memories'));
      expect(jsonBodyOf(post), <String, Object?>{
        'label': 'Morning routine',
        'detailText': 'Likes quiet mornings.',
      });
      expect(
        harness.controller.takeFeedback()?.kind,
        MemoryFeedbackKind.added,
      );
    });

    test('corrects a detail in place through C-044 and refuses empty corrections', () async {
      final MemoryTestHarness harness = MemoryTestHarness();
      addTearDown(harness.dispose);
      await harness.loadInitial(
        memories: <Map<String, Object?>>[memoryFixture()],
      );

      harness.controller.selectMemory('cm_1');
      expect(harness.controller.editingMemory?.id, 'cm_1');
      expect(harness.controller.labelDraft, 'Dinner preference');

      harness.controller.updateLabelDraft('');
      final MemoryActionResult empty = await harness.controller.saveEditor();
      expect(empty.isSuccess, isFalse);
      expect(empty.issue?.kind, MemoryIssueKind.labelRequired);
      expect(harness.transport.requests.length, 1);
      expect(harness.controller.memoryById('cm_1')?.label, 'Dinner preference');

      harness.controller.updateLabelDraft('Dinner preference');
      harness.controller.updateDetailDraft('Prefers vegan restaurants.');
      harness.transport.enqueueJson(
        200,
        body: memoryFixture(
          detailText: 'Prefers vegan restaurants.',
          updatedAt: '2026-12-30T10:00:00.000Z',
        ),
      );
      final MemoryActionResult corrected = await harness.controller.saveEditor();
      expect(corrected.isSuccess, isTrue);
      expect(
        harness.controller.memoryById('cm_1')?.detailText,
        'Prefers vegan restaurants.',
      );
      expect(harness.controller.isEditorOpen, isFalse);
      final CoreHttpRequest patch = harness.transport.requests.last;
      expect(patch.method, CoreHttpMethod.patch);
      expect(patch.uri.path, endsWith('/memories/cm_1'));
      expect(jsonBodyOf(patch), <String, Object?>{
        'label': 'Dinner preference',
        'detailText': 'Prefers vegan restaurants.',
      });
      expect(
        harness.controller.takeFeedback()?.kind,
        MemoryFeedbackKind.corrected,
      );
    });

    test('save failure keeps previous detail and drafts with retry', () async {
      final MemoryTestHarness harness = MemoryTestHarness();
      addTearDown(harness.dispose);
      await harness.loadInitial(
        memories: <Map<String, Object?>>[memoryFixture()],
      );
      harness.controller.selectMemory('cm_1');
      harness.controller.updateDetailDraft('Prefers quiet restaurants.');
      harness.transport.enqueueJson(500, body: memoryCoreErrorBody(500));
      final MemoryActionResult failed = await harness.controller.saveEditor();
      expect(failed.isSuccess, isFalse);
      expect(failed.issue?.kind, MemoryIssueKind.serviceUnavailable);
      expect(
        harness.controller.memoryById('cm_1')?.detailText,
        'Prefers vegetarian restaurants.',
      );
      expect(harness.controller.isEditorOpen, isTrue);
      expect(harness.controller.detailDraft, 'Prefers quiet restaurants.');
      expect(harness.controller.canRetrySave, isTrue);

      harness.transport.enqueueJson(
        200,
        body: memoryFixture(detailText: 'Prefers quiet restaurants.'),
      );
      final MemoryActionResult retried = await harness.controller.retrySave();
      expect(retried.isSuccess, isTrue);
      expect(
        harness.controller.memoryById('cm_1')?.detailText,
        'Prefers quiet restaurants.',
      );
    });

    test('load error keeps existing detail and retry replaces the list', () async {
      final MemoryTestHarness harness = MemoryTestHarness();
      addTearDown(harness.dispose);
      await harness.loadInitial(
        memories: <Map<String, Object?>>[memoryFixture()],
      );
      harness.transport.enqueueJson(500, body: memoryCoreErrorBody(500));
      await harness.controller.refresh();
      expect(harness.controller.loadIssue?.kind, MemoryIssueKind.serviceUnavailable);
      expect(harness.controller.memories.single.id, 'cm_1');
      expect(harness.controller.memories.single.label, 'Dinner preference');

      harness.transport.enqueueJson(
        200,
        body: <String, Object?>{
          'items': <Map<String, Object?>>[
            memoryFixture(id: 'cm_2', label: 'Updated detail'),
          ],
        },
      );
      await harness.controller.retryLoad();
      expect(harness.controller.loadIssue, isNull);
      expect(harness.controller.memories.single.id, 'cm_2');
    });

    test('deletes only after confirmation is invoked and keeps detail on failure', () async {
      final MemoryTestHarness harness = MemoryTestHarness();
      addTearDown(harness.dispose);
      await harness.loadInitial(
        memories: <Map<String, Object?>>[memoryFixture()],
      );

      harness.transport.enqueueJson(500, body: memoryCoreErrorBody(500));
      final MemoryActionResult failed = await harness.controller.deleteMemory(
        'cm_1',
      );
      expect(failed.isSuccess, isFalse);
      expect(failed.issue?.kind, MemoryIssueKind.serviceUnavailable);
      expect(harness.controller.memories.single.id, 'cm_1');
      expect(harness.controller.deleteIssue?.kind, MemoryIssueKind.serviceUnavailable);

      harness.transport.enqueueJson(
        200,
        body: memoryFixture(
          status: 'deleted',
          deletedAt: '2026-12-30T11:00:00.000Z',
        ),
      );
      final MemoryActionResult deleted = await harness.controller.deleteMemory(
        'cm_1',
      );
      expect(deleted.isSuccess, isTrue);
      expect(harness.controller.memories, isEmpty);
      final CoreHttpRequest delete = harness.transport.requests.last;
      expect(delete.method, CoreHttpMethod.delete);
      expect(delete.uri.path, endsWith('/memories/cm_1'));
      expect(
        harness.controller.takeFeedback()?.kind,
        MemoryFeedbackKind.deleted,
      );
      final OfflineCacheEntry? cached = await harness.offlineCache!.readReadView(
        'memory.list.v1',
      );
      expect((cached!.payload['memories'] as List), isEmpty);
    });

    test('offline cached memory is readable read-only and re-enables after reconnect reconciliation', () async {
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
      expect(harness.controller.hasLoaded, isTrue);
      expect(harness.controller.isOffline, isTrue);
      expect(harness.controller.memories.single.label, 'Dinner preference');
      expect(
        harness.controller.canWrite(OfflineActionKind.memoryMutation),
        isFalse,
      );
      final int before = harness.transport.requests.length;

      harness.controller.startCreate();
      harness.controller.updateLabelDraft('Offline detail');
      harness.controller.updateDetailDraft('Should not save offline.');
      final MemoryActionResult createBlocked = await harness.controller
          .saveEditor();
      expect(createBlocked.issue?.kind, MemoryIssueKind.offline);

      harness.controller.closeEditor();
      harness.controller.selectMemory('cm_1');
      harness.controller.updateDetailDraft('Changed offline.');
      final MemoryActionResult updateBlocked = await harness.controller
          .saveEditor();
      expect(updateBlocked.issue?.kind, MemoryIssueKind.offline);

      final MemoryActionResult deleteBlocked = await harness.controller
          .deleteMemory('cm_1');
      expect(deleteBlocked.issue?.kind, MemoryIssueKind.offline);
      expect(harness.transport.requests.length, before);
      expect(harness.controller.memories.single.id, 'cm_1');

      harness.transport.enqueueJson(
        200,
        body: <String, Object?>{
          'items': <Map<String, Object?>>[memoryFixture()],
        },
      );
      harness.connectivity.setStatus(ConnectionStatus.online);
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      expect(
        harness.controller.canWrite(OfflineActionKind.memoryMutation),
        isTrue,
      );
      expect(harness.controller.loadIssue, isNull);
    });
  });
}
