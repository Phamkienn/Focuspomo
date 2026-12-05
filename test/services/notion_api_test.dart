import 'package:flutter_test/flutter_test.dart';
import 'package:pomo/services/notion/notion_api.dart';
import 'package:pomo/services/notion/notion_errors.dart';
import 'package:pomo/services/notion/notion_http.dart';

import '../support/fake_notion.dart';

const _page = '11111111111111111111111111111111';
const _block = '22222222222222222222222222222222';
const _source = '33333333333333333333333333333333';

void main() {
  group('only Notion, only what the app needs', () {
    test('URLs go to https://api.notion.com/v1/ and nowhere else', () {
      final uri = NotionHttp.uriFor('GET', 'pages/$_page', {
        'filter_properties': ['a', 'b'],
      });
      expect(
        uri.toString(),
        'https://api.notion.com/v1/pages/$_page?filter_properties=a&filter_properties=b',
      );
      expect(NotionHttp.isAllowed(uri), isTrue);

      for (final bad in [
        Uri.parse('http://api.notion.com/v1/search'),
        Uri.parse('https://api.notion.com.evil.example/v1/search'),
        Uri.parse('https://evil.example/v1/search'),
        Uri.parse('https://api.notion.com:8443/v1/search'),
        Uri.parse('https://user@api.notion.com/v1/search'),
        Uri.parse('https://api.notion.com/v2/search'),
        Uri.parse('https://api.notion.com/v1/search#x'),
      ]) {
        expect(NotionHttp.isAllowed(bad), isFalse, reason: '$bad');
      }
    });

    test('only the requests the app makes are let through', () {
      final allowed = [
        ('GET', 'pages/$_page'),
        ('GET', 'blocks/$_block'),
        ('GET', 'blocks/$_block/children'),
        ('GET', 'data_sources/$_source'),
        ('POST', 'search'),
        ('POST', 'data_sources/$_source/query'),
        ('POST', 'pages'),
        ('PATCH', 'pages/$_page'),
        ('PATCH', 'blocks/$_block'),
      ];
      for (final (method, path) in allowed) {
        expect(NotionHttp.allowedRequest(method, path), isTrue, reason: path);
      }
      final refused = [
        ('DELETE', 'blocks/$_block'),
        ('DELETE', 'pages/$_page'),
        ('POST', 'databases'),
        ('POST', 'data_sources'),
        ('POST', 'comments'),
        ('POST', 'file_uploads'),
        ('POST', 'pages/$_page'),
        ('PATCH', 'blocks/$_block/children'),
        ('POST', 'blocks/$_block/children'),
        ('GET', 'users'),
        ('GET', 'users/me'),
        ('GET', 'pages/../users'),
        ('GET', 'pages/not-an-id'),
        ('GET', 'https://evil.example/x'),
        ('PATCH', 'data_sources/$_source'),
        ('PATCH', 'databases/$_source'),
      ];
      for (final (method, path) in refused) {
        expect(NotionHttp.allowedRequest(method, path), isFalse, reason: path);
        expect(
          () => NotionHttp.uriFor(method, path),
          throwsA(isA<NotionException>()),
        );
      }
    });

    test('writes can only set a status or tick a to-do', () {
      expect(
        NotionHttp.allowedWrite('PATCH', 'pages/$_page', {
          'properties': {
            'st': {
              'status': {'name': 'Done'},
            },
          },
        }),
        isTrue,
      );
      expect(
        NotionHttp.allowedWrite('PATCH', 'blocks/$_block', {
          'to_do': {'checked': true},
        }),
        isTrue,
      );
      final refused = <(String, Map<String, Object?>?)>[
        ('pages/$_page', {'archived': true}),
        ('pages/$_page', {'in_trash': true}),
        (
          'pages/$_page',
          {
            'properties': {
              'title': {
                'title': [
                  {
                    'text': {'content': 'renamed'},
                  },
                ],
              },
            },
          },
        ),
        (
          'pages/$_page',
          {
            'properties': {
              'st': {
                'status': {'name': 'Done'},
              },
            },
            'in_trash': true,
          },
        ),
        (
          'pages/$_page',
          {
            'properties': {
              'a': {
                'status': {'name': 'Done'},
              },
              'b': {
                'status': {'name': 'Done'},
              },
            },
          },
        ),
        ('blocks/$_block', {'in_trash': true}),
        (
          'blocks/$_block',
          {
            'to_do': {'checked': false},
          },
        ),
        (
          'blocks/$_block',
          {
            'to_do': {'checked': true, 'rich_text': <Object?>[]},
          },
        ),
        ('blocks/$_block', null),
      ];
      for (final (path, body) in refused) {
        expect(
          NotionHttp.allowedWrite('PATCH', path, body),
          isFalse,
          reason: '$body',
        );
      }
    });
  });

  group('NotionApi', () {
    late FakeNotion notion;
    late List<Duration> waits;
    late NotionApi api;

    setUp(() {
      notion = FakeNotion();
      waits = [];
      api = NotionApi(
        notion,
        'ntn_${'a' * 46}',
        sleep: (d) async => waits.add(d),
        now: () => DateTime(2026),
      );
    });

    test('ids are normalized', () {
      expect(
        NotionApi.normalizeId(
          '1111-1111-1111-1111-1111-1111-1111-1111'.replaceAll('-', ''),
        ),
        _page,
      );
      expect(
        NotionApi.normalizeId('ABCDEF12-3456-7890-ABCD-EF1234567890'),
        'abcdef1234567890abcdef1234567890',
      );
      expect(NotionApi.normalizeId('../users'), isNull);
      expect(NotionApi.normalizeId(42), isNull);
    });

    test('pages through results and spaces requests out', () async {
      notion.on('POST', 'search', (_) {
        final cursor = notion.lastBody?['start_cursor'];
        return FakeNotion.ok({
          'results': [
            {'id': cursor == null ? 'one' : 'two'},
          ],
          'has_more': cursor == null,
          'next_cursor': cursor == null ? 'c2' : null,
        });
      });
      final results = await api.search('page');
      expect(results.map((r) => r['id']), ['one', 'two']);
      expect(notion.lastBody?['filter'], {
        'property': 'object',
        'value': 'page',
      });
      expect(notion.lastBody?['page_size'], 100);
      // The clock stands still in this test, so the second request waits
      // the whole gap.
      expect(waits, [NotionApi.minGap]);
      expect(notion.sent.every((r) => r.token.startsWith('ntn_')), isTrue);
    });

    test('a 429 waits as long as Notion asks, then tries again', () async {
      var calls = 0;
      notion.on('GET', 'pages/$_page', (_) {
        calls++;
        return calls == 1
            ? const NotionResponse(429, null, retryAfter: Duration(seconds: 3))
            : FakeNotion.ok({'id': _page});
      });
      final page = await api.page(_page);
      expect(page['id'], _page);
      expect(waits, contains(const Duration(seconds: 3)));
    });

    test('errors keep only the code, never the message', () async {
      notion.on(
        'GET',
        'pages/$_page',
        (_) => const NotionResponse(404, {
          'object': 'error',
          'code': 'object_not_found',
          'message': 'Could not find page "My secret page"',
        }),
      );
      try {
        await api.page(_page);
        fail('should throw');
      } on NotionException catch (e) {
        expect(e.kind, NotionErrorKind.noAccess);
        expect(e.code, 'object_not_found');
        expect('$e ${e.message}', isNot(contains('secret')));
      }
    });

    test('401 is a wrong token, not retried', () async {
      notion.on('POST', 'search', (_) => const NotionResponse(401, null));
      await expectLater(
        api.search('page'),
        throwsA(
          isA<NotionException>().having(
            (e) => e.kind,
            'kind',
            NotionErrorKind.unauthorized,
          ),
        ),
      );
      expect(notion.sent, hasLength(1));
    });

    test('lost connections are tried again, then reported', () async {
      notion.on(
        'GET',
        'blocks/$_block',
        (_) => throw const NotionException(NotionErrorKind.offline),
      );
      await expectLater(
        api.block(_block),
        throwsA(
          isA<NotionException>().having((e) => e.temporary, 'temporary', true),
        ),
      );
      expect(notion.sent, hasLength(3));
    });

    test('writes have a fixed shape', () async {
      notion.on(
        'PATCH',
        'pages/$_page',
        (_) => FakeNotion.ok(const <String, Object?>{}),
      );
      notion.on(
        'PATCH',
        'blocks/$_block',
        (_) => FakeNotion.ok(const <String, Object?>{}),
      );
      await api.setStatus(_page, 'st%3D', 'In progress');
      expect(notion.lastBody, {
        'properties': {
          'st%3D': {
            'status': {'name': 'In progress'},
          },
        },
      });
      await api.tick(_block);
      expect(notion.lastBody, {
        'to_do': {'checked': true},
      });
    });

    test('bad ids never leave the app', () async {
      await expectLater(
        api.page('../../users/me'),
        throwsA(
          isA<NotionException>().having(
            (e) => e.kind,
            'kind',
            NotionErrorKind.refused,
          ),
        ),
      );
      expect(notion.sent, isEmpty);
    });
  });
}
