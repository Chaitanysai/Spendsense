import 'dart:convert';
import 'dart:math';
import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';

/// Portable planner only. The device ledger key is never exported.
class PlannerBackup {
  static const _format = 'SpendSense.planner.v1';
  static const _limit = 8 * 1024 * 1024;
  static Future<String> seal(String json, String password) =>
      compute(_transform, (true, json, password));
  static Future<String> open(String data, String password) =>
      compute(_transform, (false, data, password));
  static Future<String> _transform((bool, String, String) input) async {
    final (encrypt, data, password) = input;
    if (password.trim().length < 12 ||
        password.length > 256 ||
        data.length > _limit) {
      throw const FormatException('Invalid backup or passphrase.');
    }
    final algorithm = AesGcm.with256bits();
    final random = Random.secure();
    final parts = encrypt ? <String>[] : data.split(':');
    if (!encrypt && (parts.length != 3 || parts.first != _format)) {
      throw const FormatException('Unsupported planner backup.');
    }
    final salt = encrypt
        ? List.generate(16, (_) => random.nextInt(256))
        : base64Url.decode(parts[1]);
    if (salt.length != 16) throw const FormatException('Invalid salt.');
    final key = await Pbkdf2(
            macAlgorithm: Hmac.sha256(), iterations: 600000, bits: 256)
        .deriveKey(secretKey: SecretKey(utf8.encode(password)), nonce: salt);
    final aad = utf8.encode(_format);
    if (encrypt) {
      final box =
          await algorithm.encrypt(utf8.encode(data), secretKey: key, aad: aad);
      final encoded =
          '$_format:${base64UrlEncode(salt)}:${base64UrlEncode(box.concatenation())}';
      if (encoded.length > _limit) {
        throw const FormatException('Backup too large.');
      }
      return encoded;
    }
    final box = SecretBox.fromConcatenation(base64Url.decode(parts.last),
        nonceLength: 12, macLength: 16);
    return utf8.decode(await algorithm.decrypt(box, secretKey: key, aad: aad));
  }
}
