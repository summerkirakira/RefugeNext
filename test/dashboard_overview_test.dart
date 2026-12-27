import 'dart:ui' show DisplayFeature, DisplayFeatureState, DisplayFeatureType;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart'
    show PointerDeviceKind, kSecondaryMouseButton;
import 'package:refuge_next/src/lan/performance_telemetry.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:refuge_next/src/lan/dashboard_layout.dart';
import 'package:refuge_next/src/lan/dashboard_view.dart';
import 'package:refuge_next/src/lan/flight_page.dart';
import 'package:refuge_next/src/lan/flight_telemetry.dart';
import 'package:refuge_next/src/lan/game_telemetry.dart';
import 'package:refuge_next/src/lan/game_timeline.dart';
import 'package:refuge_next/src/lan/personal_telemetry.dart';
import 'package:refuge_next/src/lan/sc/telemetry.pb.dart'
    show TriggerGameActionStatus;
import 'package:refuge_next/src/lan/system_controls.dart';
import 'package:shared_preferences/shared_preferences.dart';

DashboardTile tile(int id, Enum source) =>
    DashboardTile(id, DashboardWidgetRegistry.bySource[source]!);
void main() {
  late DashboardView view;
  late FlightSimulation sim;
  late GameTimeline timeline;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    view = DashboardView();
    sim = FlightSimulation();
    timeline = GameTimeline.preview();
  });
  tearDown(() {
    timeline.dispose();
    view.dispose();
  });
  Future<void> show(WidgetTester tester,
      {double width = 360,
      double height = 840,
      Activity seat = Activity.pilot,
      SystemControls? controls,
      bool stale = false,
      bool dark = false,
      bool hinge = false}) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, height);
    await tester.pumpWidget(MaterialApp(
        theme: dark ? ThemeData.dark() : ThemeData.light(),
        home: Builder(
            builder: (context) => MediaQuery(
                data: MediaQuery.of(context).copyWith(displayFeatures: [
                  if (hinge)
                    DisplayFeature(
                        bounds: Rect.fromLTWH(width / 2 - 8, 0, 16, height),
                        type: DisplayFeatureType.hinge,
                        state: DisplayFeatureState.unknown)
                ]),
                child: FlightPage(
                    view: view,
                    live: seat == Activity.walking
                        ? null
                        : GameFlight('350r', 'SCM', sim.current),
                    history: sim.history,
                    person: seat == Activity.pilot
                        ? sim.person
                        : PersonalReading(activity: seat),
                    timeline: timeline,
                    performance: sim.performance,
                    controls: controls,
                    stale: stale)))));
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder target) async {
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  Finder tab(DashboardTab t) => find.byKey(ValueKey(t));
  Finder cell(int i) => find.byKey(ValueKey(i));
  Finder inCell(int id, String label) =>
      find.descendant(of: cell(id), matching: find.text(label));
  Finder edit(int i) => find.byKey(ValueKey('configure-$i'));

  test('registry keys, duplicates, empty layout and invalid local data', () {
    final specs = DashboardWidgetRegistry.entries;
    expect(DashboardWidgetRegistry.byKey.length, specs.length);
    final original = DashboardLayout([
      for (final (i, s) in specs.indexed) DashboardTile(i, s),
      tile(999, OverviewChart.speed)
          .configure(size: TileSize.full, seconds: 300)
    ]);
    expect(
        DashboardLayout.decode(original.encode()).encode(), original.encode());
    expect(DashboardLayout.decode(DashboardLayout([]).encode()).tiles, isEmpty);
    for (final raw in [
      'bad',
      '{"version":1,"items":[null]}',
      '{"version":2,"items":[]}'
    ]) {
      expect(DashboardLayout.decode(raw), same(DashboardLayout.defaults));
    }
    final repeated =
        DashboardLayout([tile(0, Reading.speed), tile(0, Reading.g)]);
    expect(DashboardLayout.decode(repeated.encode()),
        same(DashboardLayout.defaults));
  });

  testWidgets(
      'default overview fits flight, performance and controls when unfolded',
      (tester) async {
    await view.restore();
    expect(view.layout.tiles.map((tile) => tile.spec.source), [
      OverviewCard.flightMain,
      OverviewCard.instruments,
      OverviewCard.countermeasures,
      OverviewCard.performanceSummary,
      OverviewCard.power,
      OverviewCard.assistGrid,
      OverviewCard.status,
    ]);
    view.update(page: DashboardTab.overview);
    await show(tester, width: 820, height: 850);
    void checkLayout() {
      Rect rect(int i) => tester.getRect(cell(i));
      expect(rect(0).right, lessThan(rect(1).left));
      expect(rect(0).top, rect(1).top);
      expect(rect(0).bottom, rect(2).bottom);
      expect(rect(3).top, rect(4).top);
      expect(rect(5).bottom, rect(6).bottom);
      for (final column in [
        [0, 3, 5],
        [1, 2, 4, 6]
      ]) {
        for (var i = 1; i < column.length; i++) {
          final a = rect(column[i - 1]), b = rect(column[i]);
          expect(a.left, b.left);
          expect(b.top - a.bottom, closeTo(8, .1));
        }
      }
      expect(rect(6).bottom,
          lessThan(tester.getTopLeft(tab(DashboardTab.overview)).dy));
      expect(find.byType(LineChart), findsOneWidget);
      for (final m in PerformanceMetric.values) {
        expect(inCell(3, m.label), findsOneWidget);
      }
      expect(inCell(5, '飞行辅助'), findsOneWidget);
      for (final assist in [
        Assist.speed,
        Assist.gravity,
        Assist.nightVision,
        Assist.course
      ]) {
        expect(inCell(5, assist.label).hitTestable(), findsOneWidget);
      }
    }

    checkLayout();
    // Unfolded Find N5 with the system status bar excluded.
    await show(tester, width: 692, height: 722, dark: true);
    checkLayout();
    expect(find.text('舰载武器'), findsNothing);
    expect(inCell(4, '系统供电'), findsOneWidget);
    for (final group in PowerGroup.values) {
      expect(inCell(4, group.label).hitTestable(), findsOneWidget);
    }
    final switches =
        find.descendant(of: cell(4), matching: find.byType(InkWell));
    expect(switches, findsNWidgets(9));
    expect(
        tester.getBottomLeft(cell(4)).dy -
            tester.getBottomLeft(switches.last).dy,
        closeTo(10, .1));
    for (final label in ['耦合', '巡航', '起落架', 'VTOL']) {
      expect(inCell(6, label).hitTestable(), findsOneWidget);
    }
  });

  testWidgets('compact flight assists respect live permissions and stale data',
      (tester) async {
    final calls = <String>[];
    final controls = SystemControls()
      ..connect({SystemControl.speed.command}, (cmd) async {
        calls.add(cmd);
        return TriggerGameActionStatus.TRIGGER_GAME_ACTION_STATUS_OK;
      })
      ..observe(sim.current.systems,
          player: 'pilot',
          ship: '350r',
          seat: 'seat',
          activity: Activity.pilot);
    addTearDown(controls.dispose);
    view.update(page: DashboardTab.overview);
    await show(tester,
        width: 692, height: 722, controls: controls, stale: true);
    await tester.tap(inCell(5, '速度限制'));
    expect(calls, isEmpty);
    await show(tester, width: 692, height: 722, controls: controls);
    await tester.tap(inCell(5, '重力补偿'));
    await tester.tap(inCell(5, '飞控核心'));
    expect(calls, isEmpty);
    await tester.tap(inCell(5, '速度限制'));
    await tester.pump();
    expect(calls, [SystemControl.speed.command]);
    expect(controls.busy(SystemControl.speed), isTrue);
    controls.disconnect();
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
      'pin overview across seat changes and relaunch, unpin to resume seat navigation',
      (tester) async {
    await show(tester);
    expect(tester.getSemantics(tab(DashboardTab.flight)),
        isSemantics(isSelected: true));
    await tap(tester, tab(DashboardTab.overview));
    final shieldPosition = tester.getRect(cell(1));
    expect(find.descendant(of: cell(1), matching: find.text('峰值过载')),
        findsOneWidget);
    await show(tester, seat: Activity.walking);
    expect(tester.getRect(cell(1)), shieldPosition);
    expect(
        find.descendant(of: cell(1), matching: find.text('—')), findsOneWidget);
    await show(tester, seat: Activity.gunner);
    expect(view.tab, DashboardTab.overview);
    final restored = DashboardView();
    await restored.restore();
    expect(restored.tab, DashboardTab.overview);
    restored.dispose();
    await tap(tester, tab(DashboardTab.performance));
    await show(tester, seat: Activity.walking);
    expect(view.tab, isNull);
    expect(find.byIcon(Icons.person_rounded), findsOneWidget);
    final next = DashboardView();
    await next.restore();
    expect(next.tab, isNull);
    next.dispose();
  });

  testWidgets(
      'folding and window resize reflow a single ordered layout without resetting charts',
      (tester) async {
    await show(tester, width: 320);
    await tap(tester, tab(DashboardTab.overview));
    final initial = view.layout;
    expect(tester.getTopLeft(cell(1)).dy,
        greaterThan(tester.getBottomLeft(cell(0)).dy));
    expect(find.text('离地高度'), findsOneWidget);
    for (final width in [600.0, 760.0, 1280.0]) {
      await show(tester, width: width);
      expect(tester.getTopLeft(cell(1)).dy, tester.getTopLeft(cell(0)).dy);
      expect(tester.getTopLeft(cell(1)).dx,
          greaterThan(tester.getTopRight(cell(0)).dx));
      expect(tester.getSize(cell(0)).width,
          closeTo((width - 8) / (width >= 1000 ? 3 : 2) - 8, .1));
      expect(view.layout, same(initial));
      expect(tester.takeException(), isNull);
    }
    await show(tester, width: 760, hinge: true);
    expect(tester.getTopRight(cell(0)).dx, lessThan(372));
    expect(tester.getTopRight(tab(DashboardTab.overview)).dx,
        lessThanOrEqualTo(372));
    expect(tester.getTopLeft(cell(1)).dx, greaterThan(388));
    await show(tester, width: 320);
    expect(view.tab, DashboardTab.overview);
    final flightChart =
        find.descendant(of: cell(0), matching: find.byType(LineChart));
    expect(tester.widget<LineChart>(flightChart).data.maxX, 60);
  });

  testWidgets(
      'all registered components render, scroll, and tolerate missing vehicle data',
      (tester) async {
    final all = DashboardLayout([
      for (final (i, s) in DashboardWidgetRegistry.entries.indexed)
        DashboardTile(i, s)
    ]);
    await view.saveLayout(all);
    view.update(page: DashboardTab.overview);
    for (final seat in [Activity.pilot, Activity.walking]) {
      await show(tester, width: 320, height: 640, seat: seat);
      final scroll = tester
          .state<ScrollableState>(find
              .descendant(
                  of: find.byType(GridView), matching: find.byType(Scrollable))
              .first)
          .position;
      for (double offset = 0;
          offset < scroll.maxScrollExtent + 400;
          offset += 400) {
        scroll.jumpTo(offset.clamp(0, scroll.maxScrollExtent));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '$seat offset $offset');
      }
      expect(cell(all.tiles.last.id), findsOneWidget);
    }
  });

  testWidgets(
      'save and cancel drag order, duplicate size and per-instance chart choices',
      (tester) async {
    await view.saveLayout(
        DashboardLayout([tile(1, Reading.speed), tile(2, Reading.g)]));
    view.update(page: DashboardTab.overview);
    await show(tester);
    await tap(tester, find.byTooltip('编辑总览'));
    final gesture = await tester.startGesture(tester.getCenter(edit(1)));
    await tester.pump(const Duration(milliseconds: 600));
    await gesture.moveTo(tester.getCenter(edit(2)));
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();
    expect(
        tester.getCenter(edit(2)).dx, lessThan(tester.getCenter(edit(1)).dx));
    await tap(tester, find.text('保存'));
    expect(view.layout.tiles.first.id, 2);
    await tap(tester, find.byTooltip('编辑总览'));
    await tap(tester, find.byTooltip('移除航速'));
    await tap(tester, find.text('取消'));
    expect(view.layout.tiles.length, 2);
    await tap(tester, find.byTooltip('编辑总览'));
    await tap(tester, find.byTooltip('布局选项'));
    await tap(tester, find.text('清空布局'));
    expect(find.textContaining('长按拖动排序'), findsNothing);
    expect(find.text('从下方添加第一个组件'), findsNothing);
    expect(find.text('添加组件'), findsOneWidget);
    for (final range in ['30秒', '5分钟']) {
      await tap(tester, find.text('添加组件'));
      await tester.enterText(find.byType(TextField), '航速曲线');
      await tester.pumpAndSettle();
      await tap(tester, find.byKey(const ValueKey('chart.speed')));
      expect(find.text('组件预览'), findsOneWidget);
      final chip = find.widgetWithText(ChoiceChip, range);
      await tester.ensureVisible(chip);
      await tap(tester, chip);
      await tester.ensureVisible(find.text('添加到总览'));
      await tap(tester, find.text('添加到总览'));
    }
    await tap(tester, find.text('保存'));
    final charts = tester
        .widgetList<LineChart>(find.byType(LineChart))
        .map((c) => c.data.maxX);
    expect(charts, orderedEquals([30, 300]));
    final reloaded = DashboardView();
    await reloaded.restore();
    expect(reloaded.layout.encode(), view.layout.encode());
    expect(
        reloaded.layout.tiles.first.id, isNot(reloaded.layout.tiles.last.id));
    reloaded.dispose();
    await tap(tester, find.byTooltip('编辑总览'));
    await tap(tester, find.byTooltip('布局选项'));
    await tap(tester, find.text('恢复默认'));
    await tap(tester, find.text('保存'));
    expect(view.layout.encode(), DashboardLayout.defaults.encode());
  });

  testWidgets(
      'editor and stale frame cannot send commands, live tap sends once',
      (tester) async {
    final calls = <String>[];
    final controls = SystemControls()
      ..connect({QuickAction.ping.command}, (cmd) async {
        calls.add(cmd);
        return TriggerGameActionStatus.TRIGGER_GAME_ACTION_STATUS_OK;
      })
      ..observe(sim.current.systems,
          player: 'pilot',
          ship: '350r',
          seat: 'seat',
          activity: Activity.pilot);
    addTearDown(controls.dispose);
    await view.saveLayout(DashboardLayout([tile(4, QuickAction.ping)]));
    view.update(page: DashboardTab.overview);
    await show(tester, controls: controls, stale: true);
    await tap(tester, cell(4));
    expect(calls, isEmpty);
    await show(tester, controls: controls);
    await tap(tester, find.byTooltip('编辑总览'));
    await tap(tester, edit(4));
    await tap(tester, find.widgetWithText(ChoiceChip, '中'));
    await tap(tester, find.text('完成'));
    await tap(tester, find.text('保存'));
    expect(view.layout.tiles.single.size, TileSize.medium);
    expect(calls, isEmpty);
    await tap(tester, cell(4));
    expect(calls, [QuickAction.ping.command]);
  });

  test('legacy keys, typed comparison validation and per-tile configuration',
      () {
    final old = DashboardLayout.decode(
        '{"version":1,"items":[{"id":5,"type":"chart.travel","size":"large","seconds":30}]}');
    expect(old.tiles.single.metrics, [Reading.travelSpeed]);
    expect(old.tiles.single.size, TileSize.large);
    expect(old.tiles.single.seconds, 30);
    final group = [
      Reading.hull,
      Reading.shield,
      Reading.health,
      Reading.hydrogen
    ];
    final plot =
        DashboardTile.plot(4, group, size: TileSize.small, seconds: 300);
    expect(plot.size, TileSize.medium);
    final saved =
        DashboardLayout([plot.configure(size: TileSize.full)]).encode();
    final restored = DashboardLayout.decode(saved).tiles.single;
    expect(restored.metrics, group);
    expect(restored.seconds, 300);
    expect(restored.size, TileSize.full);
    for (final invalid in <List<Reading>>[
      [],
      [Reading.heart, Reading.shield],
      [Reading.arrival],
      [Reading.destination],
      [Reading.fps, Reading.fps],
      [...group, Reading.water],
    ]) {
      expect(() => DashboardTile.plot(0, invalid), throwsArgumentError);
    }
    for (final r in Reading.values) {
      expect(OverviewChart.byReading.containsKey(r),
          r != Reading.arrival && r != Reading.destination);
    }
  });

  test('aligned windows, gaps, actor-only samples and separate ship resets',
      () {
    final h = FlightHistory();
    void sample(int ms,
        {bool actor = true, double? pulse = 70, bool vehicle = true}) {
      h.overview.observe(
          ms,
          OverviewValues(vehicle ? sim.current : null,
              PersonalReading(name: 'A', heartRate: pulse), sim.performance, h),
          actor: actor);
    }

    sample(0);
    sample(200, pulse: null);
    sample(400, pulse: 100);
    sample(500, actor: false);
    expect(h.overview.window(Reading.heart, 30),
        [(29.5, 70.0), (29.7, null), (29.9, 100.0)]);
    final pulse = h.overview.window(Reading.heart, 30);
    expect(pulse.valueAt(29.6), 70);
    expect(pulse.valueAt(29.8), isNull);
    expect(pulse.valueAt(29.9), 100);
    expect(Reading.vertical.format(-.001), '0.0 m/s');
    expect(Reading.vertical.format(-.25), '-0.3 m/s');
    expect(h.overview.window(Reading.speed, 30).last.$1, 30);
    expect(h.overview.window(Reading.hull, 30).last.$2, 96);
    expect(h.overview.window(Reading.fps, 30).last.$1, 29.5);
    h.clear(shipOnly: true);
    sample(800, vehicle: false);
    expect(h.overview.window(Reading.speed, 30), isEmpty);
    expect(h.overview.window(Reading.heart, 30), hasLength(4));
    sample(302000);
    expect(h.overview.window(Reading.heart, 300), [(300.0, 70.0)]);
    h.clear();
    expect(h.overview.window(Reading.heart, 300), isEmpty);
  });

  testWidgets(
      'add four curves by metric, inspect the same timestamp and persist',
      (tester) async {
    await view.saveLayout(DashboardLayout([]));
    view.update(page: DashboardTab.overview);
    await show(tester, width: 320, height: 700);
    await tap(tester, find.byTooltip('编辑总览'));
    await tap(tester, find.text('添加组件'));
    expect(find.text('按卡片'), findsOneWidget);
    expect(find.text('历史曲线'), findsOneWidget);
    await tap(tester, find.text('按指标'));
    for (final r in [
      Reading.health,
      Reading.oxygen,
      Reading.food,
      Reading.water
    ]) {
      final row = find.byKey(ValueKey('value.${r.name}'));
      await tester.ensureVisible(row);
      await tap(tester, row);
    }
    await tap(tester, find.text('合为曲线卡'));
    expect(find.text('配置组件'), findsOneWidget);
    await tap(tester, find.text('添加到总览'));
    await tap(tester, find.text('保存'));
    expect(view.layout.tiles.single.metrics,
        [Reading.health, Reading.oxygen, Reading.food, Reading.water]);
    LineChart chart() => tester.widget<LineChart>(find.byType(LineChart));
    expect(chart().data.lineBarsData.map((l) => l.color).toSet(), hasLength(4));
    expect(chart().data.maxY, 100);
    final gesture =
        await tester.startGesture(tester.getCenter(find.byType(LineChart)));
    await tester.pump(const Duration(milliseconds: 650));
    final x = chart().data.extraLinesData.verticalLines.single.x;
    await gesture.moveBy(const Offset(36, 0));
    await tester.pump();
    expect(chart().data.extraLinesData.verticalLines.single.x, greaterThan(x));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(chart().data.extraLinesData.verticalLines, isEmpty);
    await show(tester, width: 800);
    expect(chart().data.lineBarsData, hasLength(4));
  });

  testWidgets(
      'mixed units allow a batch of values, then switch in place and add a compatible series',
      (tester) async {
    await view.saveLayout(DashboardLayout([]));
    view.update(page: DashboardTab.overview);
    await show(tester);
    await tap(tester, find.byTooltip('编辑总览'));
    await tap(tester, find.text('添加组件'));
    await tap(tester, find.text('按指标'));
    await tap(tester, find.byKey(const ValueKey('value.heart')));
    await tap(tester, find.byKey(const ValueKey('value.health')));
    expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, '合为曲线卡'))
            .onPressed,
        isNull);
    await tap(tester, find.text('数值卡 × 2'));
    await tap(tester, find.text('添加到总览'));
    await tap(tester, edit(1));
    await tap(tester, find.widgetWithText(ChoiceChip, '历史曲线'));
    await tap(tester, find.text('指标'));
    await tap(tester, find.byKey(const ValueKey('value.water')));
    await tap(tester, find.text('下一步'));
    await tap(tester, find.text('完成'));
    await tap(tester, find.text('保存'));
    expect(view.layout.tiles.map((t) => t.id), [0, 1]);
    expect(view.layout.tiles.first.spec.source, Reading.heart);
    expect(view.layout.tiles.last.metrics, [Reading.health, Reading.water]);
    expect(view.layout.tiles.last.size, TileSize.medium);
  });

  testWidgets(
      'template first, chart filtering, back navigation and cancellation',
      (tester) async {
    view.update(page: DashboardTab.overview);
    await show(tester, width: 800);
    final original = view.layout.encode();
    await tap(tester, find.byTooltip('编辑总览'));
    await tap(tester, find.text('添加组件'));
    await tap(tester, find.byKey(const ValueKey('template-chart')));
    await tap(tester, find.byKey(const ValueKey('value.health')));
    expect(
        tester
            .widget<ListTile>(find.byKey(const ValueKey('value.heart')))
            .enabled,
        isFalse);
    await tap(tester, find.text('下一步'));
    await tap(tester, find.byType(BackButton));
    expect(find.text('下一步'), findsOneWidget);
    await tap(tester, find.byType(BackButton));
    await tap(tester, find.byKey(const ValueKey('template-control')));
    await tap(tester, find.byKey(const ValueKey('quick.power')));
    await tap(tester, find.text('添加到总览'));
    await tap(tester, find.text('取消'));
    expect(view.layout.encode(), original);
  });

  Finder source(OverviewCard card) =>
      find.byKey(ValueKey('source.${card.name}'));
  Future<void> openCards(WidgetTester tester) async {
    await tap(tester, find.byTooltip('编辑总览'));
    await tap(tester, find.text('添加组件'));
    await tap(tester, find.byKey(const ValueKey('template-card')));
  }

  testWidgets(
      'all grouped previews render at handset, foldable and desktop widths',
      (tester) async {
    view.update(page: DashboardTab.overview);
    expect(OverviewCard.values, hasLength(29));
    for (final width in [320.0, 720.0, 1280.0]) {
      await show(tester, width: width, height: 720, dark: width == 720);
      await openCards(tester);
      final seen = <OverviewCard>{};
      final list = find.byKey(const ValueKey('card-gallery'));
      final position = tester
          .state<ScrollableState>(find
              .descendant(of: list, matching: find.byType(Scrollable))
              .first)
          .position;
      for (int i = 0; i < 60; i++) {
        for (final card in OverviewCard.values) {
          if (find.byKey(ValueKey('card.${card.name}')).evaluate().isNotEmpty) {
            seen.add(card);
          }
        }
        expect(tester.takeException(), isNull);
        if (position.extentAfter == 0) break;
        position
            .jumpTo((position.pixels + 340).clamp(0, position.maxScrollExtent));
        await tester.pumpAndSettle();
      }
      expect(seen, unorderedEquals(OverviewCard.values));
      await tester.enterText(find.byType(TextField), '噪声弹');
      await tester.pumpAndSettle();
      await tap(tester, find.byKey(const ValueKey('card.countermeasures')));
      expect(
          find.descendant(
              of: find.byType(BottomSheet), matching: find.text('诱饵弹')),
          findsOneWidget);
      await tap(tester, find.text('添加到总览'));
      await tap(tester, find.text('保存'));
      expect(view.layout.tiles.last.spec.source, OverviewCard.countermeasures);
    }
  });

  testWidgets(
      'long pressing landing gear adds a working status card without toggling',
      (tester) async {
    final calls = <String>[];
    final controls = SystemControls()
      ..connect({SystemControl.gear.command}, (s) async {
        calls.add(s);
        return TriggerGameActionStatus.TRIGGER_GAME_ACTION_STATUS_OK;
      })
      ..observe(sim.current.systems,
          player: 'test', ship: '350r', seat: 'seat', activity: Activity.pilot);
    addTearDown(controls.dispose);
    await view.saveLayout(DashboardLayout([]));
    await show(tester, controls: controls);
    await tester.longPress(find.text('起落架'));
    await tester.pumpAndSettle();
    await tap(tester, find.text('添加到总览'));
    expect(view.layout.tiles.single.spec.source, OverviewCard.status);
    expect(calls, isEmpty);
    await tap(tester, tab(DashboardTab.overview));
    await tester.tap(find.text('起落架'));
    await tester.pump();
    expect(calls, [SystemControl.gear.command]);
    controls.disconnect();
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
      'long press on live control adds card in place without sending, preview may cancel',
      (tester) async {
    final calls = <String>[];
    final controls = SystemControls()
      ..connect({QuickAction.power.command}, (s) async {
        calls.add(s);
        return TriggerGameActionStatus.TRIGGER_GAME_ACTION_STATUS_OK;
      })
      ..observe(sim.current.systems,
          player: 'test', ship: '350r', seat: 'seat', activity: Activity.pilot);
    addTearDown(controls.dispose);
    view.update(page: DashboardTab.systems);
    await show(tester, controls: controls);
    final power = find.byKey(const ValueKey(QuickAction.power));
    final count = view.layout.tiles.length;
    await tester.longPress(power);
    await tester.pumpAndSettle();
    expect(find.text('添加到总览'), findsOneWidget);
    expect(calls, isEmpty);
    await tap(tester, find.byTooltip('关闭'));
    expect(view.layout.tiles, hasLength(count));
    await tester.longPress(power);
    await tester.pumpAndSettle();
    await tap(tester, find.widgetWithText(ChoiceChip, '大'));
    await tap(tester, find.text('添加到总览'));
    expect(view.tab, DashboardTab.systems);
    expect(find.text('已添加到总览'), findsOneWidget);
    expect(view.layout.tiles.last.spec.source, OverviewCard.commands);
    expect(view.layout.tiles.last.size, TileSize.large);
    expect(calls, isEmpty);
    await tap(tester, power);
    expect(calls, [QuickAction.power.command]);
  });

  testWidgets(
      'secondary click copies performance settings, duplicate cards persist independently',
      (tester) async {
    await view.saveLayout(DashboardLayout([]));
    view.update(
        page: DashboardTab.performance,
        chart: PerformanceMetric.frame,
        performanceRange: 300);
    await show(tester, width: 1100);
    for (int i = 0; i < 2; i++) {
      await tester.tap(source(OverviewCard.performance),
          kind: PointerDeviceKind.mouse, buttons: kSecondaryMouseButton);
      await tester.pumpAndSettle();
      await tap(tester, find.text('添加到总览'));
      expect(view.tab, DashboardTab.performance);
    }
    await tap(tester, tab(DashboardTab.overview));
    await tap(tester, inCell(0, '延迟'));
    await tap(tester, inCell(0, '30秒'));
    await tap(tester, inCell(1, '1分钟'));
    expect(view.metric, PerformanceMetric.frame);
    expect(view.performanceSeconds, 300);
    final restored = DashboardView();
    addTearDown(restored.dispose);
    await restored.restore();
    expect(restored.layout.tiles.map((t) => t.seconds), [30, 60]);
    expect(restored.layout.tiles.map((t) => t.performanceMetric),
        [PerformanceMetric.ping, PerformanceMetric.frame]);
    expect(
        tester
            .widgetList<LineChart>(find.byType(LineChart))
            .map((c) => c.data.maxX),
        [30, 60]);
  });

  testWidgets(
      'jump additions allow both fixed and automatic, exit restores normal flight',
      (tester) async {
    await view.saveLayout(DashboardLayout([]));
    view.update(page: DashboardTab.flight, range: 300);
    for (var i = 0; i < 100 * FlightSimulation.hz; i++) {
      sim.advance();
    }
    await show(tester, width: 760, height: 900);
    for (final pair in [
      (OverviewCard.flightMain, '固定量子航行'),
      (OverviewCard.instruments, '固定跃迁速度')
    ]) {
      for (final fixed in [false, true]) {
        await tester.longPress(source(pair.$1));
        await tester.pumpAndSettle();
        expect(
            tester
                .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, '随飞行状态切换'))
                .selected,
            isTrue);
        if (fixed) await tap(tester, find.widgetWithText(ChoiceChip, pair.$2));
        await tap(tester, find.text('添加到总览'));
      }
    }
    expect(view.layout.tiles.map((t) => t.spec.source), [
      OverviewCard.flightMain,
      OverviewCard.travel,
      OverviewCard.instruments,
      OverviewCard.jumpSpeed
    ]);
    await tap(tester, tab(DashboardTab.overview));
    expect(find.text('量子航行'), findsNWidgets(2));
    expect(find.text('跃迁速度'), findsNWidgets(2));
    final rect = tester.getRect(cell(2));
    for (var i = 0; i < 20 * FlightSimulation.hz; i++) {
      sim.advance();
    }
    await show(tester, width: 760, height: 900);
    expect(inCell(0, '离地高度'), findsOneWidget);
    expect(inCell(1, '—'), findsOneWidget);
    expect(inCell(2, '峰值过载'), findsOneWidget);
    expect(inCell(3, '—'), findsOneWidget);
    expect(tester.getRect(cell(2)), rect);
    await tap(tester, inCell(0, '30秒'));
    expect(view.layout.tiles.first.seconds, 30);
    expect(view.seconds, 300);
  });

  testWidgets(
      'all original page sections expose one add gesture per complete card',
      (tester) async {
    final covered = <OverviewCard>{};
    for (final page
        in DashboardTab.values.where((t) => t != DashboardTab.overview)) {
      view.update(page: page);
      await show(tester, width: 400, height: 900);
      final expected = DashboardWidgetRegistry.entries
          .where((s) => s.source is OverviewCard && s.group.name == page.name);
      for (final spec in expected) {
        final card = spec.source as OverviewCard;
        if ([
          OverviewCard.faces,
          OverviewCard.boost,
          OverviewCard.assistGrid,
          OverviewCard.performanceSummary,
          OverviewCard.travel,
          OverviewCard.jumpSpeed
        ].contains(card)) {
          continue;
        }
        expect(source(card), findsOneWidget, reason: card.name);
        covered.add(card);
      }
    }
    expect(covered, hasLength(23));
  });
}
