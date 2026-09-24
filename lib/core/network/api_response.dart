import 'package:calon_mantoe/core/network/api_exception.dart';

class ApiResponse<T> {
  const ApiResponse({
    required this.status,
    required this.message,
    required this.data,
  });

  final String status;
  final String message;
  final T? data;

  static ApiResponse<T> fromJson<T>(
    Map<String, dynamic> json,
    T Function(Object? data) parseData,
  ) {
    final status = json['status'];
    final message = json['message'];

    if (status is! String || message is! String) {
      throw const ApiException('Format response API tidak valid.');
    }

    return ApiResponse<T>(
      status: status,
      message: message,
      data: json['data'] == null ? null : parseData(json['data']),
    );
  }
}

class PaginatedResponse<T> {
  const PaginatedResponse({
    required this.currentPage,
    required this.data,
    required this.total,
    required this.perPage,
    required this.lastPage,
  });

  final int currentPage;
  final List<T> data;
  final int total;
  final int perPage;
  final int lastPage;

  static PaginatedResponse<T> fromJson<T>(
    Object? source,
    T Function(Map<String, dynamic> json) parseItem,
  ) {
    if (source is! Map<String, dynamic>) {
      throw const ApiException('Format pagination API tidak valid.');
    }

    final items = source['data'];
    if (items is! List) {
      throw const ApiException('Format list API tidak valid.');
    }

    return PaginatedResponse<T>(
      currentPage: _readInt(source['current_page']),
      data: items
          .whereType<Map<String, dynamic>>()
          .map(parseItem)
          .toList(growable: false),
      total: _readInt(source['total']),
      perPage: _readInt(source['per_page']),
      lastPage: _readInt(source['last_page'], fallback: 1),
    );
  }

  static int _readInt(Object? value, {int fallback = 0}) {
    if (value is int) return value;
    if (value is String) return int.tryParse(value) ?? fallback;
    return fallback;
  }
}
