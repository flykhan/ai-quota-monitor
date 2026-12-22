import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:token_bar/services/webdav_client.dart';

const String _multistatus = '''
<?xml version="1.0" encoding="utf-8"?>
<d:multistatus xmlns:d="DAV:">
  <d:response>
    <d:href>/dav/quotalens/</d:href>
    <d:propstat>
      <d:prop><d:resourcetype><d:collection/></d:resourcetype></d:prop>
      <d:status>HTTP/1.1 200 OK</d:status>
    </d:propstat>
  </d:response>
  <d:response>
    <d:href>/dav/quotalens/sub/</d:href>
    <d:propstat>
      <d:prop><d:resourcetype><d:collection/></d:resourcetype></d:prop>
      <d:status>HTTP/1.1 200 OK</d:status>
    </d:propstat>
  </d:response>
  <d:response>
    <d:href>/dav/quotalens/quotalens-backup-20261222-2230.json</d:href>
    <d:propstat>
      <d:prop><d:resourcetype/></d:prop>
      <d:status>HTTP/1.1 200 OK</d:status>
    </d:propstat>
  </d:response>
  <d:response>
    <d:href>/dav/quotalens/quotalens-backup-20261222-2210.json</d:href>
    <d:propstat>
      <d:prop><d:resourcetype/></d:prop>
      <d:status>HTTP/1.1 200 OK</d:status>
    </d:propstat>
  </d:response>
  <d:response>
    <d:href>/dav/quotalens/%E4%B8%AD%E6%96%87.json</d:href>
    <d:propstat>
      <d:prop><d:resourcetype/></d:prop>
      <d:status>HTTP/1.1 200 OK</d:status>
    </d:propstat>
  </d:response>
</d:multistatus>
''';

WebDavClient _client(MockClient mock, {String base = 'https://dav.example.com/dav'}) =>
    WebDavClient(baseUri: Uri.parse(base), username: 'user', password: 'pass', client: mock);

void main() {
  test('PROPFIND lists file names, skips the collection and sub-collections', () async {
    http.Request? captured;
    final client = _client(
      MockClient((request) async {
        captured = request;
        return http.Response(_multistatus, 207, headers: {'content-type': 'application/xml'});
      }),
    );

    final names = await client.list('quotalens/');

    expect(names, <String>[
      'quotalens-backup-20261222-2210.json',
      'quotalens-backup-20261222-2230.json',
      '中文.json',
    ]);
    expect(captured!.method, 'PROPFIND');
    expect(captured!.url.toString(), 'https://dav.example.com/dav/quotalens/');
    expect(captured!.headers['Depth'], '1');
    expect(captured!.headers['Authorization'], 'Basic ${base64Encode(utf8.encode('user:pass'))}');
    expect(captured!.body, contains('propfind'));
    client.close();
  });

  test('PROPFIND works without a user name (no Authorization header)', () async {
    http.Request? captured;
    final client = WebDavClient(
      baseUri: Uri.parse('https://dav.example.com/dav'),
      client: MockClient((request) async {
        captured = request;
        return http.Response(_multistatus, 207);
      }),
    );
    await client.list('quotalens');
    expect(captured!.headers.containsKey('Authorization'), isFalse);
    client.close();
  });

  test('PUT / GET / DELETE hit the joined URL and send basic auth', () async {
    final requests = <http.Request>[];
    final client = _client(
      MockClient((request) async {
        requests.add(request);
        if (request.method == 'GET') return http.Response.bytes(<int>[1, 2, 3], 200);
        return http.Response('', 200);
      }),
      base: 'https://dav.example.com/dav/',
    );

    await client.put('quotalens/x.json', utf8.encode('{}'));
    final bytes = await client.get('quotalens/x.json');
    await client.delete('quotalens/x.json');

    expect(requests.map((r) => r.method), <String>['PUT', 'GET', 'DELETE']);
    expect(requests.map((r) => r.url.toString()).toSet(), <String>{
      'https://dav.example.com/dav/quotalens/x.json',
    });
    expect(requests.every((r) => r.headers.containsKey('Authorization')), isTrue);
    expect(requests.first.headers['Content-Type'], contains('application/json'));
    expect(requests.first.bodyBytes, utf8.encode('{}'));
    expect(bytes, <int>[1, 2, 3]);
    client.close();
  });

  test('MKCOL creates the collection and ignores 405', () async {
    for (final status in <int>[201, 405]) {
      http.Request? captured;
      final client = _client(
        MockClient((request) async {
          captured = request;
          return http.Response('', status);
        }),
      );
      await client.ensureCollection('quotalens');
      expect(captured!.method, 'MKCOL');
      expect(captured!.url.toString(), 'https://dav.example.com/dav/quotalens/');
      client.close();
    }
  });

  test('MKCOL treats 409 (missing parent) as an error', () async {
    final client = _client(MockClient((_) async => http.Response('', 409)));
    await expectLater(client.ensureCollection('quotalens'), throwsA(isA<WebDavException>()));
    client.close();
  });

  test('resolve tolerates a missing or duplicated trailing slash', () {
    final a = WebDavClient(
      baseUri: Uri.parse('https://host/dav'),
      client: MockClient((_) async => http.Response('', 200)),
    );
    final b = WebDavClient(
      baseUri: Uri.parse('https://host/dav/'),
      client: MockClient((_) async => http.Response('', 200)),
    );
    expect(a.resolve('quotalens/').toString(), 'https://host/dav/quotalens/');
    expect(b.resolve('/quotalens/x.json').toString(), 'https://host/dav/quotalens/x.json');
    a.close();
    b.close();
  });

  test('401 raises a Chinese WebDavException that never contains the password', () async {
    final client = WebDavClient(
      baseUri: Uri.parse('https://dav.example.com/dav'),
      username: 'user',
      password: 'top-secret',
      client: MockClient((_) async => http.Response('denied', 401)),
    );

    await expectLater(
      client.list('quotalens/'),
      throwsA(
        isA<WebDavException>()
            .having((e) => e.message, 'message', contains('401'))
            .having((e) => e.message, 'message', contains('认证失败')),
      ),
    );
    try {
      await client.get('quotalens/x.json');
      fail('expected a WebDavException');
    } on WebDavException catch (e) {
      expect(e.toString(), isNot(contains('top-secret')));
    }
    client.close();
  });

  test('other non-2xx statuses raise a WebDavException with the status code', () async {
    for (final status in <int>[403, 404, 500]) {
      final client = WebDavClient(
        baseUri: Uri.parse('https://dav.example.com/dav'),
        client: MockClient((_) async => http.Response('', status)),
      );
      await expectLater(
        client.put('quotalens/x.json', <int>[1]),
        throwsA(isA<WebDavException>().having((e) => e.message, 'message', contains('$status'))),
      );
      client.close();
    }
  });
}
