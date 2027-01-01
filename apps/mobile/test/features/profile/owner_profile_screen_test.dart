import 'dart:async';
import 'dart:convert';

import 'package:envoy/app/app_routes.dart';
import 'package:envoy/core/network/network.dart';
import 'package:envoy/core/offline/offline.dart';
import 'package:envoy/features/profile/profile.dart';
import 'package:envoy/widgets/widgets.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/network/fake_core_transport.dart';
import 'profile_test_harness.dart';

const Size _defaultSurface = Size(430, 932);
const String _availabilityKey = 'profile-availability-field';
const String _preferencesKey = 'profile-preferences-field';
const String _boundariesKey = 'profile-boundaries-field';

Future<void> _pumpScreen(
  WidgetTester tester,
  ProfileTestHarness harness, {
  ValueChanged<String>? onNavigate,
  Size size = _defaultSurface,
  bool settle = true,
  bool disableAnimations = true,
}) async {
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await pumpProfileSurface(
    tester,
    wrapProfileWidget(
      harness,
      OwnerProfileScreen(
        key: ObjectKey(harness),
        controller: harness.controller,
        onNavigate: onNavigate,
      ),
      disableAnimations: disableAnimations,
    ),
    size: size,
  );
  if (settle) {
    await tester.pumpAndSettle();
  }
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
  await tester.tap(finder);
  await tester.pump();
}

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pump();
}

Finder _field(String key) => find.descendant(
  of: find.byKey(ValueKey<String>(key)),
  matching: find.byType(TextField),
);

TextField _textField(WidgetTester tester, String key) =>
    tester.widget<TextField>(_field(key));

EnvoyPrimaryButton _saveButton(WidgetTester tester) =>
    tester.widget<EnvoyPrimaryButton>(
      find.byKey(const ValueKey<String>('profile-save')),
    );

void main() {
  group('Screen 14 Owner Profile /profile (FEAT-006, C-018)', () {
    testWidgets(
      'shows the profile form first, saves edits through C-018, and links '
      'to Agent Controls for policy limits',
      (WidgetTester tester) async {
        final ProfileTestHarness harness = ProfileTestHarness();
        addTearDown(harness.dispose);
        await harness.loadInitial();
        final List<String> navigated = <String>[];
        await _pumpScreen(tester, harness, onNavigate: navigated.add);

        expect(find.text('Owner profile'), findsOneWidget);
        expect(
          find.text(
            "Tell your personal agent when you're free, what you prefer, "
            'and where your boundaries are.',
          ),
          findsOneWidget,
        );
        expect(
          _textField(tester, _availabilityKey).decoration?.labelText,
          'Availability',
        );
        expect(
          _textField(tester, _preferencesKey).decoration?.labelText,
          'Preferences',
        );
        expect(
          _textField(tester, _boundariesKey).decoration?.labelText,
          'Boundaries',
        );
        expect(
          _textField(tester, _availabilityKey).controller?.text,
          'Weeknights after 6pm and weekend mornings.',
        );
        expect(_saveButton(tester).onPressed, isNull);
        expect(
          find.byKey(const ValueKey<String>('profile-form')),
          findsOneWidget,
        );
        expect(find.byType(EnvoyEmptyView), findsNothing);
        expect(
          find.text(
            'Saved details stay available to your personal agent only inside '
            'the policy you set.',
          ),
          findsOneWidget,
        );

        await _tap(
          tester,
          find.byKey(const ValueKey<String>('profile-policy-link')),
        );
        expect(navigated, <String>[AppRoutes.agentControls]);

        await tester.enterText(
          _field(_availabilityKey),
          'Weeknights after 8pm.',
        );
        await tester.pump();
        expect(harness.controller.canSave, isTrue);
        expect(_saveButton(tester).onPressed, isNotNull);

        harness.transport.enqueueJson(
          200,
          body: ownerProfileJson(availabilityText: 'Weeknights after 8pm.'),
        );
        await _tap(tester, find.byKey(const ValueKey<String>('profile-save')));
        await _settle(tester);
        expect(
          harness.controller.profile?.availabilityText,
          'Weeknights after 8pm.',
        );
        expect(find.text('Owner profile saved.'), findsOneWidget);
        expect(_saveButton(tester).onPressed, isNull);
      },
    );

    testWidgets(
      'empty profile shows the no owner profile illustration with the '
      'availability field action and clears back to empty after saving',
      (WidgetTester tester) async {
        final ProfileTestHarness harness = ProfileTestHarness();
        addTearDown(harness.dispose);
        await harness.loadInitial(profile: emptyOwnerProfileJson());
        final SemanticsHandle semantics = tester.ensureSemantics();
        await _pumpScreen(tester, harness);

        final EnvoyEmptyView emptyView = tester.widget<EnvoyEmptyView>(
          find.byKey(const ValueKey<String>('profile-empty')),
        );
        expect(emptyView.illustration, EnvoyRouteAsset.noOwnerProfileRoute);
        expect(emptyView.actionLabel, 'Fill in availability');
        expect(find.text('No profile details yet'), findsOneWidget);
        final SemanticsNode illustrationSemantics = tester.getSemantics(
          find.byType(EnvoyRouteIllustration),
        );
        expect(illustrationSemantics.label, contains('owner profile'));
        expect(
          tester
              .widget<EnvoyRouteIllustration>(
                find.byType(EnvoyRouteIllustration),
              )
              .asset,
          EnvoyRouteAsset.noOwnerProfileRoute,
        );
        expect(_field(_availabilityKey), findsOneWidget);
        expect(_field(_preferencesKey), findsOneWidget);
        expect(_field(_boundariesKey), findsOneWidget);
        expect(_saveButton(tester).onPressed, isNull);

        await _tap(tester, find.text('Fill in availability'));
        await _settle(tester);
        expect(
          _textField(tester, _availabilityKey).focusNode?.hasFocus,
          isTrue,
        );

        await tester.enterText(
          _field(_availabilityKey),
          'Weeknights after 6pm.',
        );
        await tester.pump();
        expect(
          find.byKey(const ValueKey<String>('profile-empty')),
          findsNothing,
        );
        harness.transport.enqueueJson(
          200,
          body: ownerProfileJson(
            availabilityText: 'Weeknights after 6pm.',
            preferencesText: '',
            boundariesText: '',
          ),
        );
        await _tap(tester, find.byKey(const ValueKey<String>('profile-save')));
        await _settle(tester);
        expect(
          harness.controller.profile?.availabilityText,
          'Weeknights after 6pm.',
        );

        await tester.enterText(_field(_availabilityKey), '');
        await tester.pump();
        expect(harness.controller.canSave, isTrue);
        harness.transport.enqueueJson(200, body: emptyOwnerProfileJson());
        await _tap(tester, find.byKey(const ValueKey<String>('profile-save')));
        await _settle(tester);
        expect(jsonBodyOf(harness.transport.requests.last), <String, Object?>{
          'availabilityText': '',
          'preferencesText': '',
          'boundariesText': '',
        });
        expect(harness.controller.isProfileEmpty, isTrue);
        expect(
          find.byKey(const ValueKey<String>('profile-empty')),
          findsOneWidget,
        );
        semantics.dispose();
      },
    );

    testWidgets(
      'initial load error shows inline retry and loads the form on retry',
      (WidgetTester tester) async {
        final ProfileTestHarness harness = ProfileTestHarness();
        addTearDown(harness.dispose);
        harness.transport.enqueueJson(500, body: errorJson());
        await _pumpScreen(tester, harness);

        expect(
          find.text("We couldn't load your owner profile"),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey<String>('profile-load-error')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey<String>('profile-form')),
          findsNothing,
        );

        harness.transport.enqueueJson(200, body: ownerProfileJson());
        await _tap(tester, find.text('Retry'));
        await _settle(tester);
        expect(
          find.byKey(const ValueKey<String>('profile-load-error')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey<String>('profile-form')),
          findsOneWidget,
        );
        expect(harness.controller.profile?.id, 'op_1');
      },
    );

    testWidgets(
      'refresh error keeps unsaved edits in the form and retry clears the '
      'error without losing them',
      (WidgetTester tester) async {
        final ProfileTestHarness harness = ProfileTestHarness();
        addTearDown(harness.dispose);
        await harness.loadInitial();
        await _pumpScreen(tester, harness);

        await tester.enterText(
          _field(_availabilityKey),
          'My unsaved availability.',
        );
        await tester.pump();

        harness.connectivity.setStatus(ConnectionStatus.offline);
        await tester.pump();
        harness.transport.enqueueJson(500, body: errorJson());
        harness.connectivity.setStatus(ConnectionStatus.online);
        await _settle(tester);

        expect(
          find.text("We couldn't refresh your owner profile"),
          findsOneWidget,
        );
        expect(
          _textField(tester, _availabilityKey).controller?.text,
          'My unsaved availability.',
        );
        expect(
          harness.controller.profile?.availabilityText,
          'Weeknights after 6pm and weekend mornings.',
        );
        expect(_saveButton(tester).onPressed, isNull);

        harness.transport.enqueueJson(
          200,
          body: ownerProfileJson(preferencesText: 'Server refresh value.'),
        );
        await _tap(
          tester,
          find.descendant(
            of: find.byKey(const ValueKey<String>('profile-refresh-error')),
            matching: find.text('Retry'),
          ),
        );
        await _settle(tester);
        expect(
          find.byKey(const ValueKey<String>('profile-refresh-error')),
          findsNothing,
        );
        expect(
          _textField(tester, _availabilityKey).controller?.text,
          'My unsaved availability.',
        );
        expect(harness.controller.canSave, isTrue);
      },
    );

    testWidgets(
      'offline cached profile is readable and read-only with save disabled '
      'and a stated reason',
      (WidgetTester tester) async {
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

        final ProfileTestHarness harness = ProfileTestHarness(
          connection: ConnectionStatus.offline,
          cacheStore: store,
        );
        addTearDown(harness.dispose);
        await harness.controller.initialize();
        await _pumpScreen(tester, harness);

        expect(find.text("You're offline"), findsWidgets);
        expect(
          find.text(
            'Showing the owner profile saved on this device. Reconnect to '
            'save changes.',
          ),
          findsOneWidget,
        );
        expect(
          find.text(
            'Saving your owner profile is unavailable until you reconnect.',
          ),
          findsOneWidget,
        );
        expect(_textField(tester, _availabilityKey).readOnly, isTrue);
        expect(_textField(tester, _preferencesKey).readOnly, isTrue);
        expect(_textField(tester, _boundariesKey).readOnly, isTrue);
        expect(
          _textField(tester, _availabilityKey).controller?.text,
          'Cached availability.',
        );
        expect(_saveButton(tester).onPressed, isNull);
        expect(harness.transport.requests, isEmpty);
      },
    );

    testWidgets(
      'offline with no cached profile shows the offline treatment without a '
      'form',
      (WidgetTester tester) async {
        final ProfileTestHarness harness = ProfileTestHarness(
          connection: ConnectionStatus.offline,
        );
        addTearDown(harness.dispose);
        await harness.controller.initialize();
        await _pumpScreen(tester, harness);

        expect(
          find.byKey(const ValueKey<String>('profile-offline-notice')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey<String>('profile-offline-unavailable')),
          findsOneWidget,
        );
        expect(
          find.text('Reconnect to load and edit your owner profile.'),
          findsWidgets,
        );
        expect(
          find.byKey(const ValueKey<String>('profile-form')),
          findsNothing,
        );
      },
    );

    testWidgets(
      'validation refuses an over-long field with an inline field error and '
      'no save request',
      (WidgetTester tester) async {
        final ProfileTestHarness harness = ProfileTestHarness();
        addTearDown(harness.dispose);
        await harness.loadInitial();
        await _pumpScreen(tester, harness);
        final int requestsBefore = harness.transport.requests.length;

        harness.controller.setAvailabilityDraft('a' * 2001);
        await tester.pump();
        await _tap(tester, find.byKey(const ValueKey<String>('profile-save')));
        await _settle(tester);

        expect(
          find.text('Availability must be 2,000 characters or fewer.'),
          findsOneWidget,
        );
        expect(
          harness.controller.saveIssue?.kind,
          ProfileIssueKind.availabilityTooLong,
        );
        expect(harness.transport.requests, hasLength(requestsBefore));
        expect(
          find.byKey(const ValueKey<String>('profile-save-error')),
          findsNothing,
        );

        await tester.enterText(_field(_availabilityKey), 'Valid availability.');
        await tester.pumpAndSettle();
        expect(harness.controller.availabilityDraft, 'Valid availability.');
        expect(harness.controller.saveIssue, isNull);
        expect(
          find.text('Availability must be 2,000 characters or fewer.'),
          findsNothing,
        );
      },
    );

    testWidgets(
      'save error shows inline retry while preserving previous values and '
      'unsaved edits, then saves on retry',
      (WidgetTester tester) async {
        final ProfileTestHarness harness = ProfileTestHarness();
        addTearDown(harness.dispose);
        await harness.loadInitial();
        await _pumpScreen(tester, harness);

        await tester.enterText(
          _field(_availabilityKey),
          'Updated availability.',
        );
        await tester.enterText(_field(_boundariesKey), 'Updated boundaries.');
        await tester.pump();
        harness.transport.enqueueJson(500, body: errorJson());
        await _tap(tester, find.byKey(const ValueKey<String>('profile-save')));
        await _settle(tester);

        expect(
          find.text("We couldn't save your owner profile"),
          findsOneWidget,
        );
        expect(
          find.text(
            'Envoy is having trouble right now. Try again in a moment.',
          ),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey<String>('profile-save-error')),
          findsOneWidget,
        );
        expect(
          _textField(tester, _availabilityKey).controller?.text,
          'Updated availability.',
        );
        expect(
          _textField(tester, _boundariesKey).controller?.text,
          'Updated boundaries.',
        );
        expect(
          harness.controller.profile?.availabilityText,
          'Weeknights after 6pm and weekend mornings.',
        );
        expect(
          harness.controller.profile?.boundariesText,
          'Never share my home address without asking me.',
        );
        expect(_saveButton(tester).onPressed, isNotNull);
        expect(
          find.descendant(
            of: find.byKey(const ValueKey<String>('profile-save-error')),
            matching: find.text('Retry'),
          ),
          findsOneWidget,
        );

        harness.transport.enqueueJson(
          200,
          body: ownerProfileJson(
            availabilityText: 'Updated availability.',
            boundariesText: 'Updated boundaries.',
          ),
        );
        await _tap(
          tester,
          find.descendant(
            of: find.byKey(const ValueKey<String>('profile-save-error')),
            matching: find.text('Retry'),
          ),
        );
        await _settle(tester);
        expect(
          find.byKey(const ValueKey<String>('profile-save-error')),
          findsNothing,
        );
        expect(
          harness.controller.profile?.availabilityText,
          'Updated availability.',
        );
        expect(
          harness.controller.profile?.boundariesText,
          'Updated boundaries.',
        );
        expect(find.text('Owner profile saved.'), findsOneWidget);
      },
    );

    testWidgets(
      'saving state disables the action and fields and prevents a duplicate '
      'submit',
      (WidgetTester tester) async {
        final ProfileTestHarness harness = ProfileTestHarness();
        addTearDown(harness.dispose);
        await harness.loadInitial();
        await _pumpScreen(tester, harness);

        await tester.enterText(
          _field(_availabilityKey),
          'Pending availability.',
        );
        await tester.pump();
        final Completer<CoreHttpResponse> pending =
            Completer<CoreHttpResponse>();
        harness.transport.handler = (CoreHttpRequest request, int index) =>
            pending.future;
        await _tap(tester, find.byKey(const ValueKey<String>('profile-save')));
        await tester.pump();

        expect(find.text('Saving profile…'), findsOneWidget);
        expect(_saveButton(tester).loading, isTrue);
        expect(_saveButton(tester).onPressed, isNull);
        expect(_textField(tester, _availabilityKey).enabled, isFalse);
        expect(harness.controller.isSaving, isTrue);
        expect(harness.transport.requests, hasLength(2));

        pending.complete(
          CoreHttpResponse(
            statusCode: 200,
            headers: const <String, String>{'content-type': 'application/json'},
            body: jsonEncode(
              ownerProfileJson(availabilityText: 'Pending availability.'),
            ),
          ),
        );
        await _settle(tester);
        expect(harness.controller.isSaving, isFalse);
        expect(_textField(tester, _availabilityKey).enabled, isTrue);
        expect(find.text('Owner profile saved.'), findsOneWidget);
      },
    );
  });
}
