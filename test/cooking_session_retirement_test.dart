import 'dart:async';
import 'dart:io';

import 'package:coffey_table_recipes/src/api.dart';
import 'package:coffey_table_recipes/src/local_data.dart';
import 'package:coffey_table_recipes/src/local_sqlite.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/sqlite.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const root = '/me/cooking-sessions';
  const old = 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
  const current = 'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb';
  late Directory directory;
  late LocalSqlite database;
  late LocalData local;
  var online = false;
  late LocalWrite send;
  LocalData open() => LocalData(
    key: 'alice',
    fetch: (_) async => throw StateError('No read expected'),
    send: (path, body) => send(path, body),
    readStore: database.read,
    writeStore: database.write,
  )..connected = () => online;
  Map<String, dynamic> session(String id) => {
    'id': id,
    'completed': [],
    'timers': [],
    'joined_devices': [],
    'recipe': {'title': 'Soup', 'actions': []},
  };
  setUp(() async {
    online = false;
    directory = await Directory.systemTemp.createTemp('ctr-retirement-');
    database = LocalSqlite(
      factory: sqliteFactory,
      path: '${directory.path}/data.sqlite',
      readLegacy: (_) async => null,
    );
    local = open();
    await local.acceptCooking({
      'sessions': [session(old), session(current)],
    });
  });
  tearDown(() async {
    local.dispose();
    await database.close();
    await directory.delete(recursive: true);
  });

  for (final failure in [
    ApiException(404, 'Cooking session unavailable.', code: 'session_missing'),
    ApiException(409, 'Cooking session ended.', code: 'session_ended'),
  ]) {
    test(
      '${failure.code} retires old actions across restart without a warning',
      () async {
        await local.save('$root/$old/presence', {'open': false});
        await local.save('$root/$old/timer', {
          'operation_id': 'native-action',
          'action_id': 'timer',
          'cancelled': true,
        });
        await local.save('$root/$current/step', {
          'step_id': 's',
          'checked': true,
        });
        await local.save('/households/1/name', {'name': 'Coffey'});
        local.dispose();
        await database.close();
        local = open();
        final warnings = <Object>[];
        final finished = <String>[];
        final sent = <String>[];
        local.onSendError = (_, error) => warnings.add(error);
        local.onAcknowledged = (entry) => finished.add(entry['id'] as String);
        send = (path, body) async {
          sent.add(path);
          if (path.startsWith('$root/$old/')) throw failure;
          if (path == '$root/$current/step') {
            expect(body['step_id'], 's');
            expect(body['checked'], true);
          }
          return {};
        };
        online = true;
        await local.synchronize();
        expect(warnings, isEmpty);
        expect(finished, contains('native-action'));
        expect(
          sent,
          containsAll(['$root/$current/step', '/households/1/name']),
        );
        expect((await local.cached(root))!['sessions'], [session(current)]);
        local.dispose();
        await database.close();
        local = open();
        await local.synchronize();
        expect(
          sent.where((path) => path.startsWith('$root/$old/')),
          hasLength(1),
        );
        expect((await local.cached(root))!['sessions'], hasLength(1));
      },
    );
  }

  for (final failure in [
    TimeoutException('Disconnected'),
    ApiException(503, 'Unavailable', code: 'service_unavailable'),
    ApiException(401, 'Sign in again', code: 'unauthenticated'),
    ApiException(403, 'Access denied', code: 'permission_denied'),
    ApiException(404, 'Endpoint not found', code: 'not_found'),
  ]) {
    test(
      '$failure preserves cooking actions for delivery after recovery',
      () async {
        await local.save('$root/$old/step', {'step_id': 's', 'checked': true});
        send = (_, _) async => throw failure;
        online = true;
        await local.synchronize();
        local.dispose();
        await database.close();
        local = open();
        var delivered = false;
        send = (path, body) async {
          expect(path, '$root/$old/step');
          expect(body['checked'], true);
          delivered = true;
          return {};
        };
        await local.synchronize();
        expect(delivered, true);
        expect((await local.cached(root))!['sessions'], hasLength(2));
      },
    );
  }

  test('a rejected session creation remains pending', () async {
    await local.save(root, {
      'session_id': 'cccccccccccccccccccccccccccccccc',
      'installation_id': 'device',
      '_local_recipe': {'title': 'Soup'},
    });
    send = (_, _) async =>
        throw ApiException(404, 'Unavailable', code: 'session_missing');
    online = true;
    await local.synchronize();
    expect((await local.cached(root))!['sessions'], hasLength(3));
    var delivered = false;
    send = (path, body) async {
      expect(path, root);
      delivered = true;
      return {};
    };
    await local.synchronize();
    expect(delivered, true);
  });
}
