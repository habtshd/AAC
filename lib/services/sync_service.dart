import 'dart:async';

import 'trial_service.dart';

/// Represents the registration record stored on the server.
class ServerRegistrationRecord {
  const ServerRegistrationRecord({
    required this.name,
    required this.phone,
    required this.agreedAt,
    required this.startDate,
    required this.endDate,
    required this.serverNow,
  });

  final String name;
  final String phone;
  final DateTime agreedAt;
  final DateTime startDate;
  final DateTime endDate;
  final DateTime serverNow;

  Map<String, Object?> toJson() => {
        'name': name,
        'phone': phone,
        'agreed_at': agreedAt.toUtc().toIso8601String(),
        'start_date': startDate.toUtc().toIso8601String(),
        'end_date': endDate.toUtc().toIso8601String(),
        'server_now': serverNow.toUtc().toIso8601String(),
      };
}

/// Pluggable interface for syncing registration data to a cloud database
/// (such as Supabase or Firebase Firestore).
///
/// ### Supabase SQL Setup (if you connect Supabase):
/// ```sql
/// create table public.trial_registrations (
///   phone text primary key, -- Enforces unique phone number (no duplicates)
///   name text not null,
///   agreed_at timestamptz not null,
///   start_date date not null default current_date,
///   end_date date not null,
///   created_at timestamptz not null default now()
/// );
/// ```
///
/// ### Firebase Firestore Setup (if you connect Firebase):
/// Use `phone` as the document ID (`firestore.collection('registrations').doc(phone)`)
/// so the phone number is guaranteed unique and retries never create duplicates.
abstract class SyncRemoteBackend {
  /// Upserts a registration by unique [phone] number.
  /// If [phone] already exists on the server, keeps the original `startDate`
  /// and returns the server's current time (`serverNow`) for clock-tampering checks.
  Future<ServerRegistrationRecord> upsertByPhone({
    required String name,
    required String phone,
    required DateTime agreedAt,
    required DateTime startDate,
    required DateTime endDate,
  });
}

/// Safe offline-first / in-memory backend that enforces unique phone numbers
/// and server-time clock comparison without making external network calls
/// until a remote backend is configured.
class InMemorySyncBackend implements SyncRemoteBackend {
  InMemorySyncBackend({
    this.isAvailable = false,
    DateTime Function()? serverClock,
  }) : _serverClock = serverClock ?? DateTime.now;

  /// Whether internet / remote server is currently reachable.
  bool isAvailable;
  final DateTime Function() _serverClock;

  /// Unique index by phone number (`phone -> ServerRegistrationRecord`).
  final Map<String, ServerRegistrationRecord> _recordsByPhone = {};

  /// Exposed for testing to verify no duplicate records are created.
  Map<String, ServerRegistrationRecord> get recordsByPhone =>
      Map.unmodifiable(_recordsByPhone);

  @override
  Future<ServerRegistrationRecord> upsertByPhone({
    required String name,
    required String phone,
    required DateTime agreedAt,
    required DateTime startDate,
    required DateTime endDate,
  }) async {
    if (!isAvailable) {
      throw StateError('No internet connection available.');
    }

    final normalizedPhone = phone.trim();
    final serverNow = TrialService.dateOnly(_serverClock());
    final existing = _recordsByPhone[normalizedPhone];

    if (existing != null) {
      // Phone number already exists on server: keep the original server startDate
      // so reinstalling or changing the device clock cannot reset the trial.
      final updated = ServerRegistrationRecord(
        name: name.trim(),
        phone: normalizedPhone,
        agreedAt: existing.agreedAt,
        startDate: existing.startDate,
        endDate: existing.endDate,
        serverNow: serverNow,
      );
      _recordsByPhone[normalizedPhone] = updated;
      return updated;
    }

    // New registration on server:
    // Compare client startDate with serverNow to detect clock tampering.
    // If client clock was set in the future or way in the past, clamp to serverNow.
    final authoritativeStart =
        startDate.isAfter(serverNow) ? serverNow : startDate;
    final authoritativeEnd =
        authoritativeStart.add(const Duration(days: kTrialDurationDays));

    final created = ServerRegistrationRecord(
      name: name.trim(),
      phone: normalizedPhone,
      agreedAt: agreedAt,
      startDate: authoritativeStart,
      endDate: authoritativeEnd,
      serverNow: serverNow,
    );
    _recordsByPhone[normalizedPhone] = created;
    return created;
  }
}

/// Synchronizes unsynced local registration records (`synced == false`)
/// when internet connectivity is available, with safe idempotent retries.
class SyncService {
  SyncService({
    required TrialService trialService,
    SyncRemoteBackend? backend,
    Stream<bool>? connectivityStream,
    this.onSynced,
  })  : _trialService = trialService,
        _backend = backend ?? InMemorySyncBackend(isAvailable: false) {
    if (connectivityStream != null) {
      _connectivitySub = connectivityStream.listen((isOnline) {
        if (isOnline) {
          syncIfNeeded();
        }
      });
    }
  }

  final TrialService _trialService;
  final SyncRemoteBackend _backend;
  final void Function(TrialState updatedState)? onSynced;

  StreamSubscription<bool>? _connectivitySub;
  bool _isSyncing = false;

  /// Safely attempts to sync if there is a local registration with `synced == false`.
  /// Concurrent calls are ignored while a sync is already in progress.
  Future<bool> syncIfNeeded() async {
    if (_isSyncing) return false;
    _isSyncing = true;

    try {
      final state = await _trialService.loadAndCheckTrial();
      if (!state.isRegistered || state.synced) {
        return false;
      }

      final record = await _backend.upsertByPhone(
        name: state.name,
        phone: state.phone,
        agreedAt: state.agreedAt ?? DateTime.now().toUtc(),
        startDate:
            state.startDate ?? TrialService.dateOnly(DateTime.now()),
        endDate: state.endDate ??
            TrialService.dateOnly(DateTime.now())
                .add(const Duration(days: kTrialDurationDays)),
      );

      final updatedState = await _trialService.markSynced(
        serverStartDate: record.startDate,
        serverCurrentDate: record.serverNow,
      );
      onSynced?.call(updatedState);
      return true;
    } catch (_) {
      // Offline or temporary network failure: keep synced = false and retry later.
      return false;
    } finally {
      _isSyncing = false;
    }
  }

  void dispose() {
    _connectivitySub?.cancel();
  }
}

