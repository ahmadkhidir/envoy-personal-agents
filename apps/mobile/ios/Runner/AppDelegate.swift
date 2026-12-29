import Flutter
import UIKit

// iOS APNs/FCM setup notes (ADR-003, NFR-015, NFR-027):
// 1. Upload the APNs authentication key (.p8, Key ID, Team ID) under Firebase
//    Console > Project settings > Cloud Messaging > Apple app configuration.
//    The key is a server-side secret and must never be committed (NFR-015).
// 2. Keep the Push Notifications capability in Runner/Runner.entitlements
//    (aps-environment) and UIBackgroundModes > remote-notification in
//    Info.plist. Runner/GoogleService-Info.plist is bundled as a Runner
//    resource for the com.envoy.app Firebase iOS app.
// 3. Firebase's default AppDelegate proxy handles APNs registration and token
//    swizzling; FlutterFire Messaging obtains the FCM token, which the app
//    sends to Core Service C-052 after notification permission is granted.
// 4. APNs is unavailable on the iOS simulator; test push delivery on a
//    physical device against the development Firebase project.
//
// Building or running the iOS target requires macOS with Xcode; Linux hosts
// build and test the Android target only.
@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
  }
}
