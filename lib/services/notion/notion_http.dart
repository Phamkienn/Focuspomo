import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'notion_errors.dart';

/// What came back from Notion.
class NotionResponse {
  const NotionResponse(this.status, this.json, {this.retryAfter});

  final int status;

  /// The decoded body (null when empty or not JSON).
  final Object? json;

  /// From the retry-after header of a 429.
  final Duration? retryAfter;

  bool get ok => status >= 200 && status < 300;
}

/// Sends one request to the Notion API.
abstract interface class NotionTransport {
  Future<NotionResponse> send(
    String method,
    String path, {
    required String token,
    Map<String, List<String>>? query,
    Map<String, Object?>? body,
  });

  void close();
}

/// The only place in the app that opens a network connection (CI checks
/// this). Every request is checked here before it leaves:
///
/// - HTTPS to api.notion.com, port 443, path /v1/... only. No other host,
///   no plain HTTP, no redirects followed, no invalid certificates, no
///   proxy.
/// - Only the requests the app needs: reading the Schedule, and three
///   writes with a fixed shape (Status, ticking a to-do). Nothing that
///   deletes, renames or creates is let through.
/// - The token goes in the Authorization header and nowhere else; it is
///   never logged and never part of an error.
class NotionHttp implements NotionTransport {
  NotionHttp({this.timeout = const Duration(seconds: 20)});

  static const host = 'api.notion.com';
  static const version = '2025-09-03';

  /// Larger answers are refused (the Schedule needs far less).
  static const maxResponseBytes = 4 * 1024 * 1024;

  final Duration timeout;
  HttpClient? _client;

  static final _id = RegExp(r'^[0-9a-f]{32}$');

  /// The request [method] [path] is one the app is allowed to send.
  static bool allowedRequest(String method, String path) {
    final parts = path.split('/');
    bool id(int i) => parts.length > i && _id.hasMatch(parts[i]);
    switch (method) {
      case 'GET':
        return switch (parts) {
          ['pages' || 'blocks' || 'data_sources' || 'databases', _] => id(1),
          ['blocks', _, 'children'] => id(1),
          _ => false,
        };
      case 'POST':
        return switch (parts) {
          ['search'] => true,
          ['data_sources', _, 'query'] => id(1),
          _ => false,
        };
      case 'PATCH':
        return switch (parts) {
          ['pages' || 'blocks', _] => id(1),
          _ => false,
        };
      default:
        return false;
    }
  }

  /// The only two write bodies there are: set one status property, or tick
  /// a to-do.
  static bool allowedWrite(String path, Map<String, Object?>? body) {
    if (body == null) return false;
    if (path.startsWith('blocks/')) {
      return body.length == 1 &&
          body['to_do'] is Map &&
          (body['to_do'] as Map).length == 1 &&
          (body['to_do'] as Map)['checked'] == true;
    }
    final properties = body['properties'];
    if (body.length != 1 || properties is! Map || properties.length != 1) {
      return false;
    }
    final value = properties.values.single;
    if (value is! Map || value.length != 1 || value['status'] is! Map) {
      return false;
    }
    final status = value['status'] as Map;
    return status.length == 1 && status['name'] is String;
  }

  /// The URL for [path], or an error when it would go anywhere else.
  static Uri uriFor(
    String method,
    String path, [
    Map<String, List<String>>? query,
  ]) {
    if (!allowedRequest(method, path)) {
      throw const NotionException(NotionErrorKind.refused);
    }
    final uri = Uri(
      scheme: 'https',
      host: host,
      port: 443,
      path: '/v1/$path',
      queryParameters: query == null || query.isEmpty ? null : query,
    );
    if (!isAllowed(uri)) throw const NotionException(NotionErrorKind.refused);
    return uri;
  }

  /// HTTPS, api.notion.com, /v1/, nothing hidden in the URL.
  static bool isAllowed(Uri uri) =>
      uri.scheme == 'https' &&
      uri.host == host &&
      uri.port == 443 &&
      uri.userInfo.isEmpty &&
      !uri.hasFragment &&
      uri.path.startsWith('/v1/') &&
      !uri.pathSegments.contains('..');

  HttpClient _newClient() => HttpClient()
    ..connectionTimeout = const Duration(seconds: 15)
    ..idleTimeout = const Duration(seconds: 15)
    ..maxConnectionsPerHost = 2
    ..userAgent = 'Pomo'
    // Straight to Notion: never through a proxy set in the environment.
    ..findProxy = ((_) => 'DIRECT')
    // An invalid or self-signed certificate always fails.
    ..badCertificateCallback = ((_, _, _) => false);

  @override
  Future<NotionResponse> send(
    String method,
    String path, {
    required String token,
    Map<String, List<String>>? query,
    Map<String, Object?>? body,
  }) async {
    final uri = uriFor(method, path, query);
    if (method == 'PATCH' && !allowedWrite(path, body)) {
      throw const NotionException(NotionErrorKind.refused);
    }
    final client = _client ??= _newClient();
    try {
      final request = await client.openUrl(method, uri).timeout(timeout);
      request.followRedirects = false;
      request.headers
        ..set(HttpHeaders.authorizationHeader, 'Bearer $token')
        ..set('Notion-Version', version)
        ..set(HttpHeaders.acceptHeader, 'application/json');
      if (body != null) {
        final bytes = utf8.encode(jsonEncode(body));
        request.headers.contentType = ContentType.json;
        request.contentLength = bytes.length;
        request.add(bytes);
      }
      final response = await request.close().timeout(timeout);
      final text = await _read(response).timeout(timeout);
      Object? json;
      if (text.isNotEmpty) {
        try {
          json = jsonDecode(text);
        } on FormatException {
          json = null;
        }
      }
      final retry = int.tryParse(
        response.headers.value('retry-after')?.trim() ?? '',
      );
      return NotionResponse(
        response.statusCode,
        json,
        retryAfter: retry == null ? null : Duration(seconds: retry),
      );
    } on NotionException {
      rethrow;
    } on TimeoutException {
      _reset();
      throw const NotionException(NotionErrorKind.timeout);
    } on HandshakeException {
      _reset();
      throw const NotionException(NotionErrorKind.tls);
    } on TlsException {
      _reset();
      throw const NotionException(NotionErrorKind.tls);
    } on SocketException {
      _reset();
      throw const NotionException(NotionErrorKind.offline);
    } on HttpException {
      _reset();
      throw const NotionException(NotionErrorKind.offline);
    }
  }

  Future<String> _read(HttpClientResponse response) async {
    final declared = response.contentLength;
    if (declared > maxResponseBytes) {
      throw const NotionException(NotionErrorKind.badResponse);
    }
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in response) {
      bytes.add(chunk);
      if (bytes.length > maxResponseBytes) {
        throw const NotionException(NotionErrorKind.badResponse);
      }
    }
    return utf8.decode(bytes.takeBytes(), allowMalformed: true);
  }

  void _reset() {
    _client?.close(force: true);
    _client = null;
  }

  @override
  void close() => _reset();
}
