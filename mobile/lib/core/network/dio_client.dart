import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../config/api_config.dart';
import '../constants/app_constants.dart';

final secureStorageProvider = Provider<FlutterSecureStorage>((ref) {
  return const FlutterSecureStorage();
});

final dioProvider = Provider<Dio>((ref) {
  final storage = ref.watch(secureStorageProvider);

  final dio = Dio(
    BaseOptions(
      baseUrl: ApiConfig.baseUrl,
      connectTimeout: ApiConfig.connectTimeout,
      receiveTimeout: ApiConfig.receiveTimeout,
      headers: {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
      },
    ),
  );

  Future<bool>? refreshing;
  Future<bool> rotate() async {
    final old = await storage.read(key: AppConstants.storageKeyRefreshToken);
    if (old == null) return false;
    final data = (await dio.post(
      '/auth/refresh',
      data: {'refreshToken': old},
    )).data;
    if (await storage.read(key: AppConstants.storageKeyRefreshToken) != old) {
      return false;
    }
    await storage.write(
      key: AppConstants.storageKeyRefreshToken,
      value: data['refreshToken'],
    );
    await storage.write(
      key: AppConstants.storageKeyAccessToken,
      value: data['accessToken'],
    );
    return true;
  }

  dio.interceptors.add(
    InterceptorsWrapper(
      onRequest: (options, handler) async {
        final token = await storage.read(
          key: AppConstants.storageKeyAccessToken,
        );
        if (token != null && !options.path.startsWith('/auth/')) {
          options.headers['Authorization'] = 'Bearer $token';
        }
        return handler.next(options);
      },
      onError: (DioException error, handler) async {
        final opts = error.requestOptions;
        if (error.response?.statusCode == 401 &&
            !opts.path.startsWith('/auth/') &&
            opts.extra['retry'] != true) {
          try {
            final current = await storage.read(
              key: AppConstants.storageKeyAccessToken,
            );
            if (current != null &&
                opts.headers['Authorization'] == 'Bearer $current') {
              final ok = await (refreshing ??= rotate().whenComplete(
                () => refreshing = null,
              ));
              if (ok) {
                opts.extra['retry'] = true;
                return handler.resolve(await dio.fetch(opts));
              }
            }
          } catch (_) {}
        }
        return handler.next(error);
      },
    ),
  );

  return dio;
});
