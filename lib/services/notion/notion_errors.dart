/// Why a Notion request failed. Never carries the token or page content.
enum NotionErrorKind {
  /// 401: the token is wrong or the integration was deleted.
  unauthorized,

  /// 403 / 404: the integration cannot see it (not connected).
  noAccess,

  /// 429 that did not clear after waiting.
  rateLimited,

  /// 400 / 409: Notion refused the request (e.g. a column changed).
  invalid,

  /// 5xx.
  server,

  /// No connection.
  offline,
  timeout,

  /// The secure connection could not be checked.
  tls,

  /// Too large or not what Notion sends.
  badResponse,

  /// The app itself refused to send it (not an allowed request).
  refused,
}

class NotionException implements Exception {
  const NotionException(this.kind, {this.status, this.code});

  final NotionErrorKind kind;
  final int? status;

  /// Notion's error code, e.g. "object_not_found".
  final String? code;

  /// Worth trying again later (the request may work then).
  bool get temporary => switch (kind) {
    NotionErrorKind.rateLimited ||
    NotionErrorKind.server ||
    NotionErrorKind.offline ||
    NotionErrorKind.timeout => true,
    _ => false,
  };

  /// For the user, in Vietnamese.
  String get message => switch (kind) {
    NotionErrorKind.unauthorized =>
      'Token không đúng, đã hết hạn, hoặc connection đã bị xoá. Hãy dán '
          'API token mới (Developer portal > connection > Configuration).',
    NotionErrorKind.noAccess =>
      'Connection chưa được cho thấy trang này (Developer portal > '
          'connection > Content access).',
    NotionErrorKind.rateLimited => 'Notion đang bận, app sẽ thử lại sau.',
    NotionErrorKind.invalid =>
      'Notion không nhận yêu cầu${code == null ? '' : ' ($code)'}.',
    NotionErrorKind.server => 'Notion đang gặp lỗi, app sẽ thử lại sau.',
    NotionErrorKind.offline => 'Không có mạng. App sẽ gửi khi có mạng lại.',
    NotionErrorKind.timeout => 'Notion trả lời quá lâu. App sẽ thử lại sau.',
    NotionErrorKind.tls =>
      'Không kiểm tra được kết nối bảo mật tới Notion, nên app không gửi gì.',
    NotionErrorKind.badResponse => 'Notion trả về dữ liệu lạ, app bỏ qua.',
    NotionErrorKind.refused => 'App đã chặn một yêu cầu không được phép.',
  };

  @override
  String toString() =>
      'NotionException(${kind.name}${status == null ? '' : ', $status'}'
      '${code == null ? '' : ', $code'})';
}
