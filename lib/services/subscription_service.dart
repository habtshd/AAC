import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../app_config.dart';
import '../data/free_tier_limits.dart';
import '../data/repository.dart';

/// Configurable PRO subscription pricing (in Ethiopian Birr).
const int kProMonthlyPriceBirr = 499;
const int kProYearlyPriceBirr = 5329;
const int kProTrialDays = 30;
const int kProMonthlyDays = 30;
const int kProYearlyDays = 365;

enum SubscriptionPlan {
  freeTrial(id: 'pro_trial', durationDays: kProTrialDays, priceBirr: 0),
  monthly(id: 'pro_monthly', durationDays: kProMonthlyDays, priceBirr: kProMonthlyPriceBirr),
  yearly(id: 'pro_yearly', durationDays: kProYearlyDays, priceBirr: kProYearlyPriceBirr);

  const SubscriptionPlan({
    required this.id,
    required this.durationDays,
    required this.priceBirr,
  });

  final String id;
  final int durationDays;
  final int priceBirr;

  static SubscriptionPlan? fromId(String? id) {
    for (final p in SubscriptionPlan.values) {
      if (p.id == id) return p;
    }
    return null;
  }
}

enum SubscriptionStatus {
  free,
  active,
  expired,
}

class SubscriptionState {
  const SubscriptionState({
    this.status = SubscriptionStatus.free,
    this.plan,
    this.purchaseToken,
    this.transactionId,
    this.purchasedAt,
    this.expiresAt,
    this.lastVerifiedAt,
    this.effectiveNow,
    this.hasUsedTrial = false,
    this.freeDaysLeft,
  });

  factory SubscriptionState.free({bool hasUsedTrial = false, int? freeDaysLeft}) =>
      SubscriptionState(hasUsedTrial: hasUsedTrial, freeDaysLeft: freeDaysLeft);

  /// Default active PRO state used by legacy widget tests that do not test
  /// subscription gating. `main.dart` overrides this with real persisted state.
  factory SubscriptionState.proDefault() {
    final now = DateTime.now().toUtc();
    return SubscriptionState(
      status: SubscriptionStatus.active,
      plan: SubscriptionPlan.yearly,
      purchaseToken: 'test_pro_token',
      transactionId: 'test_tx',
      purchasedAt: now,
      expiresAt: now.add(const Duration(days: kProYearlyDays)),
      lastVerifiedAt: now,
      effectiveNow: now,
    );
  }

  final SubscriptionStatus status;
  final SubscriptionPlan? plan;
  final String? purchaseToken;
  final String? transactionId;
  final DateTime? purchasedAt;
  final DateTime? expiresAt;
  final DateTime? lastVerifiedAt;
  final DateTime? effectiveNow;
  final bool hasUsedTrial;

  /// Free-plan days left as counted from account creation; null when unknown.
  final int? freeDaysLeft;

  bool get isTrial =>
      !FreeTierLimits.adminUnlocked && plan == SubscriptionPlan.freeTrial && isPro;

  /// PRO, or still inside the 30 free days: every language and both voices.
  bool get hasAllVoices => isPro || (freeDaysLeft ?? 0) > 0;

  bool get isPro {
    if (FreeTierLimits.adminUnlocked) return true;
    if (status != SubscriptionStatus.active || expiresAt == null) return false;
    final now = effectiveNow ?? DateTime.now().toUtc();
    return now.isBefore(expiresAt!);
  }

  bool get isExpired => status == SubscriptionStatus.expired ||
      (status == SubscriptionStatus.active &&
          expiresAt != null &&
          !(effectiveNow ?? DateTime.now().toUtc()).isBefore(expiresAt!));

  int get daysRemaining {
    if (!isPro || expiresAt == null) return 0;
    final now = effectiveNow ?? DateTime.now().toUtc();
    final diff = expiresAt!.difference(now).inDays;
    return diff < 0 ? 0 : diff;
  }

  SubscriptionState copyWith({
    SubscriptionStatus? status,
    SubscriptionPlan? plan,
    String? purchaseToken,
    String? transactionId,
    DateTime? purchasedAt,
    DateTime? expiresAt,
    DateTime? lastVerifiedAt,
    DateTime? effectiveNow,
    bool? hasUsedTrial,
    int? freeDaysLeft,
  }) {
    return SubscriptionState(
      status: status ?? this.status,
      plan: plan ?? this.plan,
      purchaseToken: purchaseToken ?? this.purchaseToken,
      transactionId: transactionId ?? this.transactionId,
      purchasedAt: purchasedAt ?? this.purchasedAt,
      expiresAt: expiresAt ?? this.expiresAt,
      lastVerifiedAt: lastVerifiedAt ?? this.lastVerifiedAt,
      effectiveNow: effectiveNow ?? this.effectiveNow,
      hasUsedTrial: hasUsedTrial ?? this.hasUsedTrial,
      freeDaysLeft: freeDaysLeft ?? this.freeDaysLeft,
    );
  }
}

class SubscriptionReceiptRecord {
  const SubscriptionReceiptRecord({
    required this.phone,
    required this.plan,
    required this.status,
    required this.purchaseToken,
    required this.transactionId,
    required this.purchasedAt,
    required this.expiresAt,
    required this.serverNow,
  });

  final String phone;
  final SubscriptionPlan plan;
  final SubscriptionStatus status;
  final String purchaseToken;
  final String transactionId;
  final DateTime purchasedAt;
  final DateTime expiresAt;
  final DateTime serverNow;
}

class SubscriptionValidationException implements Exception {
  const SubscriptionValidationException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Server-side purchase verification & restore interface.
abstract class SubscriptionBackend {
  Future<SubscriptionReceiptRecord> verifyAndActivatePurchase({
    required String phone,
    required SubscriptionPlan plan,
    required String paymentReference,
  });

  Future<SubscriptionReceiptRecord?> restorePurchase({
    required String phone,
  });
}

/// Production backend: the Cloudflare Worker's `/api/legacy/pro/*` routes.
/// Only the Worker holds the database credentials.
class WorkerSubscriptionBackend implements SubscriptionBackend {
  WorkerSubscriptionBackend({String? baseUrl, Dio? dio})
      : _dio = dio ??
            Dio(
              BaseOptions(
                baseUrl: baseUrl ?? aacWorkerBase(),
                connectTimeout: const Duration(seconds: 20),
                receiveTimeout: const Duration(seconds: 20),
              ),
            );

  final Dio _dio;

  static String computePurchaseToken(
    String phone,
    SubscriptionPlan plan,
    String ref,
  ) {
    final cleanRef = ref.trim();
    return sha256
        .convert(utf8.encode('${phone.trim()}:${plan.id}:$cleanRef'))
        .toString();
  }

  Future<Map<String, dynamic>> _post(String path, Map<String, dynamic> body) async {
    try {
      final response = await _dio.post<dynamic>(
        path,
        data: jsonEncode(body),
        options: Options(
          responseType: ResponseType.plain,
          contentType: Headers.jsonContentType,
        ),
      );
      final data = response.data;
      if (data is Map<String, dynamic>) return data;
      return jsonDecode(data.toString()) as Map<String, dynamic>;
    } on DioException catch (e) {
      if (e.response?.statusCode == 400) {
        final raw = e.response?.data;
        try {
          final decoded = raw is Map ? raw : jsonDecode(raw.toString());
          final message = decoded is Map ? decoded['error'] : null;
          if (message is String && message.isNotEmpty) {
            throw SubscriptionValidationException(message);
          }
        } on FormatException {
          // Fall through to the original error.
        }
      }
      rethrow;
    }
  }

  @override
  Future<SubscriptionReceiptRecord> verifyAndActivatePurchase({
    required String phone,
    required SubscriptionPlan plan,
    required String paymentReference,
  }) async {
    final cleanRef = paymentReference.trim();
    if (cleanRef.length < 4) {
      throw const SubscriptionValidationException(
        'Please enter a valid payment/receipt reference (at least 4 characters).',
      );
    }
    final result = await _post('/api/legacy/pro/activate', {
      'phone': phone.trim(),
      'plan': plan.id,
      'paymentReference': cleanRef,
    });
    final row = result['record'];
    if (row is! Map) {
      throw StateError('Subscription activation returned no record.');
    }
    return _rowToRecord(Map<String, dynamic>.from(row));
  }

  @override
  Future<SubscriptionReceiptRecord?> restorePurchase({
    required String phone,
  }) async {
    final normalizedPhone = phone.trim();
    if (normalizedPhone.isEmpty) return null;
    final result = await _post('/api/legacy/pro/restore', {'phone': normalizedPhone});
    final row = result['record'];
    if (row is! Map) return null;
    return _rowToRecord(Map<String, dynamic>.from(row));
  }

  SubscriptionReceiptRecord _rowToRecord(Map<String, dynamic> row) {
    final plan = SubscriptionPlan.fromId(row['plan']?.toString()) ??
        SubscriptionPlan.monthly;
    final statusStr = (row['status'] ?? 'expired').toString();
    final purchasedAt =
        DateTime.tryParse(row['purchased_at']?.toString() ?? '')?.toUtc() ??
            DateTime.now().toUtc();
    final expiresAt =
        DateTime.tryParse(row['expires_at']?.toString() ?? '')?.toUtc() ??
            DateTime.now().toUtc();
    final serverNow =
        DateTime.tryParse(row['server_now']?.toString() ?? '')?.toUtc() ??
            DateTime.now().toUtc();
    final status = (statusStr == 'active' && serverNow.isBefore(expiresAt))
        ? SubscriptionStatus.active
        : SubscriptionStatus.expired;
    return SubscriptionReceiptRecord(
      phone: (row['phone'] ?? '').toString(),
      plan: plan,
      status: status,
      purchaseToken: (row['purchase_token'] ?? '').toString(),
      transactionId: (row['transaction_id'] ?? '').toString(),
      purchasedAt: purchasedAt,
      expiresAt: expiresAt,
      serverNow: serverNow,
    );
  }
}

/// Deterministic in-memory subscription backend for unit and widget tests.
class InMemorySubscriptionBackend implements SubscriptionBackend {
  InMemorySubscriptionBackend({
    this.isAvailable = true,
    DateTime Function()? serverClock,
  }) : _serverClock = serverClock ?? (() => DateTime.now().toUtc());

  bool isAvailable;
  final DateTime Function() _serverClock;
  final Map<String, SubscriptionReceiptRecord> recordsByPhone = {};

  @override
  Future<SubscriptionReceiptRecord> verifyAndActivatePurchase({
    required String phone,
    required SubscriptionPlan plan,
    required String paymentReference,
  }) async {
    final cleanRef = paymentReference.trim();
    if (cleanRef.length < 4) {
      throw const SubscriptionValidationException(
        'Please enter a valid payment/receipt reference (at least 4 characters).',
      );
    }
    if (!isAvailable) {
      throw StateError('No internet connection available.');
    }
    final now = _serverClock().toUtc();
    final existing = recordsByPhone[phone.trim()];
    final base = (existing != null && existing.expiresAt.isAfter(now))
        ? existing.expiresAt
        : now;
    final rec = SubscriptionReceiptRecord(
      phone: phone.trim(),
      plan: plan,
      status: SubscriptionStatus.active,
      purchaseToken:
          WorkerSubscriptionBackend.computePurchaseToken(phone, plan, cleanRef),
      transactionId: cleanRef,
      purchasedAt: now,
      expiresAt: base.add(Duration(days: plan.durationDays)),
      serverNow: now,
    );
    recordsByPhone[phone.trim()] = rec;
    return rec;
  }

  @override
  Future<SubscriptionReceiptRecord?> restorePurchase({
    required String phone,
  }) async {
    if (!isAvailable) {
      throw StateError('No internet connection available.');
    }
    final existing = recordsByPhone[phone.trim()];
    if (existing == null) return null;
    final now = _serverClock().toUtc();
    final isStillActive = now.isBefore(existing.expiresAt);
    return SubscriptionReceiptRecord(
      phone: existing.phone,
      plan: existing.plan,
      status: isStillActive
          ? SubscriptionStatus.active
          : SubscriptionStatus.expired,
      purchaseToken: existing.purchaseToken,
      transactionId: existing.transactionId,
      purchasedAt: existing.purchasedAt,
      expiresAt: existing.expiresAt,
      serverNow: now,
    );
  }
}

/// Manages local offline subscription state, expiration checks, clock-tamper
/// protection, purchase validation, and purchase restoration.
class SubscriptionService {
  SubscriptionService(
    this._repo, {
    SubscriptionBackend? backend,
    DateTime Function()? clock,
  })  : _backend = backend ?? _createDefaultBackend(),
        _clock = clock ?? (() => DateTime.now().toUtc());

  final Repository _repo;
  final SubscriptionBackend _backend;
  final DateTime Function() _clock;

  static bool get _isFlutterTestEnv =>
      !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');

  static SubscriptionBackend _createDefaultBackend() {
    if (_isFlutterTestEnv) {
      return InMemorySubscriptionBackend(isAvailable: false);
    }
    return WorkerSubscriptionBackend();
  }

  static const String keyStatus = 'sub_status';
  static const String keyPlan = 'sub_plan';
  static const String keyToken = 'sub_token';
  static const String keyTxId = 'sub_tx_id';
  static const String keyPurchasedAt = 'sub_purchased_at';
  static const String keyExpiresAt = 'sub_expires_at';
  static const String keyLastVerifiedAt = 'sub_last_verified_at';
  static const String keyTrialUsed = 'sub_trial_used';
  static const String keyFreeEndsAt = 'plan_free_ends_at';

  static const Set<String> persistentKeys = {
    keyStatus,
    keyPlan,
    keyToken,
    keyTxId,
    keyPurchasedAt,
    keyExpiresAt,
    keyLastVerifiedAt,
    keyTrialUsed,
    keyFreeEndsAt,
  };

  /// Stores what the server says about this account (`GET /api/auth/plan`).
  /// The server counts the days; this copy is what the app uses offline.
  Future<SubscriptionState> applyPlan(Map<dynamic, dynamic> plan) async {
    int? ms(Object? v) => v is num ? v.toInt() : null;
    DateTime at(int v) => DateTime.fromMillisecondsSinceEpoch(v, isUtc: true);
    final serverNow = at(ms(plan['server_now']) ?? _clock().millisecondsSinceEpoch);
    final freeEnds = ms(plan['free_ends_at']);
    if (freeEnds != null) {
      await _repo.saveSetting(keyFreeEndsAt, at(freeEnds).toIso8601String());
    }
    final kind = plan['plan'];
    if (kind == 'pro' || kind == 'clinic') {
      final until = ms(plan['paid_until']);
      return _persistRecord(SubscriptionReceiptRecord(
        phone: '',
        plan: plan['cycle'] == 'yearly'
            ? SubscriptionPlan.yearly
            : SubscriptionPlan.monthly,
        status: SubscriptionStatus.active,
        purchaseToken: 'server_verified',
        transactionId: '$kind',
        purchasedAt: serverNow,
        // A clinic in its grace period has a billing date in the past.
        expiresAt: until != null && at(until).isAfter(serverNow)
            ? at(until)
            : serverNow.add(const Duration(days: 7)),
        serverNow: serverNow,
      ));
    }
    await _repo.saveSetting(keyStatus, SubscriptionStatus.free.name);
    await _repo.saveSetting(keyLastVerifiedAt, serverNow.toIso8601String());
    return loadAndCheckSubscription(nowOverride: serverNow);
  }

  /// Counts the free days on this device, never letting a clock that was set
  /// back add any.
  Future<SubscriptionState> _freeState(bool hasUsedTrial, DateTime? now) async {
    final ends =
        DateTime.tryParse(await _repo.getSetting(keyFreeEndsAt) ?? '')?.toUtc();
    if (ends == null) {
      FreeTierLimits.freeEnded = false;
      return SubscriptionState.free(hasUsedTrial: hasUsedTrial);
    }
    final seen =
        DateTime.tryParse(await _repo.getSetting(keyLastVerifiedAt) ?? '')?.toUtc();
    var effective = (now ?? _clock()).toUtc();
    if (seen != null && effective.isBefore(seen)) {
      effective = seen;
    } else {
      await _repo.saveSetting(keyLastVerifiedAt, effective.toIso8601String());
    }
    final left = ends.difference(effective);
    FreeTierLimits.freeEnded = left <= Duration.zero;
    return SubscriptionState.free(
      hasUsedTrial: hasUsedTrial,
      freeDaysLeft: left <= Duration.zero
          ? 0
          : (left.inMinutes / Duration.minutesPerDay).ceil(),
    );
  }

  Future<SubscriptionState> loadAndCheckSubscription({
    DateTime? nowOverride,
  }) async {
    final hasUsedTrial = (await _repo.getSetting(keyTrialUsed)) == 'true';
    final statusStr = (await _repo.getSetting(keyStatus))?.trim();
    if (statusStr == null || statusStr.isEmpty || statusStr == 'free') {
      return _freeState(hasUsedTrial, nowOverride);
    }

    final plan = SubscriptionPlan.fromId(await _repo.getSetting(keyPlan));
    final token = await _repo.getSetting(keyToken);
    final txId = await _repo.getSetting(keyTxId);
    final purchasedAt =
        DateTime.tryParse(await _repo.getSetting(keyPurchasedAt) ?? '')?.toUtc();
    final expiresAt =
        DateTime.tryParse(await _repo.getSetting(keyExpiresAt) ?? '')?.toUtc();
    final lastVerifiedAt =
        DateTime.tryParse(await _repo.getSetting(keyLastVerifiedAt) ?? '')?.toUtc();

    final rawNow = (nowOverride ?? _clock()).toUtc();
    final effectiveNow = (lastVerifiedAt != null && rawNow.isBefore(lastVerifiedAt))
        ? lastVerifiedAt
        : rawNow;

    if (rawNow.isAfter(lastVerifiedAt ?? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true))) {
      await _repo.saveSetting(keyLastVerifiedAt, effectiveNow.toIso8601String());
    }

    if (expiresAt == null || token == null || token.isEmpty) {
      return SubscriptionState.free(hasUsedTrial: hasUsedTrial);
    }

    final isStillValid = effectiveNow.isBefore(expiresAt);
    // A plan that ran out goes back to the free rules, with the free days
    // counted from account creation (normally long over).
    final freeEnds =
        DateTime.tryParse(await _repo.getSetting(keyFreeEndsAt) ?? '')?.toUtc();
    FreeTierLimits.freeEnded = !isStillValid &&
        freeEnds != null &&
        !effectiveNow.isBefore(freeEnds);
    final resolvedStatus =
        isStillValid ? SubscriptionStatus.active : SubscriptionStatus.expired;
    if (resolvedStatus.name != statusStr) {
      await _repo.saveSetting(keyStatus, resolvedStatus.name);
    }

    return SubscriptionState(
      status: resolvedStatus,
      plan: plan,
      purchaseToken: token,
      transactionId: txId,
      purchasedAt: purchasedAt,
      expiresAt: expiresAt,
      lastVerifiedAt: effectiveNow,
      effectiveNow: effectiveNow,
      hasUsedTrial: hasUsedTrial || plan == SubscriptionPlan.freeTrial,
    );
  }

  /// Starts a 1-month (30-day) free PRO trial (once per user/device).
  Future<SubscriptionState> startFreeTrial({required String phone}) async {
    final current = await loadAndCheckSubscription();
    if (current.hasUsedTrial || current.plan == SubscriptionPlan.freeTrial) {
      throw const SubscriptionValidationException(
        'Your 1-month free PRO trial has already been used.',
      );
    }
    final effectivePhone = phone.trim().isNotEmpty ? phone.trim() : '0900000000';

    // Check server first if online so the same phone cannot claim multiple trials.
    try {
      final existing = await _backend.restorePurchase(phone: effectivePhone);
      if (existing != null) {
        await _repo.saveSetting(keyTrialUsed, 'true');
        return await _persistRecord(existing);
      }
      final record = await _backend.verifyAndActivatePurchase(
        phone: effectivePhone,
        plan: SubscriptionPlan.freeTrial,
        paymentReference: 'FREE_TRIAL_30D',
      );
      await _repo.saveSetting(keyTrialUsed, 'true');
      return await _persistRecord(record);
    } catch (_) {
      // Offline or legacy endpoint refusal: activate local 30-day trial immediately.
      final now = _clock().toUtc();
      final localRecord = SubscriptionReceiptRecord(
        phone: effectivePhone,
        plan: SubscriptionPlan.freeTrial,
        status: SubscriptionStatus.active,
        purchaseToken: WorkerSubscriptionBackend.computePurchaseToken(
          effectivePhone,
          SubscriptionPlan.freeTrial,
          'FREE_TRIAL_30D',
        ),
        transactionId: 'FREE_TRIAL_30D',
        purchasedAt: now,
        expiresAt: now.add(const Duration(days: kProTrialDays)),
        serverNow: now,
      );
      await _repo.saveSetting(keyTrialUsed, 'true');
      return _persistRecord(localRecord);
    }
  }

  Future<SubscriptionState> subscribe({
    required String phone,
    required SubscriptionPlan plan,
    required String paymentReference,
  }) async {
    final effectivePhone = phone.trim().isNotEmpty ? phone.trim() : '0900000000';
    final record = await _backend.verifyAndActivatePurchase(
      phone: effectivePhone,
      plan: plan,
      paymentReference: paymentReference,
    );
    return _persistRecord(record);
  }

  Future<SubscriptionState?> restorePurchase({
    required String phone,
  }) async {
    final record = await _backend.restorePurchase(phone: phone.trim());
    if (record == null) return null;
    return _persistRecord(record);
  }

  /// Applies a subscription the app owner confirmed on the server (receipt
  /// verified). The server, not this device, decides that the person paid.
  Future<SubscriptionState> applyServerSubscription({
    required String phone,
    required bool yearly,
    required DateTime startedAt,
    required DateTime expiresAt,
    required String reference,
  }) {
    final now = DateTime.now().toUtc();
    return _persistRecord(SubscriptionReceiptRecord(
      phone: phone.trim().isNotEmpty ? phone.trim() : '0900000000',
      plan: yearly ? SubscriptionPlan.yearly : SubscriptionPlan.monthly,
      status: SubscriptionStatus.active,
      purchaseToken: 'server_verified',
      transactionId: reference,
      purchasedAt: startedAt.toUtc(),
      expiresAt: expiresAt.toUtc(),
      serverNow: now,
    ));
  }

  Future<SubscriptionState> _persistRecord(
    SubscriptionReceiptRecord record,
  ) async {
    await _repo.saveSetting(keyStatus, record.status.name);
    await _repo.saveSetting(keyPlan, record.plan.id);
    await _repo.saveSetting(keyToken, record.purchaseToken);
    await _repo.saveSetting(keyTxId, record.transactionId);
    await _repo.saveSetting(keyPurchasedAt, record.purchasedAt.toIso8601String());
    await _repo.saveSetting(keyExpiresAt, record.expiresAt.toIso8601String());
    await _repo.saveSetting(keyLastVerifiedAt, record.serverNow.toIso8601String());

    return loadAndCheckSubscription(nowOverride: record.serverNow);
  }
}
