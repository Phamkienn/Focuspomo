import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Where the database key lives.
abstract interface class KeyStore {
  Future<String?> read();
  Future<void> write(String key);
}

/// The operating system's secure storage: Android Keystore, iOS Keychain,
/// Windows DPAPI. The key never leaves this device.
class SecureKeyStore implements KeyStore {
  const SecureKeyStore();

  static const _name = 'pomo.db.key';

  static const _storage = FlutterSecureStorage(
    // Never wipe silently: a lost key makes the data file unreadable, so an
    // error must reach the app (which can retry) instead.
    aOptions: AndroidOptions(resetOnError: false, migrateWithBackup: true),
    // Only on this device, only while it is unlocked, no iCloud Keychain.
    iOptions: IOSOptions(
      accessibility: KeychainAccessibility.unlocked_this_device,
    ),
  );

  @override
  Future<String?> read() => _storage.read(key: _name);

  @override
  Future<void> write(String key) => _storage.write(key: _name, value: key);
}

/// For tests.
class MemoryKeyStore implements KeyStore {
  MemoryKeyStore([this.key]);

  String? key;

  @override
  Future<String?> read() async => key;

  @override
  Future<void> write(String key) async => this.key = key;
}
