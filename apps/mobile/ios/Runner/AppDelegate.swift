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
  private static let safetyChannelName = "envoy/safety"
  private static let openMailComposerMethod = "openMailComposer"

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    let safetyChannel = FlutterMethodChannel(
      name: Self.safetyChannelName,
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    safetyChannel.setMethodCallHandler { [weak self] call, result in
      guard call.method == Self.openMailComposerMethod else {
        result(FlutterMethodNotImplemented)
        return
      }
      guard let self = self else {
        result(false)
        return
      }
      self.openMailComposer(call: call, result: result)
    }
  }

  /// Opens the device mail composer for Screen 16 Contact support
  /// (`docs/Envoy/screens/16-safety-help.md`; `FEAT-011`). Reports `false`
  /// instead of failing when no mail app is installed so Dart can copy the
  /// support address.
  private func openMailComposer(
    call: FlutterMethodCall,
    result: @escaping FlutterResult
  ) {
    guard let mailtoURL = Self.mailComposerURL(arguments: call.arguments) else {
      result(false)
      return
    }
    UIApplication.shared.open(mailtoURL, options: [:]) { opened in
      result(opened)
    }
  }

  private static func mailComposerURL(arguments: Any?) -> URL? {
    let args = arguments as? [String: Any]
    let rawURL = (args?["url"] as? String)?
      .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    let address = (args?["address"] as? String)?
      .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    let candidate: String
    if !rawURL.isEmpty {
      candidate = rawURL
    } else if !address.isEmpty {
      candidate = "mailto:\(address)"
    } else {
      return nil
    }
    guard let url = URL(string: candidate),
          url.scheme?.lowercased() == "mailto" else {
      return nil
    }
    let recipient = (url.path.removingPercentEncoding ?? url.path)
      .trimmingCharacters(in: .whitespacesAndNewlines)
    guard !recipient.isEmpty, recipient.contains("@") else {
      return nil
    }
    return url
  }
}
