import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:refuge_next/src/network/graphql/luminalia.dart';
import 'package:refuge_next/src/network/luminalia_config.dart';
import 'package:refuge_next/src/widgets/utility/luminalia_rewards.dart';
import 'package:shared_preferences/shared_preferences.dart';

const event = {
  'enabled': true,
  'title': '测试光灯节',
  'url': 'https://robertsspaceindustries.com/en/comm-link/calendar',
  'anchor': 'gifts',
  'startTime': '2026-12-10T16:00:00Z',
  'endTime': '2027-01-11T20:00:00Z',
};

void main() {
  final config = LuminaliaConfig.fromJson(event);
  final end = config.endTime;
  final beforeEnd = end.subtract(const Duration(seconds: 1));

  test('uses the remote URL and the half-open UTC activity window', () {
    expect(config.calendarUrl.toString(), '${event['url']}#gifts');
    expect(
        config.isActive(config.startTime.subtract(const Duration(seconds: 1))),
        isFalse);
    expect(config.isActive(config.startTime.toLocal()), isTrue);
    expect(config.isActive(beforeEnd), isTrue);
    expect(config.isActive(end), isFalse);
    expect(
        LuminaliaCalendar.load(
            LuminaliaConfig.fromJson({...event, 'enabled': false})),
        throwsStateError);
  });

  test('rejects invalid dates and untrusted activity pages', () {
    for (final change in [
      {'url': 'https://robertsspaceindustries.com.example.org/calendar'},
      {'url': 'http://robertsspaceindustries.com/calendar'},
      {'url': 'https://robertsspaceindustries.com:8888/calendar'},
      {'startTime': event['endTime']},
      {'startTime': '2026-02-30T16:00:00Z'},
      {'endTime': '2027-01-11T20:00:00'},
    ]) {
      expect(() => LuminaliaConfig.fromJson({...event, ...change}),
          throwsFormatException);
    }
  });

  test(
      'uses valid cache on failure, remembers deactivation and expires after 24 hours',
      () async {
    SharedPreferences.setMockInitialValues({});
    var now = config.startTime;
    Future<LuminaliaConfig?> load(String? body) => LuminaliaConfig.load(
          now: () => now,
          fetch: () async => body ?? (throw TimeoutException('offline')),
        );
    expect(await load(null), isNull);
    await load(jsonEncode(event));
    expect((await load('bad json'))!.isActive(now), isTrue);
    await load(jsonEncode({...event, 'enabled': false}));
    now = now.add(const Duration(hours: 23));
    expect((await load(null))!.isActive(now), isFalse);
    now = now.add(const Duration(hours: 1));
    expect(await load(null), isNull);
  });

  group('calendar visibility', () {
    late DateTime now;
    late Completer<LuminaliaCalendar> calendar;
    int requests = 0;

    Future<void> show(WidgetTester tester) async {
      requests = 0;
      calendar = Completer<LuminaliaCalendar>();
      await tester.pumpWidget(MaterialApp(
          home: Scaffold(
              body: Column(children: [
        LuminaliaRewards(
          initialConfig: Future.value(config),
          now: () => now,
          loadCalendar: (_) {
            requests++;
            return calendar.future;
          },
        ),
        const Text('普通兑换码'),
      ]))));
      await tester.pump();
    }

    void expectHidden(WidgetTester tester) {
      expect(find.text(config.title), findsNothing);
      expect(find.byTooltip('刷新领奖状态'), findsNothing);
      expect(find.text('打开官网日历'), findsNothing);
      expect(find.byType(Divider), findsNothing);
      expect(tester.getTopLeft(find.text('普通兑换码')).dy, 0);
    }

    testWidgets('expired config takes no space and makes no requests',
        (tester) async {
      now = end;
      await show(tester);
      expectHidden(tester);
      expect(requests, 0);
    });

    testWidgets('removes the entire section at cutoff despite a pending query',
        (tester) async {
      now = beforeEnd;
      await show(tester);
      expect(find.text(config.title), findsOneWidget);
      expect(find.text('打开官网日历'), findsOneWidget);
      expect(requests, 1);
      now = end;
      await tester.pump(const Duration(seconds: 1));
      expectHidden(tester);
      calendar.completeError(StateError('late response'));
      await tester.pump();
      expectHidden(tester);
    });

    testWidgets('rechecks the deadline on resume before the timer fires',
        (tester) async {
      now = beforeEnd;
      await show(tester);
      expect(find.text(config.title), findsOneWidget);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      now = end;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expectHidden(tester);
    });
  });
}
