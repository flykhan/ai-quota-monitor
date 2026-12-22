import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

/// User-facing WebDAV failure (Chinese message, never contains the password).
class WebDavException implements Exception {
  const WebDavException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Minimal WebDAV client: PROPFIND / MKCOL / PUT / GET / DELETE with Basic auth.
///
/// Only what the encrypted backup needs; no XML dependency (hrefs are matched
/// with a regular expression).
class WebDavClient {
  WebDavClient({required Uri baseUri, String? username, String? password, http.Client? client})
    : _base = baseUri,
      _username = (username == null || username.isEmpty) ? null : username,
      _password = password ?? '',
      _client = client ?? http.Client(),
      _ownsClient = client == null;

  /// Every request is bounded by this timeout.
  static const Duration timeout = Duration(seconds: 30);

  static const String _propfindBody =
      '<?xml version="1.0" encoding="utf-8"?>'
      '<d:propfind xmlns:d="DAV:"><d:prop><d:resourcetype/></d:prop></d:propfind>';

  static final RegExp _hrefPattern = RegExp(
    r'<(?:[\w.-]+:)?href[^>]*>(.*?)</(?:[\w.-]+:)?href>',
    dotAll: true,
  );

  final Uri _base;
  final String? _username;
  final String _password;
  final http.Client _client;
  final bool _ownsClient;

  /// Joins [path] onto the configured base URI, tolerating a missing or
  /// duplicated trailing slash in either part.
  Uri resolve(String path) {
    var base = _base.toString();
    if (!base.endsWith('/')) base = '$base/';
    var relative = path;
    while (relative.startsWith('/')) {
      relative = relative.substring(1);
    }
    return Uri.parse(base).resolve(relative);
  }

  Map<String, String> _headers([Map<String, String>? extra]) {
    final headers = <String, String>{...?extra};
    final user = _username;
    if (user != null) {
      headers['Authorization'] = 'Basic ${base64Encode(utf8.encode('$user:$_password'))}';
    }
    return headers;
  }

  Future<http.Response> _send(
    String method,
    Uri uri, {
    Map<String, String>? headers,
    List<int>? body,
  }) async {
    try {
      final request = http.Request(method, uri)..headers.addAll(_headers(headers));
      if (body != null) request.bodyBytes = body;
      final streamed = await _client.send(request).timeout(timeout);
      return await http.Response.fromStream(streamed).timeout(timeout);
    } on TimeoutException {
      throw const WebDavException('连接 WebDAV 超时，请检查网络或服务器地址');
    } on WebDavException {
      rethrow;
    } catch (_) {
      throw const WebDavException('无法连接 WebDAV，请检查地址和网络');
    }
  }

  void _check(http.Response response, String path) {
    final status = response.statusCode;
    if (status >= 200 && status < 300) return;
    throw WebDavException(_messageFor(status, path));
  }

  static String _messageFor(int status, String path) => switch (status) {
    401 => 'WebDAV 认证失败（401）：请检查用户名和口令',
    403 => 'WebDAV 拒绝访问（403）：请检查账号权限',
    404 => 'WebDAV 路径不存在（404）：$path',
    405 => 'WebDAV 不支持该操作（405）：$path',
    409 => 'WebDAV 父目录不存在（409）：$path',
    _ => 'WebDAV 请求失败（HTTP $status）：$path',
  };

  /// Lists the file names directly inside [path] (`PROPFIND`, `Depth: 1`).
  ///
  /// Sub-collections and the collection itself are skipped; names are sorted.
  Future<List<String>> list(String path) async {
    final uri = resolve(path);
    final response = await _send(
      'PROPFIND',
      uri,
      headers: <String, String>{'Depth': '1', 'Content-Type': 'application/xml; charset=utf-8'},
      body: utf8.encode(_propfindBody),
    );
    _check(response, path);
    return parseHrefs(response.body, uri);
  }

  /// Extracts file names from a `multistatus` body. Visible for testing.
  static List<String> parseHrefs(String body, Uri requestUri) {
    final collection = '/${requestUri.pathSegments.join('/')}';
    final names = <String>[];
    for (final match in _hrefPattern.allMatches(body)) {
      final raw = match.group(1);
      if (raw == null) continue;
      var href = decodeHref(raw.trim());
      final query = href.indexOf('?');
      if (query >= 0) href = href.substring(0, query);
      final fragment = href.indexOf('#');
      if (fragment >= 0) href = href.substring(0, fragment);
      if (href == collection || href == '$collection/') continue;
      if (href.endsWith('/')) continue;
      final name = href.split('/').last;
      if (name.isEmpty) continue;
      if (!names.contains(name)) names.add(name);
    }
    names.sort();
    return names;
  }

  /// Decodes XML entities and percent escapes in a `href` value.
  static String decodeHref(String value) {
    var decoded = value
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&apos;', "'")
        .replaceAll('&#39;', "'");
    try {
      decoded = Uri.decodeFull(decoded);
    } catch (_) {
      // Keep the raw value when it is not valid percent-encoding.
    }
    return decoded;
  }

  /// Uploads [bytes] to [path] (`PUT`).
  Future<void> put(String path, List<int> bytes) async {
    final response = await _send(
      'PUT',
      resolve(path),
      headers: const <String, String>{'Content-Type': 'application/json; charset=utf-8'},
      body: bytes,
    );
    _check(response, path);
  }

  /// Downloads [path] (`GET`).
  Future<Uint8List> get(String path) async {
    final response = await _send('GET', resolve(path));
    _check(response, path);
    return response.bodyBytes;
  }

  /// Deletes [path] (`DELETE`).
  Future<void> delete(String path) async {
    final response = await _send('DELETE', resolve(path));
    _check(response, path);
  }

  /// Creates the collection [path] (`MKCOL`); an existing collection is fine.
  Future<void> ensureCollection(String path) async {
    final uri = resolve(path.endsWith('/') ? path : '$path/');
    final response = await _send('MKCOL', uri);
    // 405 = already exists. 409 means the parent collection is missing, which
    // is a real error (the following PUT would fail with a confusing message).
    if (response.statusCode == 405) return;
    _check(response, path);
  }

  void close() {
    if (_ownsClient) _client.close();
  }
}
