import 'support/native_timer_fake.dart';

import 'package:coffey_table_recipes/src/child_mode.dart';

import 'dart:async';

import 'package:coffey_table_recipes/src/active_timers.dart';
import 'package:coffey_table_recipes/src/native_timers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  tearDown(() {
    childMode.value = false;
    NativeTimers.active.value = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(NativeTimers.channel, null);
  });

  testWidgets(
    'start alarms show absolute times and cooking timers keep counting down',
    (tester) async {
      final now = DateTime.now();
      final deadline = now.add(const Duration(minutes: 20));
      final alarm = {
        'key': 'plan-start:account:session',
        'deadline': deadline.millisecondsSinceEpoch,
        'title': 'Dinner · Start cooking',
      };
      final cooking = {
        'key': 'recipe:step',
        'deadline': deadline.millisecondsSinceEpoch,
        'title': 'Simmer',
      };
      final rows = [alarm, cooking];
      var nativeReads = 0;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(NativeTimers.channel, (call) async {
            if (call.method == 'list') {
              nativeReads++;
              return rows;
            }
            return null;
          });
      final navigator = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navigator,
          builder: (_, child) => Overlay.wrap(
            child: ActiveTimerHost(navigatorKey: navigator, child: child!),
          ),
          home: const Scaffold(body: Text('Recipe')),
        ),
      );
      await tester.pumpAndSettle();
      final initialReads = nativeReads;
      await tester.pump(const Duration(seconds: 11));
      expect(nativeReads, initialReads);
      final context = tester.element(find.text('Recipe'));
      final scheduled = formatStartAlarmTime(context, deadline, now: now);
      expect(find.text(scheduled), findsOneWidget);
      expect(
        cookingTimerStatus(context, alarm, now.add(const Duration(minutes: 1))),
        scheduled,
      );
      expect(
        timerCountdown(cooking, now),
        isNot(timerCountdown(cooking, now.add(const Duration(minutes: 1)))),
      );
      await tester.tap(find.text('2 timers and alarms'));
      await tester.pumpAndSettle();
      expect(find.text(scheduled), findsWidgets);
      expect(find.text('Dinner · Start cooking'), findsOneWidget);
      expect(find.text('Simmer'), findsOneWidget);
      final tomorrow = DateTime(now.year, now.month, now.day + 1, 17, 2);
      final dated = formatStartAlarmTime(context, tomorrow, now: now);
      expect(
        dated,
        contains(MaterialLocalizations.of(context).formatShortDate(tomorrow)),
      );
      await tester.pumpWidget(const SizedBox());
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'timers remain visible across pages and stop safely from the global sheet',
    (tester) async {
      final native = NativeTimerFake()..failCancel = true;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(NativeTimers.channel, native.call);
      final navigator = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navigator,
          builder: (_, child) => ChildModeScope(
            child: Overlay.wrap(
              child: ActiveTimerHost(navigatorKey: navigator, child: child!),
            ),
          ),
          home: const Scaffold(body: Text('Recipe page')),
        ),
      );
      await tester.pump();
      await NativeTimers.schedule(
        '14:1',
        DateTime.now().add(const Duration(minutes: 3)),
        'Orange chicken',
      );
      await tester.pump();
      expect(find.text('Orange chicken'), findsOneWidget);
      navigator.currentState!.push(
        MaterialPageRoute<void>(
          builder: (_) => const Scaffold(body: Text('Another page')),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Another page'), findsOneWidget);
      expect(find.text('Orange chicken'), findsOneWidget);
      await tester.tap(find.text('Orange chicken'));
      await tester.pumpAndSettle();
      childMode.value = true;
      await tester.pump();
      expect(
        tester
            .widget<TextButton>(find.widgetWithText(TextButton, 'Cancel'))
            .onPressed,
        isNull,
      );
      childMode.value = false;
      await tester.pump();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Could not stop'), findsOneWidget);
      expect(NativeTimers.active.value, hasLength(1));
      native.failCancel = false;
      await NativeTimers.schedule(
        '14:2',
        DateTime.now().add(const Duration(minutes: 5)),
        'Bread',
      );
      await tester.pump();
      await tester.tap(find.text('Cancel').first);
      await tester.pumpAndSettle();
      expect(find.byType(RunningTimersSheet), findsNothing);
      expect(find.text('Another page'), findsOneWidget);
      expect(find.text('Orange chicken'), findsNothing);
      expect(NativeTimers.active.value.single['title'], 'Bread');
      await tester.pumpWidget(const SizedBox());
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'Silence offers a separate timer and repeated additions preserve the preset',
    (tester) async {
      final native = NativeTimerFake();
      final now = DateTime.now();
      native.rows.add({
        'key': 'range',
        'title': 'Soup',
        'deadline': now
            .subtract(const Duration(seconds: 1))
            .millisecondsSinceEpoch,
        'extension_seconds': 120,
      });
      native.failAction = true;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(NativeTimers.channel, native.call);
      await NativeTimers.restore();
      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: RunningTimersSheet())),
      );
      expect(find.text('Silence'), findsOneWidget);
      expect(find.text('Add 2 min'), findsNothing);
      await tester.tap(find.text('Silence'));
      await tester.pump();
      expect(NativeTimers.active.value.single['cancelled'], isNull);
      native.failAction = false;
      await tester.tap(find.text('Silence'));
      await tester.pump();
      expect(NativeTimers.active.value.single['cancelled'], true);
      expect(find.text('Start 2 min timer'), findsOneWidget);
      final selected = DateTime.now().add(const Duration(seconds: 45));
      native.now = () => selected;
      await tester.tap(find.text('Start 2 min timer'));
      await tester.pump();
      expect(
        NativeTimers.active.value.single['deadline'],
        selected.add(const Duration(minutes: 2)).millisecondsSinceEpoch,
      );
      expect(find.text('Add 2 min'), findsOneWidget);
      await tester.tap(find.text('Add 2 min'));
      await tester.pump();
      await tester.tap(find.text('Add 2 min'));
      await tester.pump();
      expect(
        NativeTimers.active.value.single['deadline'],
        selected.add(const Duration(minutes: 6)).millisecondsSinceEpoch,
      );
      expect(NativeTimers.active.value.single['extension_seconds'], 120);
      await tester.pumpWidget(const SizedBox());
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'shared timer controls recover when the native record is missing',
    (tester) async {
      final native = NativeTimerFake();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(NativeTimers.channel, native.call);
      final now = DateTime.now();
      final timer = {
        'deadline': now
            .subtract(const Duration(seconds: 1))
            .millisecondsSinceEpoch,
        'title': 'Soup',
        'extension_seconds': 120,
      };
      await NativeTimers.silence('missing', timer: timer);
      expect(NativeTimers.active.value.single['cancelled'], true);
      expect(NativeTimers.active.value.single['extra_offer_seconds'], 120);
      await NativeTimers.extend('missing');
      expect(NativeTimers.active.value.single['cancelled'], false);
      expect(NativeTimers.active.value.single['extension_seconds'], 120);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets('an older restore cannot erase a newly scheduled timer', (
    tester,
  ) async {
    final pending = Completer<List<dynamic>>();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          NativeTimers.channel,
          (call) async => call.method == 'list' ? pending.future : null,
        );
    final restore = NativeTimers.restore();
    await tester.pump();
    await NativeTimers.schedule(
      '1:2',
      DateTime.now().add(const Duration(minutes: 1)),
      'Soup',
    );
    pending.complete([]);
    await restore;
    expect(NativeTimers.active.value.single['title'], 'Soup');
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets(
    'selecting a tone previews for one second and selector close stops without saving',
    (tester) async {
      final calls = <MethodCall>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(NativeTimers.channel, (call) async {
            calls.add(call);
            return null;
          });
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => showModalBottomSheet<String>(
                  context: context,
                  isScrollControlled: true,
                  builder: (_) => const AlarmTonePicker(
                    selected: '',
                    tones: [
                      {'value': '', 'label': 'Default alarm'},
                      {'value': 'bright.wav', 'label': 'Bright bell'},
                    ],
                  ),
                ),
                child: const Text('Choose'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Choose'));
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.play_circle_outline), findsNothing);
      expect(find.byIcon(Icons.stop_circle_outlined), findsNothing);
      await tester.tap(find.text('Bright bell'));
      await tester.pump();
      expect(calls.last.method, 'previewTone');
      expect(calls.last.arguments, {'tone': 'bright.wav'});
      await tester.tap(find.text('Default alarm'));
      await tester.pump();
      expect(calls.last.arguments, {'tone': ''});
      expect(calls[calls.length - 2].method, 'stopPreview');
      await tester.pump(const Duration(milliseconds: 999));
      expect(calls.last.method, 'previewTone');
      await tester.pump(const Duration(milliseconds: 1));
      expect(calls.last.method, 'stopPreview');
      await tester.tap(find.text('Bright bell'));
      await tester.pump();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(calls.last.method, 'stopPreview');
      expect(calls.where((call) => call.method == 'setTone'), isEmpty);
      await tester.pumpWidget(const SizedBox());
      expect(tester.takeException(), isNull);
    },
  );
}
