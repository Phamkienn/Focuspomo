import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Where this device's Notion token lives. Never in the database, the
/// settings or a file the app writes.
abstract interface class TokenStore {
  Future<String?> read();
  Future<void> write(String token);
  Future<void> delete();
}

/// The operating system's secure storage (Android Keystore, iOS Keychain,
/// Windows DPAPI), on this device only.
class SecureTokenStore implements TokenStore {
  const SecureTokenStore();

  static const _name = 'pomo.notion.token';

  static const _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(resetOnError: false, migrateWithBackup: true),
    iOptions: IOSOptions(
      accessibility: KeychainAccessibility.unlocked_this_device,
    ),
  );

  @override
  Future<String?> read() => _storage.read(key: _name);

  @override
  Future<void> write(String token) => _storage.write(key: _name, value: token);

  @override
  Future<void> delete() => _storage.delete(key: _name);
}

/// For tests.
class MemoryTokenStore implements TokenStore {
  MemoryTokenStore([this.token]);

  String? token;

  @override
  Future<String?> read() async => token;

  @override
  Future<void> write(String token) async => this.token = token;

  @override
  Future<void> delete() async => token = null;
}
