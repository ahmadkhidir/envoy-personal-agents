import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'app/app.dart';
import 'app/app_shell_controller.dart';
import 'core/auth/firebase_auth_gateway.dart';
import 'core/providers.dart';
import 'core/push/firebase_push_gateway.dart';
import 'firebase_options.dart';

/// Boots the app after initializing Firebase with the platform client options.
///
/// Client configuration is non-secret and server credentials never enter the
/// mobile app (NFR-015, ADR-003).
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LucideIcons.forceCompileTimeTreeShaking();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  runApp(
    ProviderScope(
      overrides: [
        activeAppShellControllerProvider.overrideWith(
          (Ref ref) => ref.watch(appShellControllerProvider.notifier),
        ),
        authGatewayProvider.overrideWithValue(FirebaseAuthGateway()),
        pushGatewayProvider.overrideWithValue(FirebasePushGateway()),
      ],
      child: const EnvoyApp(),
    ),
  );
}
