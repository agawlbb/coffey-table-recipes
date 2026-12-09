import 'package:flutter/services.dart';

/// Platform boundary fake for Dart UI/outbox tests; not an AlarmKit test.
class NativeTimerFake {
  NativeTimerFake({this.installation = 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa'});
  final String installation;
  final rows = <Map<String, dynamic>>[];
  final pending = <Map<String, dynamic>>[];
  bool failCancel = false;
  bool failAction = false;
  int sequence = 0;
  DateTime Function() now = DateTime.now;

  Future<dynamic> call(MethodCall call) async {
    final args = Map<String, dynamic>.from(call.arguments as Map? ?? {});
    switch (call.method) {
      case 'list':
        return rows.map((r) => {...r}).toList();
      case 'pendingActions':
        return pending.map((r) => {...r}).toList();
      case 'acknowledgeAction':
        pending.removeWhere((r) => r['operation_id'] == args['operation_id']);
      case 'schedule':
        rows.removeWhere((r) => r['key'] == args['key']);
        rows.add({...args});
      case 'timerAction':
        final key = args['key'];
        final old =
            rows.where((r) => r['key'] == key).firstOrNull ??
            (args['timer'] == null
                ? null
                : <String, dynamic>{
                    ...Map<String, dynamic>.from(args['timer'] as Map),
                    'key': key,
                  });
        if (old == null) return null;
        final action = args['action'];
        if (failAction || (action == 'cancel' && failCancel)) {
          throw PlatformException(code: 'timer');
        }
        final preset =
            (action == 'start_extra'
                    ? old['extra_offer_seconds']
                    : old['extension_seconds'])
                as int? ??
            0;
        final starting = action == 'extend' || action == 'start_extra';
        final deadline = starting
            ? (action == 'extend'
                      ? old['deadline'] as int
                      : now().millisecondsSinceEpoch) +
                  preset * 1000
            : old['deadline'];
        final offer = action == 'silence' ? preset : 0;
        final body = {
          'cancelled': !starting,
          'extension_seconds': starting ? preset : 0,
          'extra_offer_seconds': offer,
          'deadline_ms': deadline,
          if (action != 'cancel') action as String: true,
        };
        rows.remove(old);
        if (starting || offer > 0) {
          rows.add({...old, ...body, 'deadline': deadline});
        }
        if ('$key'.startsWith('remote:session:')) {
          final parts = '$key'.split(':');
          pending.add({
            'account_uid': null,
            'installation_id': installation,
            'session_id': parts[2],
            'operation_id': (++sequence).toRadixString(16).padLeft(32, '0'),
            'body': {...body, 'action_id': parts[3]},
          });
        }
    }
    return null;
  }
}
