/// Localization delegates registered by the Envoy app root
/// (`docs/Envoy/branding.md` § Internationalization & Localization, NFR-027).
///
/// Combines the shared catalog and material delegates with the app-shell
/// catalog and every implemented feature catalog so each screen resolves its
/// own copy. The root catalog keeps cross-feature shell copy; feature folders
/// own their screen copy.
library;

import 'package:flutter/widgets.dart';

import '../features/agent_controls/l10n/agent_controls_l10n.dart';
import '../features/approvals/l10n/approvals_l10n.dart';
import '../features/auth/recover_access/l10n/recover_access_l10n.dart';
import '../features/auth/sign_in/l10n/sign_in_l10n.dart';
import '../features/auth/sign_up/l10n/sign_up_l10n.dart';
import '../features/friends/l10n/friends_l10n.dart';
import '../features/memory/l10n/memory_l10n.dart';
import '../features/notifications/l10n/notifications_l10n.dart';
import '../features/onboarding/l10n/onboarding_l10n.dart';
import '../features/profile/l10n/profile_l10n.dart';
import '../features/safety/l10n/safety_l10n.dart';
import '../features/sessions/owner_session/l10n/owner_session_l10n.dart';
import '../features/sessions/owner_sessions/l10n/owner_sessions_l10n.dart';
import '../features/settings/l10n/settings_l10n.dart';
import '../l10n/l10n.dart';
import 'l10n/app_shell_l10n.dart';

/// Complete delegate list for `MaterialApp` / `MaterialApp.router`.
final List<LocalizationsDelegate<dynamic>> appLocalizationsDelegates =
    List<LocalizationsDelegate<dynamic>>.unmodifiable(
      <LocalizationsDelegate<dynamic>>[
        ...envoyLocalizationsDelegates,
        ...appShellLocalizationsDelegates,
        ...signInLocalizationsDelegates,
        ...signUpLocalizationsDelegates,
        ...recoverAccessLocalizationsDelegates,
        ...onboardingLocalizationsDelegates,
        ...friendsLocalizationsDelegates,
        ...notificationsLocalizationsDelegates,
        ...settingsLocalizationsDelegates,
        ...safetyLocalizationsDelegates,
        ...ownerSessionsLocalizationsDelegates,
        ...ownerSessionLocalizationsDelegates,
        ...agentControlsLocalizationsDelegates,
        ...memoryLocalizationsDelegates,
        ...approvalsLocalizationsDelegates,
        ...profileLocalizationsDelegates,
      ],
    );
