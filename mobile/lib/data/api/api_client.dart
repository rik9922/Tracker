import 'package:dio/dio.dart';
import 'package:uuid/uuid.dart';

import '../../core/config.dart';
import '../models/models.dart';

class ApiException implements Exception {
  ApiException({
    required this.message,
    this.statusCode,
    this.code,
    this.errors,
    this.duplicates = const [],
  });

  final String message;
  final int? statusCode;
  final String? code;
  final Map<String, List<String>>? errors;
  final List<Map<String, dynamic>> duplicates;

  bool get isNetworkError => statusCode == null;

  @override
  String toString() => message;
}

class ApiClient {
  ApiClient()
      : _dio = Dio(
          BaseOptions(
            baseUrl: AppConfig.apiBaseUrl,
            connectTimeout: AppConfig.requestTimeout,
            receiveTimeout: AppConfig.requestTimeout,
            sendTimeout: AppConfig.requestTimeout,
            headers: {
              'Accept': 'application/json',
              'X-Client': 'goasplit-flutter-android/1.0',
            },
          ),
        ) {
    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          final token = _token;
          if (token != null && token.isNotEmpty) {
            options.headers['Authorization'] = 'Bearer $token';
          }
          final method = options.method.toUpperCase();
          if (method == 'POST' ||
              method == 'PUT' ||
              method == 'PATCH' ||
              method == 'DELETE') {
            options.headers.putIfAbsent(
              'Idempotency-Key',
              () => _uuid.v4(),
            );
          }
          handler.next(options);
        },
        onError: (err, handler) async {
          if (err.response?.statusCode == 401 && _token != null) {
            onUnauthorized?.call();
          }
          handler.next(err);
        },
      ),
    );
  }

  final Dio _dio;
  final Uuid _uuid = const Uuid();
  String? _token;
  void Function()? onUnauthorized;

  String? get token => _token;

  void setToken(String? value) {
    _token = value;
  }

  Map<String, String> get authHeaders => {
        if (_token != null && _token!.isNotEmpty)
          'Authorization': 'Bearer $_token',
        'Accept': 'application/json',
      };

  static String? resolveAssetUrl(String? rawUrl) {
    if (rawUrl == null || rawUrl.trim().isEmpty) return null;
    final trimmed = rawUrl.trim();
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      final parsed = Uri.tryParse(trimmed);
      final targetOrigin = Uri.tryParse(AppConfig.apiOrigin);
      if (parsed != null &&
          targetOrigin != null &&
          (parsed.host == 'localhost' ||
              parsed.host == '127.0.0.1' ||
              parsed.host == '10.0.2.2')) {
        return parsed
            .replace(
              scheme: targetOrigin.scheme,
              host: targetOrigin.host,
              port: targetOrigin.port,
            )
            .toString();
      }
      return trimmed;
    }
    if (trimmed.startsWith('/')) {
      return '${AppConfig.apiOrigin}$trimmed';
    }
    return '${AppConfig.apiOrigin}/$trimmed';
  }

  Future<dynamic> get(
    String path, {
    Map<String, dynamic>? query,
  }) async {
    return _guard(() => _dio.get<dynamic>(path, queryParameters: query));
  }

  Future<dynamic> post(
    String path, {
    dynamic data,
    Map<String, dynamic>? query,
    String? idempotencyKey,
    bool isUpload = false,
  }) async {
    return _guard(
      () => _dio.post<dynamic>(
        path,
        data: data,
        queryParameters: query,
        options: Options(
          sendTimeout: isUpload ? AppConfig.uploadTimeout : null,
          receiveTimeout: isUpload ? AppConfig.uploadTimeout : null,
          headers: idempotencyKey != null
              ? {'Idempotency-Key': idempotencyKey}
              : null,
        ),
      ),
    );
  }

  Future<dynamic> patch(
    String path, {
    dynamic data,
    Map<String, dynamic>? query,
  }) async {
    return _guard(
      () => _dio.patch<dynamic>(path, data: data, queryParameters: query),
    );
  }

  Future<dynamic> delete(
    String path, {
    Map<String, dynamic>? query,
  }) async {
    return _guard(() => _dio.delete<dynamic>(path, queryParameters: query));
  }

  Future<List<int>> downloadBytes(
    String path, {
    Map<String, dynamic>? query,
  }) async {
    try {
      final resp = await _dio.get<List<int>>(
        path,
        queryParameters: query,
        options: Options(
          responseType: ResponseType.bytes,
          receiveTimeout: AppConfig.uploadTimeout,
        ),
      );
      return resp.data ?? const [];
    } on DioException catch (e) {
      throw _mapDioError(e);
    }
  }

  Future<MultipartFile> toMultipartFile(LocalAttachment file) async {
    return MultipartFile.fromFile(
      file.path,
      filename: file.name,
    );
  }

  Future<dynamic> _guard(Future<Response<dynamic>> Function() run) async {
    try {
      final response = await run();
      return response.data;
    } on DioException catch (e) {
      throw _mapDioError(e);
    }
  }

  ApiException _mapDioError(DioException e) {
    final res = e.response;
    if (res == null) {
      return ApiException(
        message: 'Cannot reach GoaSplit server. Check your connection.',
      );
    }

    final data = res.data;
    String msg = 'Request failed (${res.statusCode}).';
    String? code;
    Map<String, List<String>>? errors;
    List<Map<String, dynamic>> duplicates = const [];

    if (data is Map) {
      final map = Map<String, dynamic>.from(data);
      code = asStringOrNull(map['code']);
      if (map['errors'] is Map) {
        final errMap = <String, List<String>>{};
        (map['errors'] as Map).forEach((k, v) {
          errMap[k.toString()] =
              v is List ? v.map((e) => e.toString()).toList() : [v.toString()];
        });
        errors = errMap;
        final first = errMap.values.expand((e) => e).firstOrNull;
        if (first != null && first.isNotEmpty) {
          msg = first;
        }
      }
      final rawMessage = asStringOrNull(map['message']);
      if ((errors == null || errors.isEmpty) && rawMessage != null) {
        msg = rawMessage;
      }
      if (map['duplicates'] is List) {
        duplicates = asList(map['duplicates']).map((e) => asMap(e)).toList();
      } else if (map['data'] is Map && (map['data'] as Map)['duplicates'] is List) {
        duplicates =
            asList((map['data'] as Map)['duplicates']).map((e) => asMap(e)).toList();
      }
    }

    return ApiException(
      message: msg,
      statusCode: res.statusCode,
      code: code,
      errors: errors,
      duplicates: duplicates,
    );
  }
}

String friendlyError(Object error) {
  if (error is ApiException) return error.message;
  return error.toString().replaceFirst('Exception: ', '');
}
