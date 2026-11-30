import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// The private inbox is authoritative. Push only wakes the user and opens that inbox.
class AndroidJobAlerts extends ChangeNotifier {
  AndroidJobAlerts(this.client, this.owner, this.openInbox);
  final SupabaseClient client;
  final String owner;
  final VoidCallback openInbox;
  static bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  static const _storage = FlutterSecureStorage();
  static const _ownerKey = 'android_alerts_owner';
  static const _installationKey = 'android_alerts_installation';
  StreamSubscription<String>? _rotation;
  StreamSubscription<RemoteMessage>? _opens;
  bool ready = false, enabled = false, busy = true, _closed = false;
  String status = 'Checking phone notifications…';
  Future<void> _pending = Future.value();

  void _notify() {
    if (!_closed) notifyListeners();
  }

  bool get _current => !_closed && client.auth.currentUser?.id == owner;
  Future<void> _enqueue(Future<void> Function() task) {
    final next = _pending.then((_) => task());
    _pending = next.catchError((Object _) {});
    return next;
  }

  Future<void> start() => _enqueue(() async {
    try {
      await Firebase.initializeApp();
      if (!_current) return;
      ready = true;
      final messaging = FirebaseMessaging.instance;
      void opened(RemoteMessage message) {
        if (_current &&
            message.data['recipient_id'] == owner &&
            message.data['screen'] == 'inbox') {
          openInbox();
        }
      }

      _opens = FirebaseMessaging.onMessageOpenedApp.listen(opened);
      final initial = await messaging.getInitialMessage();
      if (initial != null) opened(initial);
      final priorOwner = await _storage.read(key: _ownerKey);
      if (priorOwner != null && priorOwner != owner) await _disconnect();
      if (!_current) return;
      if (priorOwner == owner) {
        final permission = await messaging.getNotificationSettings();
        if (permission.authorizationStatus == AuthorizationStatus.authorized) {
          await _saveRegistration(await _requestInstallationId(messaging));
        } else {
          await _disconnect();
        }
      }
      _rotation = messaging.onRegistered.listen(
        (fid) {
          unawaited(
            _enqueue(() async {
              if (_current && enabled) await _saveRegistration(fid);
            }).catchError((Object _) {
              status = 'Could not sync phone notifications. Try enabling them again.';
              enabled = false;
              _notify();
            }),
          );
        },
        onError: (Object _) {
          status =
              'Could not refresh phone notifications. Reopen the app to retry.';
          _notify();
        },
      );
      status = enabled
          ? 'Phone notifications are on.'
          : 'Get an alert when EnableWork+ is closed.';
    } catch (_) {
      status = ready ? 'Could not connect phone notifications. Try again.' : 'Phone notifications are unavailable in this build. Your updates appear here.';
    } finally {
      busy = false;
      _notify();
    }
  });

  Future<String> _requestInstallationId(FirebaseMessaging messaging) async {
    final events = StreamIterator(messaging.onRegistered);
    try {
      // Register emits the installation ID asynchronously, including on repeat registration.
      final results = await Future.wait([
        events.moveNext(),
        messaging.register().then((_) => true),
      ], eagerError: true).timeout(const Duration(seconds: 20));
      if (!results.first) throw StateError('Registration unavailable');
      return events.current;
    } finally {
      await events.cancel();
    }
  }

  Future<void> _saveRegistration(String fid) async {
    if (!_current) return;
    final previous = await _storage.read(key: _installationKey);
    await client.rpc(
      'enable_android_notifications',
      params: {'p_installation_id': fid},
    );
    await _storage.write(key: _ownerKey, value: owner);
    await _storage.write(key: _installationKey, value: fid);
    if (previous != null && previous != fid) {
      await client.rpc(
        'disable_android_notifications',
        params: {'p_installation_id': previous},
      );
    }
    enabled = true;
  }

  Future<void> toggle() async {
    if (busy || !ready || !_current) return;
    busy = true;
    _notify();
    await _enqueue(() async {
      try {
        if (!_current) return;
        if (enabled) {
          await _disconnect();
          status = 'Phone notifications are off.';
        } else {
          final messaging = FirebaseMessaging.instance;
          final permission = await messaging.requestPermission();
          if (permission.authorizationStatus !=
              AuthorizationStatus.authorized) {
            status = 'Allow notifications in Android Settings to receive phone alerts.';
            return;
          }
          await _saveRegistration(await _requestInstallationId(messaging));
          await messaging.setAutoInitEnabled(true);
          status = 'Phone notifications are on.';
        }
      } catch (_) {
        status = 'Could not change phone notifications. Check your connection and try again.';
      } finally {
        busy = false;
        _notify();
      }
    });
  }

  Future<void> _disconnect() async {
    final fid = await _storage.read(key: _installationKey);
    if (fid != null) {
      // Either revocation path makes this installation unreachable.
      bool removed = false;
      try {
        await FirebaseMessaging.instance.setAutoInitEnabled(false);
        await FirebaseMessaging.instance.unregister();
        removed = true;
      } catch (_) {}
      if (await _storage.read(key: _ownerKey) == owner &&
          client.auth.currentUser?.id == owner) {
        try {
          await client.rpc(
            'disable_android_notifications',
            params: {'p_installation_id': fid},
          );
          removed = true;
        } catch (_) {}
      }
      if (!removed) throw StateError('Could not disable alerts');
    }
    await _storage.delete(key: _ownerKey);
    await _storage.delete(key: _installationKey);
    enabled = false;
  }

  Future<void> beforeSignOut() => _enqueue(() async {
    if (ready && await _storage.read(key: _ownerKey) == owner) {
      await _disconnect();
    }
  });

  @override
  void dispose() {
    _closed = true;
    _rotation?.cancel();
    _opens?.cancel();
    super.dispose();
  }
}
