import 'dart:io';

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:refuge_next/src/lan/dashboard_view.dart';
import 'package:refuge_next/src/lan/flight_page.dart';
import 'package:refuge_next/src/lan/flight_telemetry.dart';
import 'package:refuge_next/src/lan/game_telemetry.dart';
import 'package:refuge_next/src/lan/lan_link.dart';
import 'package:refuge_next/src/lan/lan_page.dart';
import 'package:refuge_next/src/lan/performance_telemetry.dart';
import 'package:refuge_next/src/lan/personal_telemetry.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets(
      'mobile pause disposes the link, resume opens exactly one new link',
      (tester) async {
    // Stop startup at the storage boundary to avoid opening LAN sockets in a
    // widget test. The device page still owns a real link and lifecycle.
    FlutterSecureStorage.setMockInitialValues(
        {'${LanLink.storagePrefix}_phone': 'invalid'});
    await tester.pumpWidget(const MaterialApp(home: LanPage()));
    await tester.pump();
    LanLink active() => tester
        .widgetList<ListenableBuilder>(find.byType(ListenableBuilder))
        .map((e) => e.listenable)
        .whereType<LanLink>()
        .single;
    final initial = active();
    expect(initial.status, '互联启动失败');
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    expect(active(), same(initial));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    await tester.pump();
    final resumed = active();
    expect(resumed, isNot(same(initial)));
    expect(resumed.status, '互联启动失败');
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(active(), same(resumed));
    await tester.pumpWidget(const SizedBox.shrink());
  }, skip: Platform.isWindows);

  for (final brightness in Brightness.values) {
    testWidgets('dashboard navigation follows $brightness', (tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 640);
      tester.view.viewPadding = const FakeViewPadding(bottom: 20);
      addTearDown(tester.view.reset);
      final colors =
          ColorScheme.fromSeed(seedColor: Colors.teal, brightness: brightness);
      final view = DashboardView();
      var changes = 0;
      view.addListener(() => changes++);
      await tester.pumpWidget(MaterialApp(
          theme: ThemeData(useMaterial3: false, colorScheme: colors),
          home: FlightPage(
              view: view,
              person: const PersonalReading(activity: Activity.walking))));
      final bar = find.byKey(const ValueKey("dashboard-navigation"));
      final surface = tester.widget<Material>(bar).color!;
      if (brightness == Brightness.dark) {
        expect(surface.computeLuminance(), lessThan(.08));
      } else {
        expect(surface, Colors.white);
      }
      final centers = DashboardTab.values
          .map((tab) => tester.getCenter(find.byKey(ValueKey(tab))).dx)
          .toList();
      expect(centers, orderedEquals(centers.toList()..sort()));
      expect(centers[DashboardTab.overview.index], 160);
      expect(tester.widget<Icon>(find.byIcon(Icons.person_rounded)).color,
          colors.primary);
      expect(tester.getSize(bar).height, kBottomNavigationBarHeight + 20);
      expect(find.byIcon(Icons.person_rounded), findsOneWidget);
      final flight = find.descendant(
          of: find.byKey(const ValueKey(DashboardTab.flight)),
          matching: find.byType(Icon));
      final disabled = tester.widget<Icon>(flight).color!;
      final idle =
          tester.widget<Icon>(find.byIcon(Icons.monitor_heart_outlined)).color!;
      final overview = find.byKey(const ValueKey(DashboardTab.overview));
      final overviewBackground =
          find.descendant(of: overview, matching: find.byType(DecoratedBox));
      void expectIdleOverview() {
        expect(tester.widget<Icon>(find.byIcon(Icons.grid_view_outlined)).color,
            idle);
        expect(overviewBackground, findsNothing);
      }

      expectIdleOverview();
      double difference(Color icon) =>
          (Color.alphaBlend(icon, surface).computeLuminance() -
                  surface.computeLuminance())
              .abs();
      expect(difference(disabled), greaterThan(.12));
      expect(difference(disabled), lessThan(difference(idle)));
      await tester.tap(flight);
      await tester.pumpAndSettle();
      expect(view.tab, isNull);
      expect(changes, 0);
      await tester.tap(overview);
      await tester.pumpAndSettle();
      expect(view.tab, DashboardTab.overview);
      expect(tester.widget<Icon>(find.byIcon(Icons.grid_view_rounded)).color,
          colors.onPrimary);
      final decoration = tester
          .widget<DecoratedBox>(overviewBackground)
          .decoration as BoxDecoration;
      expect(decoration.color, colors.primary);
      await tester.tap(find.byKey(const ValueKey(DashboardTab.performance)));
      await tester.pumpAndSettle();
      expect(view.tab, DashboardTab.performance);
      expect(changes, 2);
      expectIdleOverview();
      expect(find.byIcon(Icons.monitor_heart_rounded), findsOneWidget);
      expect(find.byIcon(Icons.person_outlined), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      view.dispose();
    });
  }

  testWidgets(
      'dashboard and open event sheet follow theme without resetting the view',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
    final view = DashboardView()..update(page: DashboardTab.flight, range: 30);
    addTearDown(view.dispose);
    final mode = ValueNotifier(ThemeMode.light);
    addTearDown(mode.dispose);
    await tester.pumpWidget(ValueListenableBuilder<ThemeMode>(
      valueListenable: mode,
      builder: (_, value, home) => MaterialApp(
          themeMode: value,
          theme: ThemeData.light(useMaterial3: false),
          darkTheme: ThemeData.dark(useMaterial3: false),
          home: home),
      child: FlightPage(view: view),
    ));

    Future<void> render() async {
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump();
    }

    Color background() =>
        tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor!;
    LineChartData chart() =>
        tester.widget<LineChart>(find.byType(LineChart).first).data;
    Color text(String label) =>
        tester.widget<Text>(find.text(label).first).style!.color!;
    await render();
    final lightCurve = chart().lineBarsData.first.color;
    final lightGrid = chart().gridData.getDrawingHorizontalLine(0).color;
    expect(background().computeLuminance(), greaterThan(.8));
    mode.value = ThemeMode.dark;
    await render();
    expect(view.tab, DashboardTab.flight);
    expect(view.seconds, 30);
    expect(chart().maxX, 30);
    expect(chart().lineBarsData.first.color, isNot(lightCurve));
    expect(
        chart().gridData.getDrawingHorizontalLine(0).color, isNot(lightGrid));
    expect(text('船体').computeLuminance(), greaterThan(.65));
    for (final tab in DashboardTab.values) {
      view.update(page: tab);
      await render();
      expect(background().computeLuminance(), lessThan(.04));
      final panels = tester
          .widgetList<DecoratedBox>(find.byType(DecoratedBox))
          .map((box) => box.decoration)
          .whereType<BoxDecoration>()
          .map((box) => box.gradient)
          .whereType<LinearGradient>();
      expect(panels, isNotEmpty, reason: tab.name);
      for (final gradient in panels) {
        for (final color in gradient.colors) {
          expect(color.computeLuminance(), lessThan(.10), reason: tab.name);
        }
      }
    }
    view.update(page: DashboardTab.personal);
    await render();
    await tester.ensureVisible(find.text('最近事件'));
    await tester.pump();
    await tester.tap(find.text('最近事件'));
    await render();
    Color eventSurface() => tester
        .widget<ColoredBox>(find
            .ancestor(of: find.text('游戏事件'), matching: find.byType(ColoredBox))
            .first)
        .color;
    expect(eventSurface().computeLuminance(), lessThan(.1));
    expect(text('游戏事件').computeLuminance(), greaterThan(.65));
    mode.value = ThemeMode.light;
    await render();
    expect(eventSurface().computeLuminance(), greaterThan(.85));
    expect(text('游戏事件').computeLuminance(), lessThan(.1));
    expect(view.tab, DashboardTab.personal);
    expect(view.seconds, 30);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('portrait dashboard keeps its own tab, metric and chart ranges',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 780);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final view = DashboardView();
    final other = DashboardView();
    addTearDown(other.dispose);
    final simulation = FlightSimulation();
    await tester.pumpWidget(MaterialApp(
        home: FlightPage(
            view: view,
            live: GameFlight('Corsair', 'SCM', simulation.current),
            person: simulation.person,
            performance: simulation.performance,
            history: simulation.history)));
    await tester.pumpAndSettle();
    void expectNoConnectionButtons() {
      expect(find.text('断开'), findsNothing);
      expect(find.byIcon(Icons.link_off), findsNothing);
      expect(find.byTooltip('关闭双向跟随'), findsNothing);
      expect(find.byTooltip('开启双向跟随'), findsNothing);
    }

    for (final entry in const {
      '个人': DashboardTab.personal,
      '飞行': DashboardTab.flight,
      '战术': DashboardTab.tactical,
      '系统': DashboardTab.systems,
      '性能': DashboardTab.performance
    }.entries) {
      await tester.tap(find.text(entry.key).last);
      await tester.pumpAndSettle();
      expectNoConnectionButtons();
      expect(view.tab, entry.value);
      expect(tester.takeException(), isNull);
    }
    view.update(chart: PerformanceMetric.ping, performanceRange: 300);
    await tester.pumpAndSettle();
    view.update(page: DashboardTab.flight, range: 30);
    await tester.pumpAndSettle();
    other.update(page: DashboardTab.personal, range: 300, performanceRange: 30);
    await tester.pumpAndSettle();
    expect(view.tab, DashboardTab.flight);
    expect(view.seconds, 30);
    expect(view.metric, PerformanceMetric.ping);
    expect(view.performanceSeconds, 300);
    expect(other.tab, DashboardTab.personal);
    expect(other.seconds, 300);
    expect(other.performanceSeconds, 30);
    expect(other.metric, PerformanceMetric.fps);
    expectNoConnectionButtons();
    await tester.pumpWidget(const SizedBox.shrink());
    view.dispose();
  });
}
