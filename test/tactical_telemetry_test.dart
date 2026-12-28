import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:refuge_next/src/lan/flight_page.dart';
import 'package:refuge_next/src/lan/flight_telemetry.dart';
import 'package:refuge_next/src/lan/game_page.dart' show TelemetryGuide;
import 'package:refuge_next/src/lan/game_telemetry.dart';
import 'package:refuge_next/src/lan/sc/telemetry.pb.dart';
import 'package:refuge_next/src/lan/tactical_telemetry.dart';
import 'package:refuge_next/src/repo/game_item_translation.dart';
import 'package:scmdi/scmdi.dart';

void main() {
  const className = 'GATS_BallisticGatling_S3';
  const first = '${className}_990928911988';
  const second = '${className}_990928911982';
  const translated = '螳螂 GT-220 实弹加特林';
  final names = GameItemTranslationRepo();
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(names.load);

  test('weapon lookup prefers exact keys and only strips one instance suffix',
      () {
    // Both this numbered entry and the base class exist in the bundled table.
    const numbered = 'ARMA_Barrel_Comp_S1_02';
    expect(names.getWeaponName(numbered), '实准 枪口补偿器 1');
    expect(names.getWeaponName('${numbered}_123'), names.getSync(numbered));
    expect(names.getWeaponName(className), translated);
    expect(names.getWeaponName('${className}_SCItem_42'.toLowerCase()),
        translated);
    expect(names.getWeaponName(first), translated);
    expect(names.getSync(first), first);
    for (final raw in [
      '',
      'Unlisted_43',
      'CF-447 Rhino',
      '${className}_V2',
      '${first}_3'
    ]) {
      expect(names.getWeaponName(raw), raw);
    }
  });

  testWidgets('identical guns keep individual IDs, power and ready states',
      (tester) async {
    final message = TelemetryStreamResponse(
        weapons: WeaponsFrame(weapons: [
      WeaponState(
          name: first,
          isPowered: true,
          readyToFire: true,
          containedInPreset: true),
      WeaponState(name: second),
      WeaponState(name: 'Unlisted_43'),
      WeaponState(),
    ]));
    final history = FlightHistory();
    Future<void> render() => tester.pumpWidget(MaterialApp(
        home: FlightPage(live: GameFlight.decode(message)!, history: history)));
    await render();
    expect(find.text(translated), findsNWidgets(2));
    expect(find.byTooltip(first), findsOneWidget);
    expect(find.byTooltip(second), findsOneWidget);
    expect(find.text('Unlisted_43'), findsOneWidget);
    expect(find.text('未命名武器'), findsOneWidget);
    expect(find.text('就绪  1 / 4'), findsOneWidget);
    expect(find.text('已供电'), findsOneWidget);
    expect(find.text('未供电'), findsNWidgets(3));
    await tester.longPress(find.text(translated).first);
    await tester.pump();
    expect(find.text(first), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer();
    await mouse.moveTo(tester.getCenter(find.text(translated).last));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text(second), findsOneWidget);
    await mouse.removePointer();
    await tester.pumpAndSettle();
    message.weapons.weapons.first.name = 'GATS_BallisticGatling_S2_123';
    await render();
    expect(find.text('蝎子 GT-215 实弹加特林'), findsOneWidget);
    expect(find.text(translated), findsOneWidget);
    expect(find.byTooltip(first), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  test('weapon-only seat, pod totals, preset membership and independent lamps',
      () {
    final message = TelemetryStreamResponse(
      vehicle: VehicleFrame(
          state: VehicleState(
              annunciators: VehicleAnnunciator(
                  misl: 1,
                  hit: 5,
                  prox: 6,
                  wpn: 2,
                  radr: 3,
                  pwr: 4,
                  cool: 999))),
      actor: ActorFrame(state: ActorState(operatorMode: 5)),
      weapons: WeaponsFrame(presetName: ' Alpha ', weapons: [
        WeaponState(
            name: ' CF-447 ',
            isPowered: true,
            readyToFire: true,
            containedInPreset: true),
        WeaponState(name: 'CF-447')
      ], countermeasures: [
        Countermeasures(type: 1, amount: 25),
        Countermeasures(type: 1, amount: 24),
        Countermeasures(type: 2),
        Countermeasures(type: 99, amount: 20),
      ]),
    );
    final live = GameFlight.decode(
        TelemetryStreamResponse.fromBuffer(message.writeToBuffer()))!;
    expect(live.frame.speed, isNull);
    final tactical = live.frame.tactical;
    expect(tactical.mode, '导弹模式');
    expect(tactical.preset, 'Alpha');
    expect(tactical.decoys, 49);
    expect(tactical.noise, 0);
    expect(tactical.weapons!.first,
        (name: 'CF-447', powered: true, ready: true, selected: true));
    expect(tactical.weapons!.last,
        (name: 'CF-447', powered: false, ready: false, selected: false));
    for (final (key, value) in [
      (Indicator.missile, Signal.nominal),
      (Indicator.hit, Signal.major),
      (Indicator.proximity, Signal.major),
      (Indicator.radar, Signal.minor),
      (Indicator.power, Signal.minor),
      (Indicator.weapon, Signal.off),
      (Indicator.cooling, Signal.unknown),
      (Indicator.quantum, Signal.unknown)
    ]) {
      expect(tactical.signals[key], value);
    }
    message.clearWeapons();
    expect(GameFlight.decode(message), isNull);
    message.actor.state.operatorMode = 999;
    final empty = TacticalTelemetry.decode(message);
    expect(empty.mode, isNull);
    expect(empty.noise, isNull);
    expect(empty.decoys, isNull);
    expect(empty.weapons, isNull);
  });

  test('shield gaps break the curve and survive switching altitude references',
      () {
    final history = FlightHistory()
      ..add(0, 23, shield: 1)
      ..add(1000, 24, shield: 0)
      ..add(2000, 25, radarAltitude: 30)
      ..add(31000, 26, shield: .5);
    expect(history.shieldWindow(30), [(0.0, 0.0), (1.0, null), (30.0, .5)]);
    history.clear();
    expect(history.shieldWindow(30), isEmpty);
  });

  testWidgets(
      'tactical preview shares the clock and remembers flight chart range',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(393, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const MaterialApp(home: FlightPage()));
    await tester.tap(find.text('5分钟'));
    await tester.pump();
    await tester.tap(find.text('战术'));
    await tester.pump();
    expect(find.text('战术监测'), findsOneWidget);
    expect(find.text('未供电'), findsOneWidget);
    expect(find.text('未就绪'), findsOneWidget);
    expect(find.byTooltip('受击 · 警告'), findsOneWidget);
    expect(find.byIcon(Scmdi.projectileHitAlert), findsOneWidget);
    expect(find.byIcon(Scmdi.missileAlert), findsNothing);
    expect(tester.widget<LineChart>(find.byType(LineChart)).data.maxX, 30);
    await tester.pump(const Duration(seconds: 7));
    expect(find.text('导弹模式'), findsOneWidget);
    expect(find.byTooltip('导弹 · 警告'), findsOneWidget);
    expect(find.byIcon(Scmdi.missileAlert), findsOneWidget);
    expect(find.byIcon(Scmdi.projectileHitAlert), findsNothing);
    expect(find.text('49'), findsOneWidget);
    await tester.tap(find.text('飞行'));
    await tester.pump();
    expect(tester.widget<LineChart>(find.byType(LineChart)).data.maxX, 300);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('tactical cards scroll together when the stale hint limits space',
      (tester) async {
    addTearDown(tester.view.reset);
    tester.view.devicePixelRatio = 1;
    const insets = FakeViewPadding(top: 12, bottom: 24);
    tester.view.padding = insets;
    tester.view.viewPadding = insets;
    final live = GameFlight.decode(TelemetryStreamResponse(
        weapons: WeaponsFrame(
            settings: WeaponsSettings(),
            weapons: [WeaponState(name: first)])))!;
    final history = FlightHistory();
    Future<void> render(Size size, {bool stale = false}) async {
      tester.view.physicalSize = size;
      await tester.pumpWidget(MaterialApp(
          home: FlightPage(
              live: live,
              history: history,
              stale: stale,
              staleHint: TelemetryGuide.reminder)));
      expect(tester.takeException(), isNull);
    }

    final title = find.text('战术监测');
    final lamp = find.byTooltip('导弹 · 无读数');
    const landscape = Size(640, 320);
    await render(landscape, stale: true);
    expect(find.text(TelemetryGuide.reminder), findsOneWidget);
    expect(tester.getSize(lamp).height, 32);
    for (final label in ['诱饵弹', '舰载武器', '护盾变化', '武器设置', '放大武器界面']) {
      await tester.ensureVisible(find.text(label));
      await tester.pumpAndSettle();
      expect(find.text(label).hitTestable(), findsOneWidget);
    }
    expect(title.hitTestable(), findsNothing);

    await render(landscape);
    expect(tester.getSize(lamp).height, 32);
    await tester.ensureVisible(find.text('武器设置'));
    await tester.pumpAndSettle();
    expect(title.hitTestable(), findsOneWidget);
    expect(find.text('武器设置').hitTestable(), findsOneWidget);

    for (final size in const [
      Size(393, 800),
      Size(720, 800),
      Size(1280, 720)
    ]) {
      await render(size);
      expect(tester.getSize(lamp).height, 44);
      expect(title.hitTestable(), findsOneWidget);
    }
  });

  testWidgets(
      'narrow weapon station scrolls below lamps and updates on missing data',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 568));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final message = TelemetryStreamResponse(
      actor: ActorFrame(state: ActorState(operatorMode: 4)),
      weapons: WeaponsFrame(
          presetName: '长编组名称' * 8,
          countermeasures: [Countermeasures(type: 2)],
          weapons: List.generate(
              12,
              (i) => WeaponState(
                  name: 'Very long name ' * 6, containedInPreset: true))),
    );
    final history = FlightHistory();
    Future<void> render({bool stale = false}) => tester.pumpWidget(MaterialApp(
        home: FlightPage(
            live: GameFlight.decode(message)!,
            history: history,
            stale: stale)));
    await render();
    expect(find.text('炮塔模式'), findsOneWidget);
    expect(find.text('0'), findsOneWidget);
    expect(find.text('就绪  0 / 12'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.drag(
        find.byType(SingleChildScrollView), const Offset(0, -900));
    await tester.pumpAndSettle();
    expect(find.text('导弹').hitTestable(), findsOneWidget);
    expect(find.text('—').hitTestable(), findsWidgets);
    expect(find.text('暂无护盾读数'), findsNothing);
    message.clearWeapons();
    message.vehicle = VehicleFrame(
        state: VehicleState(
            flight: VehicleFlight(
                instruments: VehicleFlightInstruments(speed: 20))));
    await render(stale: true);
    expect(find.text('数据已过期'), findsOneWidget);
    expect(find.text('航速'), findsOneWidget);
    await tester.tap(find.text('战术'));
    await tester.pump();
    expect(find.text('战术监测'), findsNothing);
    message.vehicle.state.annunciators = VehicleAnnunciator(pwr: 1);
    await render();
    await tester.tap(find.text('战术'));
    await tester.pump();
    expect(find.text('暂无武器数据'), findsOneWidget);
    expect(find.text('0'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
