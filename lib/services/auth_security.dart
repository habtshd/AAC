import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

/// Cryptographic helpers for offline-capable Phone + PIN/Password authentication.
///
/// Uses a 16-byte cryptographically random salt (`Random.secure()`) and
/// SHA-256 (`package:crypto`) stored as `<saltHex>:<hashHex>`.
class AuthSecurity {
  AuthSecurity._();

  static const int minPinLength = 4;

  /// Validates that a PIN or password has at least [minPinLength] non-space chars.
  static bool isValidPinOrPassword(String raw) {
    return raw.trim().length >= minPinLength;
  }

  /// Generates a salted SHA-256 hash in `<saltHex>:<hashHex>` format.
  static String hashSecret(String secret) {
    final normalized = secret.trim();
    final rng = Random.secure();
    final saltBytes = List<int>.generate(16, (_) => rng.nextInt(256));
    final saltHex = _bytesToHex(saltBytes);
    final digest = sha256.convert(utf8.encode('$saltHex:$normalized'));
    return '$saltHex:${digest.toString()}';
  }

  /// Verifies [secret] against a `<saltHex>:<hashHex>` string in constant time.
  static bool verifySecret(String secret, String storedHash) {
    final parts = storedHash.split(':');
    if (parts.length != 2) return false;
    final saltHex = parts[0];
    final expectedHex = parts[1];
    if (saltHex.isEmpty || expectedHex.isEmpty) return false;

    final actualHex =
        sha256.convert(utf8.encode('$saltHex:${secret.trim()}')).toString();
    return _constantTimeEquals(actualHex, expectedHex);
  }

  static String _bytesToHex(List<int> bytes) {
    final buf = StringBuffer();
    for (final b in bytes) {
      buf.write(b.toRadixString(16).padLeft(2, '0'));
    }
    return buf.toString();
  }

  static bool _constantTimeEquals(String a, String b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return diff == 0;
  }
}
