import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/network/dio_client.dart';
import 'models/user_model.dart';

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return AuthRepository(
    ref.watch(dioProvider),
    ref.watch(secureStorageProvider),
  );
});

class AuthRepository {
  final Dio _dio;
  final FlutterSecureStorage _storage;

  AuthRepository(this._dio, this._storage);

  Future<UserModel> register({
    required String fullName,
    required String email,
    required String password,
    String preferredLanguage = 'ar',
    String preferredCurrency = 'SAR',
  }) async {
    final response = await _dio.post(
      '/auth/register',
      data: {
        'fullName': fullName,
        'email': email,
        'password': password,
        'preferredLanguage': preferredLanguage,
        'preferredCurrency': preferredCurrency,
      },
    );

    return _accept(response.data);
  }

  Future<UserModel> login({
    required String email,
    required String password,
  }) async {
    final response = await _dio.post(
      '/auth/login',
      data: {'email': email, 'password': password},
    );

    return _accept(response.data);
  }

  Future<UserModel> _accept(Map<String, dynamic> data) async {
    final user = UserModel.fromJson(data);
    final access = data['accessToken'] as String;
    final refresh = data['refreshToken'] as String;
    if (user.id.isEmpty || access.isEmpty || refresh.isEmpty) {
      throw const FormatException();
    }
    if (await _storage.read(key: 'smsOwner') != user.id) {
      await _storage.delete(key: 'smsOwner');
    }
    await _storage.write(key: 'owner', value: user.id);
    await _storage.write(
      key: AppConstants.storageKeyRefreshToken,
      value: refresh,
    );
    await _storage.write(
      key: AppConstants.storageKeyAccessToken,
      value: access,
    );
    return user;
  }

  Future<UserModel?> restore() async {
    final token = await _storage.read(key: AppConstants.storageKeyAccessToken);
    if (token == null || token.split('.').length != 3) return null;
    final user = UserModel.fromJson((await _dio.get('/profile')).data);
    await _storage.write(key: 'owner', value: user.id);
    return user;
  }

  Future<void> logout() async {
    final token = await _storage.read(key: AppConstants.storageKeyRefreshToken);
    for (final key in [
      'smsOwner',
      'owner',
      AppConstants.storageKeyAccessToken,
      AppConstants.storageKeyRefreshToken,
    ]) {
      await _storage.delete(key: key);
    }
    if (token != null) {
      try {
        await _dio
            .post('/auth/logout', data: {'refreshToken': token})
            .timeout(const Duration(seconds: 3));
      } catch (_) {}
    }
  }
}
