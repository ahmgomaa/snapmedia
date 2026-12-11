import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class VaultService extends ChangeNotifier {
  static const String _keyPinHash = 'snapmedia_vault_pin_hash';
  static const String _keyPinSalt = 'snapmedia_vault_pin_salt';
  static const String _keyRecoveryHash = 'snapmedia_vault_recovery_hash';

  SharedPreferences? _prefs;
  String? _pinHash;
  String? _pinSalt;
  String? _recoveryHash;
  bool _isUnlocked = false;

  bool get isPinConfigured =>
      _pinHash != null &&
      _pinHash!.isNotEmpty &&
      _pinSalt != null &&
      _pinSalt!.isNotEmpty;

  bool get hasRecoveryQuestion =>
      _recoveryHash != null && _recoveryHash!.isNotEmpty;

  bool get isUnlocked => _isUnlocked;

  Future<void> init([SharedPreferences? prefs]) async {
    _prefs = prefs ?? await SharedPreferences.getInstance();
    _pinHash = _prefs?.getString(_keyPinHash);
    _pinSalt = _prefs?.getString(_keyPinSalt);
    _recoveryHash = _prefs?.getString(_keyRecoveryHash);
    _isUnlocked = false;
    notifyListeners();
  }

  String _generateSalt() {
    final rng = Random.secure();
    final bytes = List<int>.generate(16, (_) => rng.nextInt(256));
    return base64UrlEncode(bytes);
  }

  String _hashValue(String value, String salt) {
    final bytes = utf8.encode('$salt:$value');
    return sha256.convert(bytes).toString();
  }

  bool _isValidFourDigitPin(String pin) {
    return RegExp(r'^\d{4}$').hasMatch(pin);
  }

  Future<bool> setupPin(String fourDigitPin, {String? recoveryAnswer}) async {
    if (!_isValidFourDigitPin(fourDigitPin)) return false;

    final salt = _generateSalt();
    final hash = _hashValue(fourDigitPin, salt);

    _pinSalt = salt;
    _pinHash = hash;
    await _prefs?.setString(_keyPinSalt, salt);
    await _prefs?.setString(_keyPinHash, hash);

    final trimmedRecovery = recoveryAnswer?.trim().toLowerCase();
    if (trimmedRecovery != null && trimmedRecovery.isNotEmpty) {
      final recoveryHash = _hashValue(trimmedRecovery, salt);
      _recoveryHash = recoveryHash;
      await _prefs?.setString(_keyRecoveryHash, recoveryHash);
    } else {
      _recoveryHash = null;
      await _prefs?.remove(_keyRecoveryHash);
    }

    _isUnlocked = true;
    notifyListeners();
    return true;
  }

  bool verifyAndUnlock(String pin) {
    if (!isPinConfigured || !_isValidFourDigitPin(pin)) return false;
    final candidateHash = _hashValue(pin, _pinSalt!);
    if (candidateHash == _pinHash) {
      _isUnlocked = true;
      notifyListeners();
      return true;
    }
    return false;
  }

  Future<bool> changePin(String oldPin, String newPin) async {
    if (!isPinConfigured ||
        !_isValidFourDigitPin(oldPin) ||
        !_isValidFourDigitPin(newPin)) {
      return false;
    }
    if (_hashValue(oldPin, _pinSalt!) != _pinHash) {
      return false;
    }

    final newSalt = _generateSalt();
    final newHash = _hashValue(newPin, newSalt);
    _pinSalt = newSalt;
    _pinHash = newHash;
    await _prefs?.setString(_keyPinSalt, newSalt);
    await _prefs?.setString(_keyPinHash, newHash);
    // Clear old recovery hash linked to previous salt unless re-set.
    _recoveryHash = null;
    await _prefs?.remove(_keyRecoveryHash);

    _isUnlocked = true;
    notifyListeners();
    return true;
  }

  Future<bool> resetWithRecovery(String answer, String newPin) async {
    if (!isPinConfigured || !hasRecoveryQuestion) return false;
    if (!_isValidFourDigitPin(newPin)) return false;

    final normalizedAnswer = answer.trim().toLowerCase();
    if (normalizedAnswer.isEmpty) return false;

    final candidate = _hashValue(normalizedAnswer, _pinSalt!);
    if (candidate != _recoveryHash) return false;

    return setupPin(newPin, recoveryAnswer: normalizedAnswer);
  }

  void lock() {
    if (!_isUnlocked) return;
    _isUnlocked = false;
    notifyListeners();
  }

  Future<Directory> ensureVaultDirectory() async {
    final docDir = await getApplicationDocumentsDirectory();
    final vaultDir = Directory(p.join(docDir.path, '.private_vault'));
    if (!await vaultDir.exists()) {
      await vaultDir.create(recursive: true);
    }
    final nomedia = File(p.join(vaultDir.path, '.nomedia'));
    if (!await nomedia.exists()) {
      await nomedia.writeAsString('');
    }
    return vaultDir;
  }

  Future<Directory> ensurePublicDownloadsDirectory() async {
    final docDir = await getApplicationDocumentsDirectory();
    final downloadsDir = Directory(p.join(docDir.path, 'downloads'));
    if (!await downloadsDir.exists()) {
      await downloadsDir.create(recursive: true);
    }
    return downloadsDir;
  }

  Future<String> moveFile({
    required String sourcePath,
    required bool toPrivateVault,
  }) async {
    final sourceFile = File(sourcePath);
    if (!await sourceFile.exists()) {
      throw const FileSystemException('Source media file no longer exists');
    }

    final targetDir = toPrivateVault
        ? await ensureVaultDirectory()
        : await ensurePublicDownloadsDirectory();
    final fileName = p.basename(sourcePath);
    var targetPath = p.join(targetDir.path, fileName);

    if (p.equals(sourcePath, targetPath)) {
      return targetPath;
    }

    if (await File(targetPath).exists()) {
      final base = p.basenameWithoutExtension(fileName);
      final ext = p.extension(fileName);
      targetPath = p.join(
        targetDir.path,
        '${base}_${DateTime.now().millisecondsSinceEpoch}$ext',
      );
    }

    try {
      await sourceFile.rename(targetPath);
    } catch (_) {
      await sourceFile.copy(targetPath);
      await sourceFile.delete();
    }
    return targetPath;
  }
}
