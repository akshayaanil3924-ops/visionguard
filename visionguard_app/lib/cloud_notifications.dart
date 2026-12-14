import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'app_keys.dart';

class CloudNotifications {
  CloudNotifications._();

  static bool _foregroundHandlerReady = false;

  static void initializeForegroundHandler() {
    if (_foregroundHandlerReady) return;
    _foregroundHandlerReady = true;
    FirebaseMessaging.onMessage.listen((message) {
      final title = message.notification?.title ?? 'VisionGuard alert';
      final body = message.notification?.body ?? 'A new event was detected.';
      vgMessengerKey.currentState?.showSnackBar(
        SnackBar(content: Text('$title: $body')),
      );
    });
  }

  static Future<String> registerForUser(User user) async {
    try {
      final permission = await FirebaseMessaging.instance.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );
      if (permission.authorizationStatus == AuthorizationStatus.denied) {
        return 'Notifications are blocked for this site. Allow them in Chrome site settings, then try again.';
      }

      const vapidKey = String.fromEnvironment('VG_FIREBASE_VAPID_KEY');
      if (kIsWeb && vapidKey.isEmpty) {
        debugPrint('FCM web token skipped: set VG_FIREBASE_VAPID_KEY to enable push.');
        return 'The Web Push key was not provided when starting Flutter.';
      }

      final token = await FirebaseMessaging.instance.getToken(
        vapidKey: kIsWeb ? vapidKey : null,
      );
      if (token == null || token.isEmpty) {
        return 'Chrome did not issue a notification token. Check site permission and the Web Push key.';
      }

      final tokenDocumentId = base64Url.encode(utf8.encode(token)).replaceAll('=', '');
      await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .collection('devices')
          .doc(tokenDocumentId)
          .set({
        'token': token,
        'platform': kIsWeb ? 'web' : 'mobile',
        'updated_at': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
      return 'Notifications enabled. This browser is registered for VisionGuard alerts.';
    } catch (error) {
      debugPrint('Could not register VisionGuard push notifications: $error');
      return 'Could not enable notifications: $error';
    }
  }
}
