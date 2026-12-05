import 'dart:async';

import 'package:pomo/services/notion/notion_errors.dart';
import 'package:pomo/services/notion/notion_http.dart';

class SentRequest {
  SentRequest(this.method, this.path, this.token, this.query, this.body);

  final String method;
  final String path;
  final String token;
  final Map<String, List<String>>? query;
  final Map<String, Object?>? body;
}

typedef Handler = FutureOr<NotionResponse> Function(SentRequest request);

/// A Notion that answers from handlers. Every request first goes through
/// the same checks as the real transport, so a test fails if the app ever
/// tries something the real one would refuse.
class FakeNotion implements NotionTransport {
  final sent = <SentRequest>[];
  final _handlers = <String, Handler>{};

  /// Answers what no handler of [on] does.
  Handler? fallback;

  /// Thrown instead of answering (e.g. offline), while set.
  NotionException? failure;

  static NotionResponse ok(Object? json) => NotionResponse(200, json);

  void on(String method, String path, Handler handler) =>
      _handlers['$method $path'] = handler;

  Map<String, Object?>? get lastBody => sent.isEmpty ? null : sent.last.body;

  List<SentRequest> writes() => [
    for (final r in sent)
      if (NotionHttp.isWrite(r.method, r.path)) r,
  ];

  @override
  Future<NotionResponse> send(
    String method,
    String path, {
    required String token,
    Map<String, List<String>>? query,
    Map<String, Object?>? body,
  }) async {
    NotionHttp.uriFor(method, path, query);
    if (NotionHttp.isWrite(method, path) &&
        !NotionHttp.allowedWrite(method, path, body)) {
      throw const NotionException(NotionErrorKind.refused);
    }
    final request = SentRequest(method, path, token, query, body);
    sent.add(request);
    if (failure case final failure?) throw failure;
    final handler = _handlers['$method $path'] ?? fallback;
    if (handler == null) {
      return const NotionResponse(404, {'code': 'object_not_found'});
    }
    return handler(request);
  }

  @override
  void close() {}
}
