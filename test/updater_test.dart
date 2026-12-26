import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kasirku/services/updater.dart';

http.Response _json(Object? body, {int status = 200}) => http.Response(
      jsonEncode(body),
      status,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );

void main() {
  group('compareVersions', () {
    test('versi lebih baru dianggap lebih besar', () {
      expect(compareVersions('1.0.1', '1.0.0'), 1);
      expect(compareVersions('v1.2.0', '1.1.9'), 1);
      expect(compareVersions('1.2.10', '1.2.9'), 1);
      expect(compareVersions('2.0', '1.9.9'), 1);
    });

    test('versi sama dianggap sama', () {
      expect(compareVersions('1.0.0', '1.0.0'), 0);
      expect(compareVersions('v1.0', '1.0.0'), 0);
      expect(compareVersions('1.0.0+5', '1.0.0'), 0);
    });

    test('versi lebih lama dianggap lebih kecil', () {
      expect(compareVersions('1.0.0', '1.0.1'), -1);
      expect(compareVersions('1.9.9', '2.0.0'), -1);
    });
  });

  group('checkForUpdate', () {
    test('mengembalikan pembaruan bila rilis lebih baru', () async {
      late http.Request seen;
      final update = await checkForUpdate(
        repo: 'toko/kasirku',
        currentVersion: '1.0.0',
        client: MockClient((request) async {
          seen = request;
          return _json({'tag_name': 'v1.2.0', 'body': 'Perbaikan laporan'});
        }),
      );

      expect(seen.url.toString(),
          'https://api.github.com/repos/toko/kasirku/releases/latest');
      expect(update, isNotNull);
      expect(update!.version, '1.2.0');
      expect(update.notes, 'Perbaikan laporan');
      expect(update.apkUrl,
          'https://github.com/toko/kasirku/releases/latest/download/kasirku.apk');
    });

    test('null bila rilis sama atau lebih lama', () async {
      for (final tag in ['v1.0.0', 'v0.9.9']) {
        final update = await checkForUpdate(
          repo: 'toko/kasirku',
          currentVersion: '1.0.0',
          client: MockClient((_) async => _json({'tag_name': tag})),
        );
        expect(update, isNull, reason: tag);
      }
    });

    test('null bila belum ada rilis (404)', () async {
      final update = await checkForUpdate(
        repo: 'toko/kasirku',
        client: MockClient((_) async =>
            _json({'message': 'Not Found'}, status: 404)),
      );

      expect(update, isNull);
    });

    test('null tanpa memanggil jaringan bila repo belum diatur', () async {
      var called = false;
      final update = await checkForUpdate(
        client: MockClient((_) async {
          called = true;
          return _json({'tag_name': 'v9.9.9'});
        }),
      );

      expect(update, isNull);
      expect(called, isFalse);
    });

    test('melempar Exception bila server menjawab error', () async {
      await expectLater(
        checkForUpdate(
          repo: 'toko/kasirku',
          client: MockClient((_) async =>
              _json({'message': 'rate limit'}, status: 403)),
        ),
        throwsA(isA<Exception>()),
      );
    });
  });
}
