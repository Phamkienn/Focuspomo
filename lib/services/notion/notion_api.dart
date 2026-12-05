import 'dart:async';

import 'notion_errors.dart';
import 'notion_http.dart';

typedef Json = Map<String, Object?>;

/// The Notion requests Pomo makes, on top of [NotionTransport].
///
/// Requests go one at a time, at least [minGap] apart (Notion allows about
/// three a second). A 429 waits as long as Notion asks; server errors and
/// lost connections are tried again a few times.
class NotionApi {
  NotionApi(
    this._transport,
    this._token, {
    Future<void> Function(Duration)? sleep,
    DateTime Function()? now,
  }) : _sleep = sleep ?? Future<void>.delayed,
       _now = now ?? DateTime.now;

  static const minGap = Duration(milliseconds: 350);
  static const maxWait = Duration(seconds: 30);

  final NotionTransport _transport;
  final String _token;
  final Future<void> Function(Duration) _sleep;
  final DateTime Function() _now;
  DateTime? _last;

  /// Requests sent so far (for the sync log).
  int requests = 0;

  /// Closes the connection.
  void close() => _transport.close();

  /// "1a2b…" with or without dashes → 32 lower-case hex digits; null when
  /// it is not a Notion id.
  static String? normalizeId(Object? raw) {
    if (raw is! String) return null;
    final id = raw.replaceAll('-', '').toLowerCase();
    return RegExp(r'^[0-9a-f]{32}$').hasMatch(id) ? id : null;
  }

  static String _id(String raw) =>
      normalizeId(raw) ??
      (throw const NotionException(NotionErrorKind.refused));

  // Reading ------------------------------------------------------------------

  /// Everything of one kind ("page" or "data_source") the integration can
  /// see, up to [maxPages] × 100.
  Future<List<Json>> search(String object, {int maxPages = 10}) async => _pages(
    'POST',
    'search',
    maxPages: maxPages,
    body: {
      'filter': {'property': 'object', 'value': object},
    },
  );

  Future<Json> dataSource(String id) async =>
      _call('GET', 'data_sources/${_id(id)}');

  /// Rows of a data source. [properties]: only these property ids come
  /// back (so nothing else, e.g. people, is ever fetched).
  Future<List<Json>> query(
    String dataSourceId, {
    Json? filter,
    List<Json>? sorts,
    List<String> properties = const [],
    int maxPages = 5,
  }) async => _pages(
    'POST',
    'data_sources/${_id(dataSourceId)}/query',
    maxPages: maxPages,
    query: properties.isEmpty ? null : {'filter_properties': properties},
    body: {'filter': ?filter, 'sorts': ?sorts},
  );

  /// The top-level blocks of a page.
  Future<List<Json>> children(String blockId, {int maxPages = 3}) async =>
      _pages('GET', 'blocks/${_id(blockId)}/children', maxPages: maxPages);

  Future<Json> page(String id, {List<String> properties = const []}) async =>
      _call(
        'GET',
        'pages/${_id(id)}',
        query: properties.isEmpty ? null : {'filter_properties': properties},
      );

  Future<Json> block(String id) async => _call('GET', 'blocks/${_id(id)}');

  // Writing (the only kinds there are) ----------------------------------------

  /// Sets the status property [propertyId] of a page to [name].
  Future<void> setStatus(String pageId, String propertyId, String name) async =>
      _call(
        'PATCH',
        'pages/${_id(pageId)}',
        body: {
          'properties': {
            propertyId: {
              'status': {'name': name},
            },
          },
        },
      );

  /// A new Focus Log row in [dataSourceId] (only its columns: see
  /// NotionHttp.allowedWrite).
  Future<Json> createRow(String dataSourceId, Json properties) async => _call(
    'POST',
    'pages',
    body: {
      'parent': {'type': 'data_source_id', 'data_source_id': _id(dataSourceId)},
      'properties': properties,
    },
  );

  /// Changes the Focus Log row [pageId].
  Future<void> updateRow(String pageId, Json properties) async =>
      _call('PATCH', 'pages/${_id(pageId)}', body: {'properties': properties});

  /// Ticks a to-do.
  Future<void> tick(String blockId) async => _call(
    'PATCH',
    'blocks/${_id(blockId)}',
    body: {
      'to_do': {'checked': true},
    },
  );

  // Internals ----------------------------------------------------------------

  Future<List<Json>> _pages(
    String method,
    String path, {
    required int maxPages,
    Map<String, List<String>>? query,
    Json? body,
  }) async {
    final results = <Json>[];
    String? cursor;
    for (var page = 0; page < maxPages; page++) {
      final Json json;
      if (method == 'GET') {
        json = await _call(
          method,
          path,
          query: {
            ...?query,
            'page_size': ['100'],
            if (cursor != null) 'start_cursor': [cursor],
          },
        );
      } else {
        json = await _call(
          method,
          path,
          query: query,
          body: {...?body, 'page_size': 100, 'start_cursor': ?cursor},
        );
      }
      final list = json['results'];
      if (list is! List) {
        throw const NotionException(NotionErrorKind.badResponse);
      }
      for (final item in list) {
        if (item is Json) results.add(item);
      }
      final next = json['next_cursor'];
      if (json['has_more'] != true || next is! String || next.isEmpty) break;
      cursor = next;
    }
    return results;
  }

  Future<Json> _call(
    String method,
    String path, {
    Map<String, List<String>>? query,
    Json? body,
  }) async {
    var limited = 0, failed = 0;
    while (true) {
      await _space();
      final NotionResponse response;
      try {
        requests++;
        response = await _transport.send(
          method,
          path,
          token: _token,
          query: query,
          body: body,
        );
      } on NotionException catch (e) {
        if (e.temporary && failed < 2) {
          failed++;
          await _sleep(Duration(seconds: failed * 2));
          continue;
        }
        rethrow;
      }
      if (response.ok) {
        final json = response.json;
        if (json is Json) return json;
        throw const NotionException(NotionErrorKind.badResponse);
      }
      if (response.status == 429 && limited < 3) {
        limited++;
        var wait = response.retryAfter ?? Duration(seconds: 2 * limited);
        if (wait > maxWait) wait = maxWait;
        if (wait < Duration.zero) wait = Duration.zero;
        await _sleep(wait);
        continue;
      }
      if (response.status >= 500 && failed < 2) {
        failed++;
        await _sleep(Duration(seconds: failed * 2));
        continue;
      }
      throw _error(response);
    }
  }

  Future<void> _space() async {
    final last = _last;
    if (last != null) {
      final since = _now().difference(last);
      if (since < minGap) await _sleep(minGap - since);
    }
    _last = _now();
  }

  static NotionException _error(NotionResponse r) {
    final json = r.json;
    final rawCode = json is Json ? json['code'] : null;
    // Only Notion's short error code is kept, never its message (which
    // may quote page content).
    final code =
        rawCode is String && RegExp(r'^[a-z_]{1,40}$').hasMatch(rawCode)
        ? rawCode
        : null;
    final kind = switch (r.status) {
      401 => NotionErrorKind.unauthorized,
      403 || 404 => NotionErrorKind.noAccess,
      429 => NotionErrorKind.rateLimited,
      >= 500 => NotionErrorKind.server,
      >= 300 && < 400 => NotionErrorKind.refused,
      _ => NotionErrorKind.invalid,
    };
    return NotionException(kind, status: r.status, code: code);
  }
}
