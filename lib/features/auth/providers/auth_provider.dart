import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../../../core/network/api_error.dart';
import '../../../core/storage/auth_storage.dart';
import '../../transaction/services/listing_thumbnail_cache.dart';
import '../models/auth_session.dart';
import '../models/registration_verification.dart';
import '../services/auth_service.dart';

class AuthProvider extends ChangeNotifier {
  final AuthService _authService = AuthService();
  final AuthStorage _storage = AuthStorage();

  AuthSession? _session;
  DateTime? _accessExpiresAt;

  RegistrationVerification? _pendingRegistration;

  Future<AuthSession>? _refreshing;

  bool _isLoading = false;
  bool _isRestoring = true;

  String? _errorMessage;
  String? _startupError;
  String? _notice;

  AuthSession? get session => _session;
  AuthUser? get user => _session?.user;

  bool get isAuthenticated => _session != null;
  bool get isLoading => _isLoading;
  bool get isRestoring => _isRestoring;

  String? get errorMessage => _errorMessage;
  String? get startupError => _startupError;
  String? get notice => _notice;

  RegistrationVerification? get pendingRegistration => _pendingRegistration;

  // Khôi phục phiên khi mở ứng dụng.
  Future<void> restore() async {
    _isRestoring = true;
    _startupError = null;
    _errorMessage = null;

    notifyListeners();

    try {
      final registration = await _storage.readRegistration();

      if (registration != null) {
        _pendingRegistration = RegistrationVerification.fromJson(
          jsonDecode(registration) as Map<String, dynamic>,
        );
      }

      final refreshToken = await _storage.readRefreshToken();

      if (refreshToken != null && refreshToken.isNotEmpty) {
        await _refreshOnce(refreshToken);
      }
    } on DioException catch (e) {
      if (_isInvalidRefresh(e)) {
        _errorMessage = 'Phiên đăng nhập đã hết hiệu lực.';
      } else {
        _startupError = ApiError.message(e);
      }
    } catch (_) {
      _startupError = 'Không thể khôi phục dữ liệu phiên đăng nhập.';
    } finally {
      _isRestoring = false;
      notifyListeners();
    }
  }

  // Lưu Refresh Token mới và cập nhật phiên.
  Future<void> _saveSession(AuthSession session) async {
    try {
      await _storage.saveRefreshToken(session.refreshToken);
    } catch (_) {
      await _clearSession();
      rethrow;
    }

    _session = session;

    _accessExpiresAt = DateTime.now().add(
      Duration(seconds: session.expiresInSeconds),
    );

    notifyListeners();
  }

  // Xóa phiên trên thiết bị.
  Future<void> _clearSession() async {
    try {
      await _storage.deleteRefreshToken();
    } finally {
      ListingThumbnailCache.clear();
      _session = null;
      _accessExpiresAt = null;

      notifyListeners();
    }
  }

  // Chờ refresh đang thực hiện trước khi kết thúc phiên.
  Future<void> _endSession() async {
    final refreshing = _refreshing;

    if (refreshing != null) {
      try {
        await refreshing;
      } catch (_) {
        // Vẫn tiếp tục kết thúc phiên.
      }
    }

    await _clearSession();
  }

  bool _isInvalidRefresh(DioException error) {
    return error.response?.statusCode == 401 ||
        ApiError.code(error) == 'REFRESH_TOKEN_ALREADY_ROTATED';
  }

  // Chỉ cho phép một yêu cầu refresh tại một thời điểm.
  Future<AuthSession> _refreshOnce(String refreshToken) {
    final existing = _refreshing;

    if (existing != null) {
      return existing;
    }

    final future = _performRefresh(refreshToken).whenComplete(() {
      _refreshing = null;
    });

    _refreshing = future;

    return future;
  }

  Future<AuthSession> _performRefresh(String refreshToken) async {
    try {
      final newSession = await _authService.refresh(refreshToken);

      await _saveSession(newSession);

      return newSession;
    } on DioException catch (e) {
      if (_isInvalidRefresh(e)) {
        await _clearSession();

        _errorMessage = 'Phiên đã hết hiệu lực. Vui lòng đăng nhập lại.';

        notifyListeners();
      }

      rethrow;
    }
  }

  // Được API Client gọi trước mỗi request.
  Future<String?> validAccessToken() async {
    final current = _session;
    final expiresAt = _accessExpiresAt;

    if (current == null || expiresAt == null) {
      return null;
    }

    final refreshBefore = DateTime.now().add(const Duration(seconds: 60));

    if (expiresAt.isAfter(refreshBefore)) {
      return current.accessToken;
    }

    final newSession = await _refreshOnce(current.refreshToken);

    return newSession.accessToken;
  }

  // Xử lý HTTP 401 của Access Token đang sử dụng.
  Future<void> invalidateIfCurrent(String token) async {
    final refreshing = _refreshing;

    if (refreshing != null) {
      try {
        await refreshing;
      } catch (_) {
        // Kiểm tra lại phiên hiện tại bên dưới.
      }
    }

    if (_session?.accessToken != token) {
      return;
    }

    try {
      await _clearSession();

      _errorMessage = 'Phiên không còn hợp lệ. Vui lòng đăng nhập lại.';
    } catch (_) {
      _errorMessage = 'Không thể xóa hoàn toàn dữ liệu phiên trên thiết bị.';
    }

    notifyListeners();
  }

  // Thực hiện thao tác xác thực có loading.
  Future<bool> _run(Future<void> Function() action) async {
    if (_isLoading || _isRestoring) {
      return false;
    }

    _isLoading = true;
    _errorMessage = null;
    _notice = null;

    notifyListeners();

    try {
      await action();
      return true;
    } catch (e) {
      _errorMessage = ApiError.message(e);
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<bool> login({required String login, required String password}) {
    return _run(() async {
      final newSession = await _authService.login(
        login: login,
        password: password,
      );

      await _saveSession(newSession);

      if (_pendingRegistration?.userId == newSession.user.id) {
        try {
          await clearRegistration();
        } catch (_) {
          // Không làm hỏng phiên đăng nhập đã tạo.
        }
      }
    });
  }

  Future<bool> logout() {
    return _run(() async {
      await _authService.logout();

      await _endSession();
    });
  }

  Future<bool> changePassword({
    required String currentPassword,
    required String newPassword,
  }) {
    return _run(() async {
      await _authService.changePassword(
        currentPassword: currentPassword,
        newPassword: newPassword,
      );

      await _endSession();

      _notice = 'Đổi mật khẩu thành công. Vui lòng đăng nhập lại.';
    });
  }

  // Lưu thông tin đăng ký chưa xác minh.
  Future<void> rememberRegistration(
    RegistrationVerification verification,
  ) async {
    _pendingRegistration = verification;
    notifyListeners();

    await _storage.saveRegistration(jsonEncode(verification.toJson()));
  }

  Future<void> clearRegistration() async {
    await _storage.deleteRegistration();

    _pendingRegistration = null;

    notifyListeners();
  }

  // Cập nhật cờ phoneVerified hoặc fullName trong session nội bộ sau khi A11/A13 thành công.
  void updateSessionUser({bool? phoneVerified, String? fullName}) {
    final current = _session;
    if (current == null) return;
    final user = current.user;
    _session = AuthSession(
      accessToken: current.accessToken,
      refreshToken: current.refreshToken,
      tokenType: current.tokenType,
      expiresInSeconds: current.expiresInSeconds,
      user: AuthUser(
        id: user.id,
        role: user.role,
        status: user.status,
        fullName: fullName ?? user.fullName,
        emailVerified: user.emailVerified,
        phoneVerified: phoneVerified ?? user.phoneVerified,
      ),
    );
    notifyListeners();
  }

  // Dùng khi người dùng không muốn khôi phục phiên cũ.
  Future<void> discardStoredSession() async {
    _isRestoring = true;
    _startupError = null;

    notifyListeners();

    try {
      await _endSession();

      _notice = 'Đã xóa phiên lưu trên thiết bị.';
    } catch (_) {
      _startupError = 'Không thể xóa phiên lưu trên thiết bị.';
    } finally {
      _isRestoring = false;
      notifyListeners();
    }
  }
}
