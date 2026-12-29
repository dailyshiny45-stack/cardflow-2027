import 'dart:async';

import '../../models/sync_envelope.dart';
import 'sync_backend.dart';

/// Optional Firebase (Auth + Cloud Firestore) real-time sync extension point.
///
/// CardFlow 2027 ships ready for iCloud + OneDrive out of the box without forcing
/// Firebase native dependencies on Windows/iOS builds. To enable Cloud Firestore
/// real-time sync, run `flutterfire configure`, add `firebase_core`, `firebase_auth`,
/// and `cloud_firestore` to `pubspec.yaml`, and inject the Firestore read/write/stream
/// delegates below targeting `users/{uid}/cardflow/state_v2`.
class FirebaseSyncAdapter implements SyncBackend {
  FirebaseSyncAdapter({
    this.onPull,
    this.onPush,
    this.onWatch,
  });

  final Future<SyncEnvelope?> Function()? onPull;
  final Future<void> Function(SyncEnvelope envelope)? onPush;
  final Stream<SyncEnvelope> Function()? onWatch;

  @override
  SyncProviderType get type => SyncProviderType.firebase;

  @override
  Future<bool> isAvailable() async => onPull != null && onPush != null;

  @override
  Future<SyncEnvelope?> pull() async {
    if (onPull == null) return null;
    return onPull!();
  }

  @override
  Future<void> push(SyncEnvelope envelope) async {
    if (onPush == null) {
      throw StateError(
        'Firebase가 아직 연결되지 않았습니다. SYNC_AND_BUILD_GUIDE.md의 Firebase 설정 절차를 참고해 주세요.',
      );
    }
    await onPush!(envelope);
  }

  @override
  Stream<SyncEnvelope> watchRemoteChanges() {
    return onWatch?.call() ?? const Stream<SyncEnvelope>.empty();
  }

  @override
  Future<void> dispose() async {}
}
