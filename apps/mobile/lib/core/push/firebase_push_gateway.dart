/// Firebase Cloud Messaging adapter isolated behind [PushGateway]
/// (`ADR-003`). Feature and screen code must never import this file or
/// `package:firebase_messaging`.
library;

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';

import 'push_gateway.dart';

class FirebasePushGateway implements PushGateway {
  FirebasePushGateway({FirebaseMessaging? messaging})
    : _messagingInstance = messaging;

  FirebaseMessaging? _messagingInstance;

  FirebaseMessaging get _messaging =>
      _messagingInstance ??= FirebaseMessaging.instance;

  @override
  Future<PushPermissionStatus> getPermissionStatus() async {
    try {
      final NotificationSettings settings = await _messaging
          .getNotificationSettings();
      return _mapAuthorization(settings.authorizationStatus);
    } on FirebaseException catch (error) {
      throw _mapException(error);
    }
  }

  @override
  Future<PushPermissionStatus> requestPermission() async {
    try {
      final NotificationSettings settings = await _messaging
          .requestPermission();
      return _mapAuthorization(settings.authorizationStatus);
    } on FirebaseException catch (error) {
      throw _mapException(error);
    }
  }

  @override
  Future<String?> getRegistrationToken() async {
    try {
      // ignore: deprecated_member_use
      final String? token = await _messaging.getToken();
      if (token == null || token.isEmpty) {
        return null;
      }
      return token;
    } on FirebaseException catch (error) {
      throw _mapException(error);
    }
  }

  @override
  Stream<String> get tokenRefreshes {
    // ignore: deprecated_member_use
    return _messaging.onTokenRefresh;
  }

  @override
  Future<void> deleteToken() async {
    try {
      // ignore: deprecated_member_use
      await _messaging.deleteToken();
    } on FirebaseException catch (error) {
      throw _mapException(error);
    }
  }

  PushPermissionStatus _mapAuthorization(AuthorizationStatus status) {
    switch (status) {
      case AuthorizationStatus.authorized:
        return PushPermissionStatus.authorized;
      case AuthorizationStatus.denied:
        return PushPermissionStatus.denied;
      case AuthorizationStatus.deniedPermanently:
        return PushPermissionStatus.deniedPermanently;
      case AuthorizationStatus.notDetermined:
        return PushPermissionStatus.notDetermined;
      case AuthorizationStatus.provisional:
        return PushPermissionStatus.provisional;
    }
  }

  PushGatewayException _mapException(FirebaseException error) {
    final PushGatewayErrorCode code;
    switch (error.code) {
      case 'messaging/permission-blocked':
      case 'messaging/permission':
        code = PushGatewayErrorCode.permissionDenied;
      case 'messaging/authentication-failed':
      case 'messaging/unregistered':
      case 'messaging/apns-token-not-set':
      case 'messaging/unknown':
        code = PushGatewayErrorCode.unavailable;
      default:
        code = PushGatewayErrorCode.unknown;
    }
    return PushGatewayException(code, cause: error);
  }
}
