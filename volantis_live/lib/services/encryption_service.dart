import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'file_cipher.dart';

/// Service for encrypting and decrypting downloaded recordings
/// Uses AES-256-CBC encryption with keys stored in secure storage
class EncryptionService {
  static EncryptionService? _instance;
  static const String _keyStorageKey = 'volantis_recording_encryption_key';
  static const String _ivStorageKey = 'volantis_recording_encryption_iv';

  final FlutterSecureStorage _secureStorage;
  Uint8List? _encryptionKey;
  Uint8List? _encryptionIV;

  EncryptionService._()
    : _secureStorage = const FlutterSecureStorage(
        aOptions: AndroidOptions(),
      );

  static EncryptionService get instance {
    _instance ??= EncryptionService._();
    return _instance!;
  }

  /// Initialize the encryption service - must be called before using encryption
  Future<void> init() async {
    await _loadOrGenerateKey();
  }

  /// Load existing key or generate a new one
  Future<void> _loadOrGenerateKey() async {
    // Try to load existing key
    final storedKey = await _secureStorage.read(key: _keyStorageKey);
    final storedIV = await _secureStorage.read(key: _ivStorageKey);

    if (storedKey != null && storedIV != null) {
      // Use existing key
      _encryptionKey = base64Decode(storedKey);
      _encryptionIV = base64Decode(storedIV);
    } else {
      // Generate new key and IV
      _encryptionKey = _secureRandomBytes(32); // 256-bit key
      _encryptionIV = _secureRandomBytes(16); // 128-bit IV

      // Store them securely
      await _secureStorage.write(
        key: _keyStorageKey,
        value: base64Encode(_encryptionKey!),
      );
      await _secureStorage.write(
        key: _ivStorageKey,
        value: base64Encode(_encryptionIV!),
      );
    }
  }

  /// Generate cryptographically secure random bytes
  Uint8List _secureRandomBytes(int length) {
    final random = Random.secure();
    return Uint8List.fromList(
      List<int>.generate(length, (_) => random.nextInt(256)),
    );
  }

  Future<void> encryptFile(String sourcePath, String destPath) =>
      _run(sourcePath, destPath, encrypt: true);

  Future<void> decryptFile(String encryptedPath, String destPath) =>
      _run(encryptedPath, destPath, encrypt: false);

  Future<void> _run(String from, String to, {required bool encrypt}) {
    if (!isInitialized) throw Exception('Encryption service not initialized');
    return cipherFile(
      source: from,
      destination: to,
      key: _encryptionKey!,
      iv: _encryptionIV!,
      encrypt: encrypt,
    );
  }

  /// Delete encryption keys (use with caution - will make all downloads unreadable)
  Future<void> deleteKeys() async {
    await _secureStorage.delete(key: _keyStorageKey);
    await _secureStorage.delete(key: _ivStorageKey);
    _encryptionKey = null;
    _encryptionIV = null;
  }

  /// Check if encryption is initialized
  bool get isInitialized => _encryptionKey != null && _encryptionIV != null;
}
