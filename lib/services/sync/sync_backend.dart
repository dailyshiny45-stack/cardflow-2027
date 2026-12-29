import '../../models/sync_envelope.dart';

enum SyncProviderType { googleDrive, oneDrive, iCloud, firebase }

enum SyncConnectionState {
  disabled,
  needsSetup,
  ready,
  syncing,
  synced,
  error,
}

class ProviderSyncStatus {
  const ProviderSyncStatus({
    required this.type,
    this.state = SyncConnectionState.disabled,
    this.message = '비활성화됨',
    this.lastSyncedAt,
    this.accountOrPath,
    this.isSignedIn = false,
  });

  final SyncProviderType type;
  final SyncConnectionState state;
  final String message;
  final DateTime? lastSyncedAt;
  final String? accountOrPath;
  final bool isSignedIn;

  ProviderSyncStatus copyWith({
    SyncConnectionState? state,
    String? message,
    DateTime? lastSyncedAt,
    String? accountOrPath,
    bool? isSignedIn,
  }) {
    return ProviderSyncStatus(
      type: type,
      state: state ?? this.state,
      message: message ?? this.message,
      lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
      accountOrPath: accountOrPath ?? this.accountOrPath,
      isSignedIn: isSignedIn ?? this.isSignedIn,
    );
  }
}

/// Unified sync interface implemented by Google Drive, OneDrive, iCloud, and optional Firebase.
abstract class SyncBackend {
  SyncProviderType get type;
  Future<bool> isAvailable();
  Future<SyncEnvelope?> pull();
  Future<void> push(SyncEnvelope envelope);
  Stream<SyncEnvelope> watchRemoteChanges();
  Future<void> dispose();
}
