import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class AuthStorage {
  static const _storage = FlutterSecureStorage();

  static const _refreshTokenKey = 'revo_refresh_token';
  static const _registrationKey = 'revo_pending_registration';

  Future<void> saveRefreshToken(String token) {
    return _storage.write(key: _refreshTokenKey, value: token);
  }

  Future<String?> readRefreshToken() {
    return _storage.read(key: _refreshTokenKey);
  }

  Future<void> deleteRefreshToken() {
    return _storage.delete(key: _refreshTokenKey);
  }

  Future<void> saveRegistration(String value) {
    return _storage.write(key: _registrationKey, value: value);
  }

  Future<String?> readRegistration() {
    return _storage.read(key: _registrationKey);
  }

  Future<void> deleteRegistration() {
    return _storage.delete(key: _registrationKey);
  }
}
