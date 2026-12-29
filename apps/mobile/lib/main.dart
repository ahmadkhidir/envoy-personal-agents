import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/widgets.dart';

import 'app/app.dart';
import 'firebase_options.dart';

/// Boots the app after initializing Firebase with the platform client options.
///
/// Client configuration is non-secret and server credentials never enter the
/// mobile app (NFR-015, ADR-003).
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  runApp(const EnvoyApp());
}
