import 'package:envoy/core/contracts/contracts.dart';
import 'package:flutter_test/flutter_test.dart';

import '../network/fake_core_transport.dart';

Map<String, Object?> _privacyExportJson() {
  return <String, Object?>{
    'exportedAt': '2026-12-29T09:00:00.000Z',
    'account': <String, Object?>{},
    'personalAgent': <String, Object?>{},
    'ownerProfile': <String, Object?>{},
    'responseDesign': <String, Object?>{},
    'legalAcceptances': <Object?>[],
    'friendships': <Object?>[],
    'friendGroups': <Object?>[],
    'friendGroupMembers': <Object?>[],
    'ownerSessions': <Object?>[],
    'sessionMessages': <Object?>[],
    'friendThreads': <Object?>[],
    'threadParticipants': <Object?>[],
    'threadMessages': <Object?>[],
    'confirmedMemories': <Object?>[],
    'policyRules': <Object?>[],
    'approvals': <Object?>[],
    'connectedAccounts': <Object?>[],
    'connectedActions': <Object?>[],
    'actionLogEntries': <Object?>[],
    'notifications': <Object?>[],
    'safetyReports': <Object?>[],
    'privacyRequests': <Object?>[],
    'paymentMethods': <Object?>[],
    'modelUsageRecords': <Object?>[],
  };
}

Matcher _contractError(String path) {
  return throwsA(
    isA<ContractValidationException>().having(
      (ContractValidationException error) => error.issues
          .map((ContractValidationIssue issue) => issue.path)
          .toList(),
      'paths',
      contains(path),
    ),
  );
}

void main() {
  group('C-002..C-008 auth and legal models', () {
    test(
      'parses SignUpResult with and without a provisioned personal agent',
      () {
        final SignUpResult withAgent = SignUpResult.fromJson(
          signUpResultJson(),
        );
        expect(withAgent.account.id, 'acc_1');
        expect(withAgent.personalAgent?.status, PersonalAgentStatus.active);
        expect(withAgent.legalAcceptances, hasLength(3));
        expect(withAgent.expiresAt.isUtc, isTrue);

        final SignUpResult pending = SignUpResult.fromJson(
          signUpResultJson(includeAgent: false),
        );
        expect(pending.personalAgent, isNull);
      },
    );

    test(
      'parses every SignInResult state and requires its continuation fields',
      () {
        final SignInResult signedIn = SignInResult.fromJson(<String, Object?>{
          'status': 'signedIn',
          'accessToken': 'a',
          'refreshToken': 'r',
          'expiresAt': '2026-12-30T09:00:00.000Z',
          'session': sessionJson(),
          'account': accountJson(),
          'personalAgent': personalAgentJson(),
        });
        expect(signedIn.status, SignInStatus.signedIn);
        expect(signedIn.personalAgent?.id, 'pa_1');

        final SignInResult mfa = SignInResult.fromJson(<String, Object?>{
          'status': 'mfaRequired',
          'mfaChallengeId': 'mfa_1',
        });
        expect(mfa.mfaChallengeId, 'mfa_1');

        final SignInResult legal = SignInResult.fromJson(<String, Object?>{
          'status': 'legalReacceptanceRequired',
          'reacceptanceToken': 're_1',
          'pendingLegalDocuments': <Object?>[
            legalDocumentJson(documentType: 'privacy'),
          ],
        });
        expect(
          legal.pendingLegalDocuments?.single.documentType,
          LegalDocumentType.privacy,
        );

        final SignInResult reactivation = SignInResult.fromJson(
          <String, Object?>{
            'status': 'reactivationRequired',
            'reactivationToken': 'react_1',
          },
        );
        expect(reactivation.reactivationToken, 'react_1');

        expect(
          () => SignInResult.fromJson(<String, Object?>{
            'status': 'signedIn',
            'accessToken': 'a',
          }),
          _contractError('signInResult.accessToken'),
        );
        expect(
          () =>
              SignInResult.fromJson(<String, Object?>{'status': 'mfaRequired'}),
          _contractError('signInResult.mfaChallengeId'),
        );
        expect(
          () => SignInResult.fromJson(<String, Object?>{
            'status': 'legalReacceptanceRequired',
            'reacceptanceToken': 're_1',
          }),
          _contractError('signInResult.reacceptanceToken'),
        );
        expect(
          () => SignInResult.fromJson(<String, Object?>{
            'status': 'reactivationRequired',
          }),
          _contractError('signInResult.reactivationToken'),
        );
      },
    );

    test(
      'parses AccountView and rejects unknown keys and broken value rules',
      () {
        final AccountView account = AccountView.fromJson(
          accountJson(
            mfaEnabled: true,
            spendLimitMinor: 2500,
            spendCurrency: 'USD',
            pendingEmail: 'new@example.com',
          ),
        );
        expect(account.mfaEnabled, isTrue);
        expect(account.spendLimitMinor, 2500);
        expect(account.pendingEmail, 'new@example.com');

        expect(account.toJson()['displayName'], 'Maya');
        expect(
          () => AccountView.fromJson(<String, Object?>{
            ...accountJson(),
            'externalSubjectId': 'provider-secret',
          }),
          _contractError('account.externalSubjectId'),
        );
        expect(
          () => AccountView.fromJson(accountJson(spendLimitMinor: 100)),
          _contractError('account.spendCurrency'),
        );
        expect(
          () => AccountView.fromJson(<String, Object?>{
            ...accountJson(),
            'email': 'not-an-email',
          }),
          _contractError('account.email'),
        );
        expect(
          () => AccountView.fromJson(<String, Object?>{
            ...accountJson(),
            'status': 'paused',
          }),
          _contractError('account.status'),
        );
        expect(
          () => AccountView.fromJson(<String, Object?>{
            ...accountJson(),
            'createdAt': '2026-12-29',
          }),
          _contractError('account.createdAt'),
        );
      },
    );

    test('parses legal acceptance status and legal document list', () {
      final LegalAcceptanceStatus status = LegalAcceptanceStatus.fromJson(
        <String, Object?>{
          'currentDocument': legalDocumentJson(),
          'accepted': legalAcceptanceJson(),
          'requiresAcceptance': false,
        },
      );
      expect(status.requiresAcceptance, isFalse);
      expect(status.currentDocument.documentType, LegalDocumentType.terms);

      final LegalAcceptanceStatus pending = LegalAcceptanceStatus.fromJson(
        <String, Object?>{
          'currentDocument': legalDocumentJson(version: '2.0'),
          'requiresAcceptance': true,
        },
      );
      expect(pending.accepted, isNull);
      expect(pending.requiresAcceptance, isTrue);

      final List<LegalDocument> documents = readItemsEnvelope<LegalDocument>(
        <String, Object?>{
          'items': <Object?>[legalDocumentJson()],
        },
        contractId: 'C-007',
        path: 'items',
        parse: LegalDocument.fromJson,
      );
      expect(documents, hasLength(1));
    });

    test('parses SessionCredentials and rejects token type drift', () {
      final SessionCredentials credentials = SessionCredentials.fromJson(
        <String, Object?>{
          'accessToken': 'access-2',
          'refreshToken': 'refresh-2',
          'expiresAt': '2026-12-30T09:00:00.000Z',
          'session': sessionJson(),
        },
      );
      expect(credentials.accessToken, 'access-2');
      expect(credentials.session.status, AccountSessionStatus.active);

      expect(
        () => SessionCredentials.fromJson(<String, Object?>{
          'accessToken': 7,
          'refreshToken': 'refresh-2',
          'expiresAt': '2026-12-30T09:00:00.000Z',
          'session': sessionJson(),
        }),
        _contractError('sessionCredentials.accessToken'),
      );
    });
  });

  group('C-008..C-018 account, privacy, and profile models', () {
    test('parses onboarding state, owner profile, and privacy request', () {
      final OnboardingState onboarding = OnboardingState.fromJson(
        <String, Object?>{
          'onboardingCompletedAt': '2026-12-29T11:00:00.000Z',
          'steps': <Object?>[
            <String, Object?>{'step': 'ownerProfile', 'complete': true},
            <String, Object?>{'step': 'paymentMethods', 'complete': false},
          ],
        },
      );
      expect(onboarding.steps.first.step, OnboardingStepKey.ownerProfile);
      expect(onboarding.steps.last.complete, isFalse);

      final OwnerProfile profile = OwnerProfile.fromJson(<String, Object?>{
        'id': 'op_1',
        'accountId': 'acc_1',
        'availabilityText': 'Weeknights',
        'preferencesText': '',
        'boundariesText': 'No calls',
        'createdAt': '2026-12-29T09:00:00.000Z',
        'updatedAt': '2026-12-29T09:00:00.000Z',
      });
      expect(profile.preferencesText, isEmpty);

      final PrivacyRequest request = PrivacyRequest.fromJson(<String, Object?>{
        'id': 'pr_1',
        'accountId': 'acc_1',
        'requestType': 'export',
        'status': 'completed',
        'requestedAt': '2026-12-29T09:00:00.000Z',
        'completedAt': '2026-12-29T09:05:00.000Z',
        'updatedAt': '2026-12-29T09:05:00.000Z',
      });
      expect(request.requestType, PrivacyRequestType.export);
      expect(request.status, PrivacyRequestStatus.completed);
    });

    test(
      'parses PrivacyExport categories and enforces FEAT-014 exclusions',
      () {
        final PrivacyExport export = PrivacyExport.fromJson(
          _privacyExportJson(),
        );
        expect(export.exportedAt.isUtc, isTrue);
        expect(export.categories.keys, hasLength(24));
        expect(export['account'], isA<Map>());

        final Map<String, Object?> withPushToken = _privacyExportJson();
        withPushToken['connectedAccounts'] = <Object?>[
          <String, Object?>{'id': 'ca_1', 'pushToken': 'secret'},
        ];
        expect(
          () => PrivacyExport.fromJson(withPushToken),
          _contractError('privacyExport.connectedAccounts[0].pushToken'),
        );

        final Map<String, Object?> missingCategory = _privacyExportJson()
          ..remove('safetyReports');
        expect(
          () => PrivacyExport.fromJson(missingCategory),
          _contractError('privacyExport.safetyReports'),
        );

        final Map<String, Object?> wrongType = _privacyExportJson();
        wrongType['account'] = <Object?>[];
        expect(
          () => PrivacyExport.fromJson(wrongType),
          _contractError('privacyExport.account'),
        );
      },
    );

    test('validates AccountSettingsUpdate shape and clearing semantics', () {
      expect(
        const AccountSettingsUpdate(displayName: 'Maya K').toJson(),
        <String, Object?>{'displayName': 'Maya K'},
      );
      expect(
        const AccountSettingsUpdate(clearSpendLimit: true).toJson(),
        <String, Object?>{'spendLimitMinor': null, 'spendCurrency': null},
      );
      expect(
        const AccountSettingsUpdate(
          spendLimitMinor: 500,
          spendCurrency: 'EUR',
        ).toJson(),
        <String, Object?>{'spendLimitMinor': 500, 'spendCurrency': 'EUR'},
      );

      expect(
        () => const AccountSettingsUpdate().toJson(),
        _contractError('(request)'),
      );
      expect(
        () => const AccountSettingsUpdate(displayName: '').toJson(),
        _contractError('displayName'),
      );
      expect(
        () => const AccountSettingsUpdate(spendLimitMinor: 100).toJson(),
        _contractError('spendCurrency'),
      );
      expect(
        () => const AccountSettingsUpdate(
          clearSpendLimit: true,
          spendLimitMinor: 100,
          spendCurrency: 'USD',
        ).toJson(),
        _contractError('spendLimitMinor'),
      );
      expect(
        () => const AccountSettingsUpdate(spendCurrency: 'usd').toJson(),
        _contractError('spendCurrency'),
      );
    });

    test('validates email change and profile request bodies', () {
      expect(
        () => const EmailChangeRequest(email: 'bad').toJson(),
        _contractError('email'),
      );
      expect(
        const OwnerProfileUpdate(
          availabilityText: '',
          preferencesText: '',
          boundariesText: '',
        ).toJson(),
        containsPair('availabilityText', ''),
      );
      expect(
        () => OwnerProfileUpdate(
          availabilityText: 'a' * 2001,
          preferencesText: '',
          boundariesText: '',
        ).toJson(),
        _contractError('availabilityText'),
      );
    });
  });

  group('C-019..C-024 friend models', () {
    test('parses friendship and friend group views', () {
      final FriendshipView view = FriendshipView.fromJson(friendshipViewJson());
      expect(view.friendship.status, FriendshipStatus.active);
      expect(view.direction, FriendshipDirection.received);
      expect(view.otherAccount.displayName, 'Sam');

      final FriendGroupView group = FriendGroupView.fromJson(<String, Object?>{
        'friendGroup': <String, Object?>{
          'id': 'fg_1',
          'ownerAccountId': 'acc_1',
          'name': 'Weekend crew',
          'createdAt': '2026-12-29T09:00:00.000Z',
          'updatedAt': '2026-12-29T09:00:00.000Z',
        },
        'members': <Object?>[
          <String, Object?>{
            'membership': <String, Object?>{
              'id': 'fgm_1',
              'friendGroupId': 'fg_1',
              'memberAccountId': 'acc_2',
              'createdAt': '2026-12-29T09:00:00.000Z',
            },
            'member': <String, Object?>{'id': 'acc_2', 'displayName': 'Sam'},
          },
        ],
      });
      expect(group.members.single.member.id, 'acc_2');
      expect(group.friendGroup.name, 'Weekend crew');

      expect(
        () => FriendshipView.fromJson(<String, Object?>{
          ...friendshipViewJson(),
          'direction': 'both',
        }),
        _contractError('friendshipView.direction'),
      );
    });

    test('validates friend request bodies', () {
      expect(
        const FriendInviteRequest(email: 'sam@example.com').toJson(),
        <String, Object?>{'email': 'sam@example.com'},
      );
      expect(
        () => const FriendInviteRequest(email: '').toJson(),
        _contractError('email'),
      );
      expect(
        () => const FriendGroupUpdateRequest().toJson(),
        _contractError('(request)'),
      );
      expect(
        () => FriendGroupCreateRequest(
          name: 'x' * 51,
          memberAccountIds: <String>['acc_2'],
        ).toJson(),
        _contractError('name'),
      );
    });
  });

  group('C-050..C-054 notification, device, and safety models', () {
    test('parses notification page and rejects bad unread counts', () {
      final NotificationPage page = NotificationPage.fromJson(<String, Object?>{
        'items': <Object?>[notificationJson()],
        'nextCursor': 'cursor-2',
        'unreadCount': 4,
      });
      expect(page.items.single.kind, NotificationKind.approvalRequest);
      expect(page.items.single.actingPersonalAgentId, 'pa_1');
      expect(page.nextCursor, 'cursor-2');
      expect(page.unreadCount, 4);

      expect(
        () => NotificationPage.fromJson(<String, Object?>{
          'items': <Object?>[],
          'unreadCount': -1,
        }),
        _contractError('notificationPage.unreadCount'),
      );
      expect(
        () => Notification.fromJson(<String, Object?>{
          ...notificationJson(),
          'summary': 's' * 501,
        }),
        _contractError('notification.summary'),
      );
    });

    test('parses device registration view that omits pushToken', () {
      final DeviceRegistrationView view = DeviceRegistrationView.fromJson(
        <String, Object?>{
          'id': 'dev_1',
          'accountId': 'acc_1',
          'platform': 'android',
          'status': 'active',
          'createdAt': '2026-12-29T09:00:00.000Z',
          'updatedAt': '2026-12-29T09:00:00.000Z',
        },
      );
      expect(view.platform, Platform.android);
      expect(view.status, DeviceRegistrationStatus.active);

      expect(
        () => DeviceRegistrationView.fromJson(<String, Object?>{
          'id': 'dev_1',
          'accountId': 'acc_1',
          'platform': 'android',
          'pushToken': 'token-must-not-enter-app',
          'status': 'active',
          'createdAt': '2026-12-29T09:00:00.000Z',
          'updatedAt': '2026-12-29T09:00:00.000Z',
        }),
        _contractError('deviceRegistration.pushToken'),
      );
    });

    test('parses safety report and validates safety request bounds', () {
      final SafetyReport report = SafetyReport.fromJson(safetyReportJson());
      expect(report.reasonCode, SafetyReportReason.spam);
      expect(report.status, SafetyReportStatus.open);

      expect(
        const SafetyReportRequest(reasonCode: SafetyReportReason.spam).toJson(),
        <String, Object?>{'reasonCode': 'spam'},
      );
      expect(
        () => SafetyReportRequest(descriptionText: 'd' * 2001).toJson(),
        _contractError('descriptionText'),
      );
      expect(
        () => DeviceRegistrationRequest(
          platform: Platform.ios,
          pushToken: 'p' * 501,
        ).toJson(),
        _contractError('pushToken'),
      );
    });
  });

  group('Error payload and request shape validation', () {
    test('parses CoreApiError and rejects malformed error payloads', () {
      final CoreApiError error = CoreApiError.fromJson(
        errorJson(
          code: 'rate_limited',
          message: 'Wait before trying again.',
          retryAfterSeconds: 30,
          correlationId: 'corr-1',
        ),
        contractId: 'C-011',
      );
      expect(error.code, 'rate_limited');
      expect(error.retryAfterSeconds, 30);
      expect(error.correlationId, 'corr-1');

      expect(
        () => CoreApiError.fromJson(<String, Object?>{'code': 'only'}),
        _contractError('error.message'),
      );
      expect(
        () => CoreApiError.fromJson(<String, Object?>{
          'code': 'x',
          'message': 'y',
          'retryAfterSeconds': -1,
        }),
        _contractError('error.retryAfterSeconds'),
      );
      expect(
        () => CoreApiError.fromJson(<String, Object?>{
          'code': 'x',
          'message': 'y',
          'extra': true,
        }),
        _contractError('error.extra'),
      );
    });

    test('validates sign-up legal acceptance minimum and date-time', () {
      const AccountSignUpRequest valid = AccountSignUpRequest(
        identityAssertion: 'assertion',
        displayName: 'Maya',
        locale: 'en-US',
        ageConfirmed: true,
        legalAcceptances: <LegalAcceptanceSubmission>[
          LegalAcceptanceSubmission(
            documentType: LegalDocumentType.terms,
            documentVersion: '1.0',
          ),
          LegalAcceptanceSubmission(
            documentType: LegalDocumentType.privacy,
            documentVersion: '1.0',
          ),
          LegalAcceptanceSubmission(
            documentType: LegalDocumentType.aiDisclosure,
            documentVersion: '1.0',
          ),
        ],
        deviceLabel: 'Maya iPhone',
        platform: Platform.ios,
      );
      expect(valid.toJson()['platform'], 'ios');
      expect(valid.toJson()['legalAcceptances'], hasLength(3));

      expect(
        () => const AccountSignUpRequest(
          identityAssertion: 'assertion',
          displayName: 'Maya',
          locale: 'en-US',
          ageConfirmed: true,
          legalAcceptances: <LegalAcceptanceSubmission>[
            LegalAcceptanceSubmission(
              documentType: LegalDocumentType.terms,
              documentVersion: '1.0',
            ),
          ],
          deviceLabel: 'Maya iPhone',
          platform: Platform.ios,
        ).toJson(),
        _contractError('legalAcceptances'),
      );
    });
  });
}
