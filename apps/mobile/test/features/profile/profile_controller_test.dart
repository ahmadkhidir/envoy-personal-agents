import 'dart:async';
import 'dart:convert';

import 'package:envoy/core/network/network.dart';
import 'package:envoy/core/offline/offline.dart';
import 'package:envoy/features/profile/profile.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../core/network/fake_core_transport.dart';
import 'profile_test_harness.dart';

void main() {
  group('Screen 14 Owner Profile controller (FEAT-006, C-018)', () {
    test('loads the owner profile through C-018 with bearer token and '
        'correlation id', () async {
      final ProfileTestHarness harness = ProfileTestHarness();
      addTearDown(harness.dispose);
      await harness.loadInitial(
        profile: ownerProfileJson(
          availabilityText: 'Weeknights after 6pm.',
          preferencesText: 'Short messages.',
          boundariesText: 'Ask before sharing dates.',
        ),
      );

      expect(harness.controller.hasLoaded, isTrue);
      expect(harness.controller.isLoading, isFalse);
      expect(harness.controller.profile?.id, 'op_1');
      expect(harness.controller.availabilityDraft, 'Weeknights after 6pm.');
      expect(harness.controller.preferencesDraft, 'Short messages.');
      expect(harness.controller.boundariesDraft, 'Ask before sharing dates.');
      expect(harness.controller.loadIssue, isNull);
      expect(harness.controller.saveIssue, isNull);
      expect(harness.controller.isProfileEmpty, isFalse);
      expect(harness.controller.hasUnsavedChanges, isFalse);
      expect(harness.controller.canSave, isFalse);

      final CoreHttpRequest request = harness.transport.requests.single;
      expect(request.method, CoreHttpMethod.get);
      expect(request.uri.path, '/v1/account/profile');
      expect(request.headers['Authorization'], 'Bearer access-profile');
      expect(request.headers['X-Correlation-Id'], 'corr-profile-test');
    });

    test('saves trimmed availability, preferences, and boundaries through '
        'C-018 and applies the server response', () async {
      final ProfileTestHarness harness = ProfileTestHarness();
      addTearDown(harness.dispose);
      await harness.loadInitial();

      harness.controller.setAvailabilityDraft('  Evenings after 7pm.  ');
      harness.controller.setPreferencesDraft('Text first.');
      harness.controller.setBoundariesDraft('No gifts over \$20.');
      expect(harness.controller.hasUnsavedChanges, isTrue);
      expect(harness.controller.canSave, isTrue);

      harness.transport.enqueueJson(
        200,
        body: ownerProfileJson(
          availabilityText: 'Evenings after 7pm.',
          preferencesText: 'Text first.',
          boundariesText: 'No gifts over \$20.',
          updatedAt: '2026-12-30T10:00:00.000Z',
        ),
      );
      final ProfileActionResult result = await harness.controller.saveProfile();
      expect(result.isSuccess, isTrue);
      expect(
        harness.controller.profile?.availabilityText,
        'Evenings after 7pm.',
      );
      expect(harness.controller.profile?.boundariesText, 'No gifts over \$20.');
      expect(harness.controller.availabilityDraft, 'Evenings after 7pm.');
      expect(harness.controller.hasUnsavedChanges, isFalse);
      expect(harness.controller.canSave, isFalse);
      expect(harness.controller.saveIssue, isNull);

      final CoreHttpRequest request = harness.transport.requests.last;
      expect(request.method, CoreHttpMethod.put);
      expect(request.uri.path, '/v1/account/profile');
      expect(request.headers['Authorization'], 'Bearer access-profile');
      expect(request.headers['X-Correlation-Id'], 'corr-profile-test');
      expect(jsonBodyOf(request), <String, Object?>{
        'availabilityText': 'Evenings after 7pm.',
        'preferencesText': 'Text first.',
        'boundariesText': 'No gifts over \$20.',
      });
    });

    test('clearing every field saves the profile as empty (FEAT-006 edge '
        'case)', () async {
      final ProfileTestHarness harness = ProfileTestHarness();
      addTearDown(harness.dispose);
      await harness.loadInitial();
      expect(harness.controller.isProfileEmpty, isFalse);

      harness.controller.setAvailabilityDraft('');
      harness.controller.setPreferencesDraft('   ');
      harness.controller.setBoundariesDraft('');
      expect(harness.controller.canSave, isTrue);

      harness.transport.enqueueJson(200, body: emptyOwnerProfileJson());
      final ProfileActionResult result = await harness.controller.saveProfile();
      expect(result.isSuccess, isTrue);
      expect(jsonBodyOf(harness.transport.requests.last), <String, Object?>{
        'availabilityText': '',
        'preferencesText': '',
        'boundariesText': '',
      });
      expect(harness.controller.profile?.availabilityText, isEmpty);
      expect(harness.controller.profile?.preferencesText, isEmpty);
      expect(harness.controller.profile?.boundariesText, isEmpty);
      expect(harness.controller.isProfileEmpty, isTrue);
      expect(harness.controller.availabilityDraft, isEmpty);
      expect(harness.controller.preferencesDraft, isEmpty);
      expect(harness.controller.boundariesDraft, isEmpty);
      expect(harness.controller.canSave, isFalse);
    });

    test('validates each field length against C-018 with no request, and '
        'clears the field error when edited', () async {
      final ProfileTestHarness harness = ProfileTestHarness();
      addTearDown(harness.dispose);
      await harness.loadInitial();

      final String tooLong = 'a' * 2001;
      harness.controller.setAvailabilityDraft(tooLong);
      final ProfileActionResult availability = await harness.controller
          .saveProfile();
      expect(availability.isSuccess, isFalse);
      expect(availability.issue?.kind, ProfileIssueKind.availabilityTooLong);
      expect(harness.transport.requests, hasLength(1));
      harness.controller.setAvailabilityDraft('Weeknights.');
      expect(harness.controller.saveIssue, isNull);

      harness.controller.setPreferencesDraft(tooLong);
      final ProfileActionResult preferences = await harness.controller
          .saveProfile();
      expect(preferences.issue?.kind, ProfileIssueKind.preferencesTooLong);
      expect(harness.transport.requests, hasLength(1));
      harness.controller.setPreferencesDraft('Short.');
      expect(harness.controller.saveIssue, isNull);

      harness.controller.setBoundariesDraft(tooLong);
      final ProfileActionResult boundaries = await harness.controller
          .saveProfile();
      expect(boundaries.issue?.kind, ProfileIssueKind.boundariesTooLong);
      expect(harness.transport.requests, hasLength(1));
      harness.controller.setBoundariesDraft('Ask first.');
      expect(harness.controller.saveIssue, isNull);

      final String atLimit = 'b' * 2000;
      harness.controller.setAvailabilityDraft(atLimit);
      harness.controller.setPreferencesDraft(atLimit);
      harness.controller.setBoundariesDraft(atLimit);
      harness.transport.enqueueJson(
        200,
        body: ownerProfileJson(
          availabilityText: atLimit,
          preferencesText: atLimit,
          boundariesText: atLimit,
        ),
      );
      final ProfileActionResult accepted = await harness.controller
          .saveProfile();
      expect(accepted.isSuccess, isTrue);
      expect(harness.transport.requests, hasLength(2));
    });

    test('save failure keeps previous values and unsaved edits for retry, '
        'and duplicate submits are prevented', () async {
      final ProfileTestHarness harness = ProfileTestHarness();
      addTearDown(harness.dispose);
      await harness.loadInitial();

      harness.controller.setAvailabilityDraft('Only weekends.');
      harness.controller.setPreferencesDraft('Quiet mornings.');
      harness.transport.enqueueJson(500, body: errorJson());
      final ProfileActionResult failed = await harness.controller.saveProfile();
      expect(failed.isSuccess, isFalse);
      expect(failed.issue?.kind, ProfileIssueKind.serviceUnavailable);
      expect(
        harness.controller.saveIssue?.kind,
        ProfileIssueKind.serviceUnavailable,
      );
      expect(
        harness.controller.profile?.availabilityText,
        'Weeknights after 6pm and weekend mornings.',
      );
      expect(harness.controller.availabilityDraft, 'Only weekends.');
      expect(harness.controller.preferencesDraft, 'Quiet mornings.');
      expect(harness.controller.hasUnsavedChanges, isTrue);
      expect(harness.controller.canSave, isTrue);

      final Completer<CoreHttpResponse> pending = Completer<CoreHttpResponse>();
      harness.transport.handler = (CoreHttpRequest request, int index) =>
          pending.future;
      final Future<ProfileActionResult> inFlight = harness.controller
          .saveProfile();
      await Future<void>.delayed(Duration.zero);
      expect(harness.controller.isSaving, isTrue);
      expect(harness.controller.canSave, isFalse);
      final ProfileActionResult duplicate = await harness.controller
          .retrySave();
      expect(duplicate.isSuccess, isFalse);
      expect(duplicate.issue?.kind, ProfileIssueKind.busy);
      expect(harness.transport.requests, hasLength(3));

      pending.complete(
        CoreHttpResponse(
          statusCode: 200,
          headers: const <String, String>{'content-type': 'application/json'},
          body: jsonEncode(
            ownerProfileJson(
              availabilityText: 'Only weekends.',
              preferencesText: 'Quiet mornings.',
              boundariesText: 'Never share my home address without asking me.',
            ),
          ),
        ),
      );
      final ProfileActionResult saved = await inFlight;
      expect(saved.isSuccess, isTrue);
      expect(harness.controller.isSaving, isFalse);
      expect(harness.controller.saveIssue, isNull);
      expect(harness.controller.profile?.availabilityText, 'Only weekends.');
    });

    test(
      'retry save after a failure succeeds with the preserved drafts',
      () async {
        final ProfileTestHarness harness = ProfileTestHarness();
        addTearDown(harness.dispose);
        await harness.loadInitial();

        harness.controller.setBoundariesDraft('No travel planning.');
        harness.transport.enqueueJson(503, body: errorJson());
        await harness.controller.saveProfile();
        expect(harness.controller.saveIssue, isNotNull);

        harness.transport.enqueueJson(
          200,
          body: ownerProfileJson(boundariesText: 'No travel planning.'),
        );
        final ProfileActionResult retried = await harness.controller
            .retrySave();
        expect(retried.isSuccess, isTrue);
        expect(harness.controller.saveIssue, isNull);
        expect(
          harness.controller.profile?.boundariesText,
          'No travel planning.',
        );
        expect(harness.controller.hasUnsavedChanges, isFalse);
      },
    );

    test('maps Core Service errors and protocol failures without confirming '
        'state', () async {
      final ProfileTestHarness harness = ProfileTestHarness();
      addTearDown(harness.dispose);
      await harness.loadInitial();

      harness.transport.enqueueJson(
        429,
        body: errorJson(retryAfterSeconds: 12),
      );
      harness.controller.setAvailabilityDraft('Changed.');
      final ProfileActionResult throttled = await harness.controller
          .saveProfile();
      expect(throttled.issue?.kind, ProfileIssueKind.throttled);
      expect(throttled.issue?.retryAfterSeconds, 12);
      expect(
        harness.controller.profile?.availabilityText,
        'Weeknights after 6pm and weekend mornings.',
      );

      harness.transport.enqueueJson(403, body: errorJson());
      expect(
        (await harness.controller.retrySave()).issue?.kind,
        ProfileIssueKind.permissionDenied,
      );
      harness.transport.enqueueJson(409, body: errorJson());
      expect(
        (await harness.controller.retrySave()).issue?.kind,
        ProfileIssueKind.conflict,
      );
      harness.transport.enqueueJson(200, body: <String, Object?>{'id': 'op_1'});
      expect(
        (await harness.controller.retrySave()).issue?.kind,
        ProfileIssueKind.unexpectedResponse,
      );
      expect(
        harness.controller.profile?.availabilityText,
        'Weeknights after 6pm and weekend mornings.',
      );
      expect(harness.controller.availabilityDraft, 'Changed.');
    });

    test('maps 401 or an ended session to unauthorized without confirming '
        'state', () async {
      final ProfileTestHarness harness = ProfileTestHarness();
      addTearDown(harness.dispose);
      await harness.loadInitial();
      harness.controller.setAvailabilityDraft('Changed.');
      harness.transport.handler = (CoreHttpRequest request, int index) async {
        return CoreHttpResponse(
          statusCode: 401,
          headers: const <String, String>{'content-type': 'application/json'},
          body: jsonEncode(errorJson(code: 'unauthorized')),
        );
      };
      final ProfileActionResult result = await harness.controller.saveProfile();
      expect(result.issue?.kind, ProfileIssueKind.unauthorized);
      expect(harness.controller.saveIssue?.kind, ProfileIssueKind.unauthorized);
      expect(
        harness.controller.profile?.availabilityText,
        'Weeknights after 6pm and weekend mornings.',
      );
      expect(harness.controller.availabilityDraft, 'Changed.');
    });

    test('initial load failure leaves the profile unavailable and retry '
        'loads it', () async {
      final ProfileTestHarness harness = ProfileTestHarness();
      addTearDown(harness.dispose);

      harness.transport.enqueueJson(500, body: errorJson());
      await harness.controller.initialize();
      expect(harness.controller.hasLoaded, isTrue);
      expect(harness.controller.profile, isNull);
      expect(
        harness.controller.loadIssue?.kind,
        ProfileIssueKind.serviceUnavailable,
      );
      expect(harness.controller.canRetryLoad, isTrue);

      harness.transport.enqueueJson(200, body: ownerProfileJson());
      await harness.controller.refresh();
      expect(harness.controller.profile?.id, 'op_1');
      expect(harness.controller.loadIssue, isNull);
      expect(harness.controller.availabilityDraft, isNotEmpty);
    });

    test('refresh failure preserves unsaved edits, and a later retry keeps '
        'them while clearing the error', () async {
      final ProfileTestHarness harness = ProfileTestHarness();
      addTearDown(harness.dispose);
      await harness.loadInitial();

      harness.controller.setAvailabilityDraft('Unsaved availability draft.');
      harness.transport.enqueueJson(500, body: errorJson());
      await harness.controller.refresh();
      expect(
        harness.controller.loadIssue?.kind,
        ProfileIssueKind.serviceUnavailable,
      );
      expect(
        harness.controller.availabilityDraft,
        'Unsaved availability draft.',
      );
      expect(
        harness.controller.profile?.availabilityText,
        'Weeknights after 6pm and weekend mornings.',
      );
      expect(harness.controller.canSave, isFalse);

      harness.transport.enqueueJson(
        200,
        body: ownerProfileJson(
          preferencesText: 'Server value changed elsewhere.',
        ),
      );
      await harness.controller.refresh();
      expect(harness.controller.loadIssue, isNull);
      expect(
        harness.controller.availabilityDraft,
        'Unsaved availability draft.',
      );
      expect(
        harness.controller.preferencesDraft,
        'Keep plans short and confirm by message first.',
      );
      expect(harness.controller.canSave, isTrue);
    });

    test('offline reads the cached profile, disables saving, and blocks '
        'mutations without touching server state', () async {
      final InMemoryOfflineCacheStore store = InMemoryOfflineCacheStore();
      final ProfileTestHarness online = ProfileTestHarness(cacheStore: store);
      await online.loadInitial(
        profile: ownerProfileJson(
          availabilityText: 'Cached availability.',
          preferencesText: 'Cached preferences.',
          boundariesText: 'Cached boundaries.',
        ),
      );
      await online.dispose();

      final ProfileTestHarness offline = ProfileTestHarness(
        connection: ConnectionStatus.offline,
        cacheStore: store,
      );
      addTearDown(offline.dispose);
      await offline.controller.initialize();
      expect(offline.controller.isOffline, isTrue);
      expect(
        offline.controller.profile?.availabilityText,
        'Cached availability.',
      );
      expect(offline.controller.availabilityDraft, 'Cached availability.');
      expect(offline.transport.requests, isEmpty);
      expect(offline.controller.canSave, isFalse);

      offline.controller.setAvailabilityDraft('Offline draft.');
      expect(offline.controller.canSave, isFalse);
      final ProfileActionResult blocked = await offline.controller
          .saveProfile();
      expect(blocked.isSuccess, isFalse);
      expect(blocked.issue?.kind, ProfileIssueKind.offline);
      expect(
        offline.controller.profile?.availabilityText,
        'Cached availability.',
      );
      expect(offline.transport.requests, isEmpty);
    });

    test('offline with no cached profile shows no profile and retries after '
        'reconnect', () async {
      final ProfileTestHarness harness = ProfileTestHarness(
        connection: ConnectionStatus.offline,
      );
      addTearDown(harness.dispose);
      await harness.controller.initialize();
      expect(harness.controller.hasLoaded, isTrue);
      expect(harness.controller.profile, isNull);
      expect(harness.controller.loadIssue, isNull);
      expect(harness.controller.canRetryLoad, isFalse);

      harness.transport.enqueueJson(200, body: ownerProfileJson());
      harness.connectivity.setStatus(ConnectionStatus.online);
      await Future<void>.delayed(Duration.zero);
      await harness.controller.refresh();
      expect(harness.controller.profile?.id, 'op_1');
      expect(harness.controller.isOffline, isFalse);
      expect(harness.controller.canRetryLoad, isTrue);
    });

    test('going offline keeps unsaved drafts, and reconnecting reconciles '
        'before enabling save', () async {
      final InMemoryOfflineCacheStore store = InMemoryOfflineCacheStore();
      final ProfileTestHarness harness = ProfileTestHarness(cacheStore: store);
      addTearDown(harness.dispose);
      await harness.loadInitial();

      harness.controller.setPreferencesDraft('Draft kept across offline.');
      harness.connectivity.setStatus(ConnectionStatus.offline);
      expect(harness.controller.isOffline, isTrue);
      expect(harness.controller.canSave, isFalse);
      expect(harness.controller.preferencesDraft, 'Draft kept across offline.');

      final Completer<CoreHttpResponse> pending = Completer<CoreHttpResponse>();
      harness.transport.handler = (CoreHttpRequest request, int index) =>
          pending.future;
      harness.connectivity.setStatus(ConnectionStatus.online);
      expect(harness.controller.isOffline, isFalse);
      expect(harness.controller.canSave, isFalse);
      pending.complete(
        CoreHttpResponse(
          statusCode: 200,
          headers: const <String, String>{'content-type': 'application/json'},
          body: jsonEncode(ownerProfileJson()),
        ),
      );
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      expect(harness.controller.preferencesDraft, 'Draft kept across offline.');
      expect(harness.controller.canSave, isTrue);
    });
  });
}
