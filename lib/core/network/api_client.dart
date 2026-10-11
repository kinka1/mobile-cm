import 'dart:async';

import 'package:calon_mantoe/core/debug/app_logger.dart';
import 'package:calon_mantoe/core/network/api_exception.dart';
import 'package:calon_mantoe/core/storage/token_storage.dart';
import 'package:dio/dio.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';

class ApiClient {
  ApiClient({TokenStorage? tokenStorage, Dio? dio})
    : _dio = dio ?? Dio(_defaultOptions) {
    AppLogger.info('API', 'baseUrl=$defaultBaseUrl');
    if (tokenStorage != null) {
      _dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) async {
            final token = await tokenStorage.readToken();
            if (token != null && token.isNotEmpty) {
              options.headers['Authorization'] = 'Bearer $token';
            }
            AppLogger.info(
              'API',
              '${options.method} ${options.uri} auth=${token == null || token.isEmpty ? 'none' : 'bearer'} body=${_sanitize(options.data)}',
            );
            handler.next(options);
          },
          onResponse: (response, handler) {
            AppLogger.info(
              'API',
              '${response.requestOptions.method} ${response.requestOptions.uri} -> ${response.statusCode} data=${_sanitize(response.data)}',
            );
            handler.next(response);
          },
          onError: (error, handler) {
            AppLogger.error(
              'API',
              '${error.requestOptions.method} ${error.requestOptions.uri} -> ${error.response?.statusCode ?? 'no-status'} data=${_sanitize(error.response?.data)}',
              error.message,
            );
            if (_isRejectedToken(error)) {
              _unauthorizedController.add(null);
            }
            handler.next(error);
          },
        ),
      );
    }
  }

  static const _dartDefinedBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://127.0.0.1:8000/api',
  );

  static String get defaultBaseUrl {
    return dotenv.env['API_BASE_URL'] ?? _dartDefinedBaseUrl;
  }

  static final _defaultOptions = BaseOptions(
    baseUrl: defaultBaseUrl,
    headers: const {
      'Accept': 'application/json',
      'Content-Type': 'application/json',
    },
    connectTimeout: const Duration(seconds: 10),
    receiveTimeout: const Duration(seconds: 20),
  );

  final Dio _dio;
  final _unauthorizedController = StreamController<void>.broadcast();

  Stream<void> get unauthorized => _unauthorizedController.stream;

  Future<Map<String, dynamic>> getJson(
    String path, {
    Map<String, dynamic>? queryParameters,
  }) async {
    try {
      final response = await _dio.get<Object?>(
        path,
        queryParameters: queryParameters,
      );
      final data = response.data;
      if (data is Map<String, dynamic>) {
        return data;
      }
      throw const ApiException('Format response API tidak valid.');
    } on DioException catch (error) {
      throw ApiException(
        _messageFromDio(error),
        statusCode: error.response?.statusCode,
      );
    }
  }

  Future<Map<String, dynamic>> postJson(
    String path, {
    Map<String, dynamic>? body,
  }) {
    return _postJson(path, body: body);
  }

  /// Same as [postJson], but with its own [receiveTimeout] for this request.
  Future<Map<String, dynamic>> postJsonWithTimeout(
    String path, {
    Object? body,
    required Duration receiveTimeout,
  }) {
    return _postJson(
      path,
      body: body,
      options: Options(receiveTimeout: receiveTimeout),
    );
  }

  Future<Map<String, dynamic>> _postJson(
    String path, {
    Object? body,
    Options? options,
  }) async {
    try {
      final response = await _dio.post<Object?>(
        path,
        data: body,
        options: options,
      );
      final data = response.data;
      if (data is Map<String, dynamic>) {
        return data;
      }
      throw const ApiException('Format response API tidak valid.');
    } on DioException catch (error) {
      AppLogger.error(
        'API_RAW',
        'POST $path failed status=${error.response?.statusCode ?? 'no-status'}',
      );
      AppLogger.data(
        'API_RAW',
        'error.response.data',
        _sanitize(error.response?.data),
      );
      throw ApiException(
        _messageFromDio(error),
        statusCode: error.response?.statusCode,
      );
    }
  }

  Future<Map<String, dynamic>> patchJson(
    String path, {
    Map<String, dynamic>? body,
  }) async {
    try {
      final response = await _dio.patch<Object?>(path, data: body);
      final data = response.data;
      if (data is Map<String, dynamic>) return data;
      throw const ApiException('Format response API tidak valid.');
    } on DioException catch (error) {
      throw ApiException(
        _messageFromDio(error),
        statusCode: error.response?.statusCode,
      );
    }
  }

  Future<Map<String, dynamic>> putJson(
    String path, {
    Map<String, dynamic>? body,
  }) async {
    try {
      final response = await _dio.put<Object?>(path, data: body);
      final data = response.data;
      if (data is Map<String, dynamic>) return data;
      throw const ApiException('Format response API tidak valid.');
    } on DioException catch (error) {
      throw ApiException(
        _messageFromDio(error),
        statusCode: error.response?.statusCode,
      );
    }
  }

  Future<Map<String, dynamic>> deleteJson(
    String path, {
    Map<String, dynamic>? queryParameters,
  }) async {
    try {
      final response = await _dio.delete<Object?>(
        path,
        queryParameters: queryParameters,
      );
      final data = response.data;
      if (data == null || data == '') return const {};
      if (data is Map<String, dynamic>) return data;
      throw const ApiException('Format response API tidak valid.');
    } on DioException catch (error) {
      throw ApiException(
        _messageFromDio(error),
        statusCode: error.response?.statusCode,
      );
    }
  }

  Future<Map<String, dynamic>> postMultipart(
    String path, {
    required Map<String, dynamic> fields,
    String? fileField,
    String? filePath,
  }) async {
    try {
      final data = Map<String, dynamic>.from(fields)
        ..removeWhere((_, value) => value == null || value == '');
      if (fileField != null && filePath != null && filePath.isNotEmpty) {
        data[fileField] = await MultipartFile.fromFile(filePath);
      }

      final response = await _dio.post<Object?>(
        path,
        data: FormData.fromMap(data),
        options: Options(contentType: Headers.multipartFormDataContentType),
      );
      final responseData = response.data;
      if (responseData is Map<String, dynamic>) {
        return responseData;
      }
      throw const ApiException('Format response API tidak valid.');
    } on DioException catch (error) {
      AppLogger.error(
        'API_RAW',
        'POST $path failed status=${error.response?.statusCode ?? 'no-status'}',
      );
      AppLogger.data(
        'API_RAW',
        'error.response.data',
        _sanitize(error.response?.data),
      );
      throw ApiException(
        _messageFromDio(error),
        statusCode: error.response?.statusCode,
      );
    }
  }

  Future<Map<String, dynamic>> getJsonWithoutAuth(
    String path, {
    Map<String, dynamic>? queryParameters,
  }) async {
    return getJson(path, queryParameters: queryParameters);
  }

  static bool _isRejectedToken(DioException error) {
    return error.response?.statusCode == 401 &&
        error.requestOptions.headers.containsKey('Authorization');
  }

  String _messageFromDio(DioException error) {
    if (_isRejectedToken(error)) {
      return 'Sesi login tidak valid. Silakan login ulang.';
    }

    final data = error.response?.data;
    if (data is Map<String, dynamic>) {
      final errors = data['errors'];
      if (errors is Map<String, dynamic> && errors.isNotEmpty) {
        final first = errors.values.first;
        if (first is List && first.isNotEmpty) {
          return first.first.toString();
        }
      }

      final message = data['message'];
      if (message is String && message.isNotEmpty) {
        return message;
      }
    }

    return switch (error.response?.statusCode) {
      401 => 'Sesi login tidak valid. Silakan login ulang.',
      403 => 'Akses ditolak.',
      404 => 'Data tidak ditemukan.',
      422 => 'Data tidak valid.',
      500 => 'Server sedang bermasalah. Coba lagi nanti.',
      _ => 'Tidak dapat terhubung ke server POS.',
    };
  }

  static Object? _sanitize(Object? value) {
    if (value is Map) {
      return value.map((key, item) {
        final keyText = key.toString().toLowerCase();
        if (keyText.contains('password') || keyText.contains('token')) {
          return MapEntry(key, '***');
        }
        return MapEntry(key, _sanitize(item));
      });
    }
    if (value is List) {
      return value.map(_sanitize).toList(growable: false);
    }
    return value;
  }
}
