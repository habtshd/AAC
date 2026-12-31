import '../data/repository.dart';
import 'auth_security.dart';

/// Monthly subscription price in Ethiopian Birr shown in the agreement text.
/// Change this constant to set your actual monthly price (for example: '200').
const String kMonthlyFeeBirr = '499';

/// Length of the free trial in days (2 months = 60 days).
const int kTrialDurationDays = 60;

/// Returns the exact Amharic user agreement text with [feeBirr] inserted.
String buildAgreementText({String feeBirr = kMonthlyFeeBirr}) =>
    'የአጠቃቀም ስምምነት\n'
    '1. ይህ መተግበሪያ ለመጀመሪያዎቹ 2 ወራት በነጻ ይሰጣል።\n'
    '2. ከ2 ወር በኋላ የወር ክፍያ $feeBirr ብር ይሆናል።\n'
    '3. ክፍያው ከመጀመሩ ከ1 ሳምንት በፊት እናሳውቆታለን።\n'
    '4. ክፍያውን ካልፈለጉ በማንኛውም ጊዜ ማቆም ይችላሉ።\n'
    '5. ስምዎና ስልክ ቁጥርዎ ለመተግበሪያው አገልግሎት ብቻ ይውላል፤ ለሌላ ሰው አይሰጥም።\n'
    '6. ክፍያ ባይፈጸምም መሠረታዊ የመግባቢያ ባህሪያት መስራታቸውን ይቀጥላሉ።';

/// Holds the current registration and 2-month trial status.
class TrialState {
  const TrialState({
    required this.isRegistered,
    this.isSignedIn = true,
    this.hasPin = false,
    this.name = '',
    this.phone = '',
    this.agreedAt,
    this.startDate,
    this.endDate,
    this.lastOpenedDate,
    this.effectiveToday,
    this.synced = false,
    this.clockTampered = false,
    this.reminderDismissed = false,
  });

  /// Unregistered initial state (triggers RegistrationScreen on first launch).
  factory TrialState.unregistered() =>
      const TrialState(isRegistered: false, isSignedIn: false);

  /// Default registered state used when no override is supplied in existing widget tests.
  factory TrialState.registeredDefault() {
    final today = TrialService.dateOnly(DateTime.now());
    return TrialState(
      isRegistered: true,
      isSignedIn: true,
      hasPin: true,
      name: 'Default User',
      phone: '0911000000',
      agreedAt: today,
      startDate: today,
      endDate: today.add(const Duration(days: kTrialDurationDays)),
      lastOpenedDate: today,
      effectiveToday: today,
      synced: true,
    );
  }

  final bool isRegistered;
  final bool isSignedIn;
  final bool hasPin;
  final String name;
  final String phone;
  final DateTime? agreedAt;
  final DateTime? startDate;
  final DateTime? endDate;
  final DateTime? lastOpenedDate;
  final DateTime? effectiveToday;
  final bool synced;
  final bool clockTampered;
  final bool reminderDismissed;

  /// Number of free trial days remaining (0 when expired).
  int get remainingDays {
    if (!isRegistered || endDate == null || effectiveToday == null) {
      return kTrialDurationDays;
    }
    final diff = endDate!.difference(effectiveToday!).inDays;
    if (diff <= 0) return 0;
    if (diff > kTrialDurationDays) return kTrialDurationDays;
    return diff;
  }

  /// True while today (or lastOpenedDate if clock was moved back) is before [endDate].
  bool get isTrialActive => !isTrialExpired;

  /// True when the 90-day trial period has ended.
  bool get isTrialExpired {
    if (!isRegistered || endDate == null || effectiveToday == null) {
      return false;
    }
    return !effectiveToday!.isBefore(endDate!);
  }

  TrialState copyWith({
    bool? isRegistered,
    bool? isSignedIn,
    bool? hasPin,
    String? name,
    String? phone,
    DateTime? agreedAt,
    DateTime? startDate,
    DateTime? endDate,
    DateTime? lastOpenedDate,
    DateTime? effectiveToday,
    bool? synced,
    bool? clockTampered,
    bool? reminderDismissed,
  }) {
    return TrialState(
      isRegistered: isRegistered ?? this.isRegistered,
      isSignedIn: isSignedIn ?? this.isSignedIn,
      hasPin: hasPin ?? this.hasPin,
      name: name ?? this.name,
      phone: phone ?? this.phone,
      agreedAt: agreedAt ?? this.agreedAt,
      startDate: startDate ?? this.startDate,
      endDate: endDate ?? this.endDate,
      lastOpenedDate: lastOpenedDate ?? this.lastOpenedDate,
      effectiveToday: effectiveToday ?? this.effectiveToday,
      synced: synced ?? this.synced,
      clockTampered: clockTampered ?? this.clockTampered,
      reminderDismissed: reminderDismissed ?? this.reminderDismissed,
    );
  }
}

/// Manages first-launch registration, 90-day free trial calculation,
/// and offline clock-tampering protection using local storage ([Repository]).
class TrialService {
  TrialService(this._repo, {DateTime Function()? clock})
      : _clock = clock ?? DateTime.now;

  final Repository _repo;
  final DateTime Function() _clock;

  // Keys saved in the local SQLite `settings` table.
  static const String keyName = 'reg_name';
  static const String keyPhone = 'reg_phone';
  static const String keyAgreedAt = 'reg_agreed_at';
  static const String keyStartDate = 'trial_start_date';
  static const String keyEndDate = 'trial_end_date';
  static const String keyLastOpenedDate = 'trial_last_opened_date';
  static const String keySynced = 'reg_synced';
  static const String keyPinHash = 'auth_pin_hash';
  static const String keySignedIn = 'auth_signed_in';
  static const String keyDeviceId = 'auth_device_id';

  static const Set<String> persistentKeys = {
    keyName,
    keyPhone,
    keyAgreedAt,
    keyStartDate,
    keyEndDate,
    keyLastOpenedDate,
    keySynced,
    keyPinHash,
    keySignedIn,
    keyDeviceId,
    'plan_free_ends_at',
    'sub_status',
    'sub_plan',
    'sub_token',
    'sub_tx_id',
    'sub_purchased_at',
    'sub_expires_at',
    'sub_last_verified_at',
    'sub_trial_used',
    'update_last_check_at',
    'update_pending_apk_path',
    'update_installed_version_code',
    'update_installed_version_name',
  };

  /// Ethiopian mobile number pattern: starts with 09 or 07 followed by 8 digits (10 digits total).
  static final RegExp _ethiopianPhoneRegex = RegExp(r'^0[79]\d{8}$');

  /// Validates Ethiopian phone numbers (09xxxxxxxx or 07xxxxxxxx, 10 digits).
  static bool isValidEthiopianPhone(String phone) {
    return _ethiopianPhoneRegex.hasMatch(phone.trim());
  }

  /// Validates that the user entered a non-empty name.
  static bool isValidName(String name) {
    return name.trim().isNotEmpty;
  }

  /// Strips time-of-day so date comparisons are clean calendar-day comparisons.
  static DateTime dateOnly(DateTime dt) {
    return DateTime.utc(dt.year, dt.month, dt.day);
  }

  /// Called on every app launch:
  /// 1. Checks if the user has already registered locally.
  /// 2. Protects against moving the phone clock backward using `lastOpenedDate`.
  /// 3. Computes whether the 90-day trial is active or expired.
  Future<TrialState> loadAndCheckTrial({DateTime? nowOverride}) async {
    final name = await _repo.getSetting(keyName);
    final phone = await _repo.getSetting(keyPhone);
    if (name == null ||
        name.trim().isEmpty ||
        phone == null ||
        phone.trim().isEmpty) {
      return TrialState.unregistered();
    }

    final rawNow = nowOverride ?? _clock();
    final today = dateOnly(rawNow);

    final agreedAtStr = await _repo.getSetting(keyAgreedAt);
    final startStr = await _repo.getSetting(keyStartDate);
    final endStr = await _repo.getSetting(keyEndDate);
    final lastOpenedStr = await _repo.getSetting(keyLastOpenedDate);
    final syncedStr = await _repo.getSetting(keySynced);
    final pinHash = await _repo.getSetting(keyPinHash);
    final signedInStr = await _repo.getSetting(keySignedIn);
    final isSignedIn = signedInStr != 'false';
    final hasPin = pinHash != null && pinHash.trim().isNotEmpty;

    final agreedAt =
        agreedAtStr != null ? DateTime.tryParse(agreedAtStr) : today;
    final startDate = startStr != null && DateTime.tryParse(startStr) != null
        ? dateOnly(DateTime.parse(startStr))
        : today;
    final endDate = startDate.add(const Duration(days: kTrialDurationDays));
    if (endStr != endDate.toIso8601String()) {
      await _repo.saveSetting(keyEndDate, endDate.toIso8601String());
    }
    final storedLastOpened =
        lastOpenedStr != null && DateTime.tryParse(lastOpenedStr) != null
            ? dateOnly(DateTime.parse(lastOpenedStr))
            : startDate;

    // Clock-tampering protection:
    // If the device date is BEFORE lastOpenedDate, the user moved the clock back.
    // We keep lastOpenedDate as effectiveToday and never move backward.
    bool clockTampered = false;
    DateTime effectiveToday = today;
    String effectiveSyncedStr = syncedStr ?? 'false';
    if (today.isBefore(storedLastOpened)) {
      clockTampered = true;
      effectiveToday = storedLastOpened;
    } else {
      effectiveToday = today;
      if (effectiveToday.isAfter(storedLastOpened)) {
        // New calendar day: mark unsynced so the updated day count syncs to Neon when online.
        effectiveSyncedStr = 'false';
        await _repo.saveSetting(keySynced, 'false');
      }
      await _repo.saveSetting(
        keyLastOpenedDate,
        effectiveToday.toIso8601String(),
      );
    }

    return TrialState(
      isRegistered: true,
      isSignedIn: isSignedIn,
      hasPin: hasPin,
      name: name,
      phone: phone,
      agreedAt: agreedAt,
      startDate: startDate,
      endDate: endDate,
      lastOpenedDate: effectiveToday,
      effectiveToday: effectiveToday,
      synced: effectiveSyncedStr == 'true',
      clockTampered: clockTampered,
    );
  }

  /// Saves registration and starts the 60-day trial in local storage first (100% offline).
  Future<TrialState> registerUser({
    required String name,
    required String phone,
    String? pin,
    DateTime? nowOverride,
  }) async {
    final trimmedName = name.trim();
    final trimmedPhone = phone.trim();

    if (!isValidName(trimmedName)) {
      throw ArgumentError('Name cannot be empty.');
    }
    if (!isValidEthiopianPhone(trimmedPhone)) {
      throw ArgumentError(
        'Phone number must be 10 digits starting with 09 or 07.',
      );
    }

    String? pinHash;
    if (pin != null && pin.trim().isNotEmpty) {
      if (!AuthSecurity.isValidPinOrPassword(pin)) {
        throw ArgumentError(
          'PIN/Password must be at least ${AuthSecurity.minPinLength} characters.',
        );
      }
      pinHash = AuthSecurity.hashSecret(pin);
    }

    final rawNow = nowOverride ?? _clock();
    final today = dateOnly(rawNow);
    final endDate = today.add(const Duration(days: kTrialDurationDays));

    await _repo.saveSetting(keyName, trimmedName);
    await _repo.saveSetting(keyPhone, trimmedPhone);
    await _repo.saveSetting(keyAgreedAt, rawNow.toUtc().toIso8601String());
    await _repo.saveSetting(keyStartDate, today.toIso8601String());
    await _repo.saveSetting(keyEndDate, endDate.toIso8601String());
    await _repo.saveSetting(keyLastOpenedDate, today.toIso8601String());
    await _repo.saveSetting(keySynced, 'false');
    await _repo.saveSetting(keySignedIn, 'true');
    if (pinHash != null) {
      await _repo.saveSetting(keyPinHash, pinHash);
    }

    return TrialState(
      isRegistered: true,
      isSignedIn: true,
      hasPin: pinHash != null,
      name: trimmedName,
      phone: trimmedPhone,
      agreedAt: rawNow.toUtc(),
      startDate: today,
      endDate: endDate,
      lastOpenedDate: today,
      effectiveToday: today,
      synced: false,
      clockTampered: false,
    );
  }

  /// Returns the locally stored salted PIN/password hash, if set.
  Future<String?> getStoredPinHash() async {
    final hash = await _repo.getSetting(keyPinHash);
    if (hash == null || hash.trim().isEmpty) return null;
    return hash.trim();
  }

  /// Verifies the user's PIN/password offline against the locally cached hash.
  Future<bool> verifyLocalPin(String pin) async {
    final storedHash = await getStoredPinHash();
    if (storedHash == null) return false;
    return AuthSecurity.verifySecret(pin, storedHash);
  }

  /// Returns `true` if a locally cached account with a PIN exists for [phone].
  Future<bool> hasLocalAccountForPhone(String phone) async {
    final storedPhone = (await _repo.getSetting(keyPhone))?.trim() ?? '';
    final storedHash = await getStoredPinHash();
    return storedPhone.isNotEmpty &&
        storedPhone == phone.trim() &&
        storedHash != null;
  }

  /// Attempts offline sign-in using the locally cached account & salted PIN hash.
  Future<TrialState?> signInOffline({
    required String phone,
    required String pin,
  }) async {
    final storedPhone = (await _repo.getSetting(keyPhone))?.trim() ?? '';
    final storedHash = await getStoredPinHash();
    if (storedPhone.isEmpty ||
        storedPhone != phone.trim() ||
        storedHash == null ||
        !AuthSecurity.verifySecret(pin, storedHash)) {
      return null;
    }
    await _repo.saveSetting(keySignedIn, 'true');
    return loadAndCheckTrial();
  }

  /// Restores an authenticated user session from Neon PostgreSQL into local SQLite.
  Future<TrialState> restoreSessionFromServer({
    required String name,
    required String phone,
    required String pinHash,
    required DateTime agreedAt,
    required DateTime startDate,
    required DateTime serverCurrentDate,
  }) async {
    final normalizedStart = dateOnly(startDate);
    final normalizedEnd =
        normalizedStart.add(const Duration(days: kTrialDurationDays));
    final serverToday = dateOnly(serverCurrentDate);

    await _repo.saveSetting(keyName, name.trim());
    await _repo.saveSetting(keyPhone, phone.trim());
    await _repo.saveSetting(keyPinHash, pinHash);
    await _repo.saveSetting(keyAgreedAt, agreedAt.toUtc().toIso8601String());
    await _repo.saveSetting(keyStartDate, normalizedStart.toIso8601String());
    await _repo.saveSetting(keyEndDate, normalizedEnd.toIso8601String());
    await _repo.saveSetting(keyLastOpenedDate, serverToday.toIso8601String());
    await _repo.saveSetting(keySynced, 'true');
    await _repo.saveSetting(keySignedIn, 'true');

    return loadAndCheckTrial(nowOverride: serverToday);
  }

  /// Updates the user's PIN/password locally and marks the account for sync.
  Future<TrialState> updatePin(String newPin) async {
    if (!AuthSecurity.isValidPinOrPassword(newPin)) {
      throw ArgumentError(
        'PIN/Password must be at least ${AuthSecurity.minPinLength} characters.',
      );
    }
    final newHash = AuthSecurity.hashSecret(newPin);
    await _repo.saveSetting(keyPinHash, newHash);
    await _repo.saveSetting(keySynced, 'false');
    return loadAndCheckTrial();
  }

  /// Signs out locally while preserving cached credentials and trial dates for
  /// offline re-authentication.
  Future<TrialState> signOut() async {
    await _repo.saveSetting(keySignedIn, 'false');
    return loadAndCheckTrial();
  }

  /// Marks the local record as synced (`synced = true`) and reconciles local dates
  /// with server dates to detect clock changes made before or after registration.
  Future<TrialState> markSynced({
    DateTime? serverStartDate,
    DateTime? serverCurrentDate,
  }) async {
    await _repo.saveSetting(keySynced, 'true');

    if (serverStartDate != null) {
      final normalizedStart = dateOnly(serverStartDate);
      final normalizedEnd =
          normalizedStart.add(const Duration(days: kTrialDurationDays));
      await _repo.saveSetting(keyStartDate, normalizedStart.toIso8601String());
      await _repo.saveSetting(keyEndDate, normalizedEnd.toIso8601String());
    }

    if (serverCurrentDate != null) {
      final serverToday = dateOnly(serverCurrentDate);
      final lastOpenedStr = await _repo.getSetting(keyLastOpenedDate);
      final storedLastOpened =
          lastOpenedStr != null && DateTime.tryParse(lastOpenedStr) != null
              ? dateOnly(DateTime.parse(lastOpenedStr))
              : serverToday;
      if (serverToday.isAfter(storedLastOpened)) {
        await _repo.saveSetting(
          keyLastOpenedDate,
          serverToday.toIso8601String(),
        );
      }
    }

    return loadAndCheckTrial(nowOverride: serverCurrentDate);
  }
}
