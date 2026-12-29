import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Secure storage service for API keys and sensitive configuration.
/// Uses platform-specific encryption (Keychain on iOS, EncryptedSharedPreferences on Android).
class SecureStorageService {
  static const _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(
      encryptedSharedPreferences: true,
    ),
  );

  // Key constants
  static const String _keyGroq = 'GROQ_API_KEY';
  static const String _keyCerebras = 'CEREBRAS_API_KEY';
  static const String _keyOpenRouter = 'OPENROUTER_API_KEY';
  static const String _keyGemini = 'GEMINI_API_KEY';

  /// Provider identity to secure-storage credential key mapping.
  ///
  /// This is the single explicit allowlist for API credential clearing. Add a
  /// provider here only when its credential is intentionally managed by this
  /// service; arbitrary secure-storage entries are never included.
  static const Map<String, String> providerApiKeyNames = <String, String>{
    'groq': _keyGroq,
    'cerebras': _keyCerebras,
    'openRouter': _keyOpenRouter,
    'gemini': _keyGemini,
  };

  /// The exact API credential entries [clearAll] is permitted to delete.
  static List<String> get apiKeyNames =>
      List<String>.unmodifiable(providerApiKeyNames.values);

  /// Retrieves an API key by name. Returns null if not set.
  Future<String?> getApiKey(String keyName) async {
    try {
      return await _storage.read(key: keyName);
    } catch (e) {
      return null;
    }
  }

  /// Stores an API key securely. Returns true on success.
  Future<bool> setApiKey(String keyName, String value) async {
    try {
      if (value.trim().isEmpty) {
        await deleteApiKey(keyName);
        return true;
      }
      await _storage.write(key: keyName, value: value.trim());
      return true;
    } catch (e) {
      return false;
    }
  }

  /// Deletes a specific API key.
  Future<void> deleteApiKey(String keyName) async {
    try {
      await _storage.delete(key: keyName);
    } catch (_) {}
  }

  /// Clears only the explicitly allowlisted API credential entries.
  ///
  /// Never uses a broad secure-storage wipe, so protected entries such as the
  /// ledger encryption key and unrelated app preferences remain untouched.
  /// Missing keys are a safe no-op; repeated calls are safe. Returns the keys
  /// that could not be deleted so callers can report partial failures.
  Future<List<String>> clearAll() async {
    final failedKeys = <String>[];
    for (final keyName in providerApiKeyNames.values) {
      try {
        await _storage.delete(key: keyName);
      } catch (_) {
        failedKeys.add(keyName);
      }
    }
    return List<String>.unmodifiable(failedKeys);
  }

  // Convenience getters for specific providers
  Future<String?> getGroqKey() => getApiKey(_keyGroq);
  Future<String?> getCerebrasKey() => getApiKey(_keyCerebras);
  Future<String?> getOpenRouterKey() => getApiKey(_keyOpenRouter);
  Future<String?> getGeminiKey() => getApiKey(_keyGemini);

  // Convenience setters
  Future<bool> setGroqKey(String value) => setApiKey(_keyGroq, value);
  Future<bool> setCerebrasKey(String value) => setApiKey(_keyCerebras, value);
  Future<bool> setOpenRouterKey(String value) =>
      setApiKey(_keyOpenRouter, value);
  Future<bool> setGeminiKey(String value) => setApiKey(_keyGemini, value);

  // Key names for UI
  static const String groqKeyName = _keyGroq;
  static const String cerebrasKeyName = _keyCerebras;
  static const String openRouterKeyName = _keyOpenRouter;
  static const String geminiKeyName = _keyGemini;
}
