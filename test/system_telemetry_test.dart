import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_vector_icons/flutter_vector_icons.dart'
    show MaterialCommunityIcons;
import 'package:refuge_next/src/lan/flight_page.dart';
import 'package:refuge_next/src/lan/flight_telemetry.dart';
import 'package:refuge_next/src/lan/game_telemetry.dart';
import 'package:refuge_next/src/lan/personal_telemetry.dart';
import 'package:refuge_next/src/lan/sc/telemetry.pb.dart';
import 'package:scmdi/scmdi.dart';

// Serialized with the unmodified sc-5.0.4 Python bindings, independently of
// Refuge's reduced Dart schema. This vehicle has no instruments or weapons.
TelemetryStreamResponse systemsFrame() =>
    TelemetryStreamResponse.fromBuffer(base64Decode(
        'GmQSYgoHQ29yc2FpcigBMgQIARACQkUKBhABGAIgBBI7CgQIARABEgIIARoAIgQIARAB'
        'KgIIAToAQgQIARABSgIIAVIAWgQIARABaAFwAXgBggECCAGIAQGSAQBKCAgBIAE4AUgB'));

void main() {
  test('StarDeck AllPowerOn requires every power group', () {
    final power = VehiclePowerState(
        powerplants: true,
        engines: true,
        weapons: true,
        coolers: true,
        lifeSupport: true,
        gravityGenerators: true,
        sensors: true,
        shieldGenerators: true,
        shieldEmitters: true);
    bool? read() => SystemTelemetry.decode(VehicleState(
            power: VehiclePowerState.fromBuffer(power.writeToBuffer())))!
        .allPowerOn;
    expect(read(), isTrue);
    for (var field = 1; field <= 9; field++) {
      power.clearField(field);
      expect(read(), isFalse, reason: 'power field $field is off');
      power.setField(field, true);
    }
    expect(read(), isTrue);
  });

  test('SDK wire frame decodes nine independent switches and all 19 assists',
      () {
    final frame = GameFlight.decode(systemsFrame())!.frame;
    final systems = frame.systems!;
    expect(frame.speed, isNull);
    expect(systems.power.length, 9);
    expect(
        systems.power.entries.where((p) => p.value).map((p) => p.key),
        unorderedEquals([
          PowerGroup.reactor,
          PowerGroup.coolers,
          PowerGroup.sensors,
          PowerGroup.shieldEmitters
        ]));
    expect(systems.lights, isTrue);
    expect(systems.doorsOpen, isTrue);
    expect(systems.locked, isTrue);
    expect(frame.gear, Deployment.retracted);
    expect(frame.vtol, Deployment.deploying);
    expect(systems.transformation, Deployment.retracting);
    expect(frame.coupled, isTrue);
    expect(frame.cruise, isFalse);
    expect(systems.assists, {
      Assist.coupled: SwitchState.on,
      Assist.aim: SwitchState.standby,
      Assist.gravity: SwitchState.off,
      Assist.gSafe: SwitchState.on,
      Assist.cruise: SwitchState.standby,
      Assist.speed: SwitchState.off,
      Assist.proximity: SwitchState.on,
      Assist.landing: SwitchState.standby,
      Assist.stability: SwitchState.off,
      Assist.core: SwitchState.on,
      Assist.wind: SwitchState.standby,
      Assist.attitude: SwitchState.off,
      Assist.course: SwitchState.on,
      Assist.nightVision: SwitchState.off,
      Assist.brakeBoost: SwitchState.off,
      Assist.boostOverride: SwitchState.on,
      Assist.scmHud: SwitchState.off,
      Assist.navHud: SwitchState.on,
      Assist.labels: SwitchState.on,
    });
  });

  test('absent readings, settings and actual engagement remain distinct', () {
    final state = VehicleState(
        doors: VehicleDoorState(),
        flight: VehicleFlight(state: VehicleFlightState(transformation: 42)));
    SystemTelemetry read() =>
        SystemTelemetry.decode(VehicleState.fromBuffer(state.writeToBuffer()))!;
    final unknown = read();
    expect(unknown.power, isEmpty);
    expect(unknown.allPowerOn, isNull);
    expect(unknown.assists, isEmpty);
    expect(unknown.doorsOpen, isNull);
    expect(unknown.locked, isNull);
    expect(unknown.transformation, isNull);
    state.power = VehiclePowerState();
    state.flight.settings = VehicleFlightSettings(
        ifcsCruiseMode: Availability(enabled: true),
        ifcsCoupled: Availability(enabled: false, active: true));
    state.doors = VehicleDoorState(
        openState: VehicleDoorState_DoorOpenState.DOOR_OPEN_STATE_CLOSED,
        lockState: VehicleDoorState_DoorLockState.DOOR_LOCK_STATE_UNLOCKED);
    final off = read();
    expect(off.allPowerOn, isFalse);
    expect(off.power.length, 9);
    expect(off.power.values, everyElement(false));
    expect(off.doorsOpen, isFalse);
    expect(off.locked, isFalse);
    expect(off.assists[Assist.coupled], SwitchState.activeOnly);
    expect(off.assists[Assist.cruise], SwitchState.standby);
    expect(off.assists[Assist.aim], isNull);
  });

  testWidgets(
      'systems-only stream opens automatically, refreshes and dims on stale',
      (tester) async {
    final msg = systemsFrame();
    final history = FlightHistory();
    Future<void> render({bool stale = false}) => tester.pumpWidget(MaterialApp(
        home: FlightPage(
            live: GameFlight.decode(msg), history: history, stale: stale)));
    await render();
    expect(find.text('系统供电'), findsOneWidget);
    expect(find.text('4 / 9 已供电'), findsOneWidget);
    expect(find.text('已供电'), findsNWidgets(4));
    expect(find.text('已打开'), findsOneWidget);
    expect(find.text('已锁定'), findsOneWidget);
    expect(find.text('收起中'), findsOneWidget);
    expect(find.text('展开中'), findsOneWidget);
    msg.vehicle.state.power.weapons = true;
    await render(stale: true);
    expect(find.text('5 / 9 已供电'), findsOneWidget);
    expect(find.text('数据已过期'), findsOneWidget);
    msg.vehicle.state.clearPower();
    msg.vehicle.state.flight.clearSettings();
    await render();
    expect(find.text('暂无数据'), findsNWidgets(2));
    expect(find.text('已供电'), findsNothing);
  });

  testWidgets(
      'manual systems selection survives new frames and resets on leaving the ship',
      (tester) async {
    final msg = systemsFrame();
    msg.vehicle.state.flight.instruments = VehicleFlightInstruments(speed: 10);
    final history = FlightHistory()..add(0, 10);
    Future<void> render(bool pilot) => tester.pumpWidget(MaterialApp(
        home: FlightPage(
            live: pilot ? GameFlight.decode(msg) : null,
            history: history,
            person: PersonalReading(
                activity: pilot ? Activity.pilot : Activity.walking))));
    await render(true);
    expect(find.text('航速'), findsOneWidget);
    await tester.tap(find.text('系统'));
    await tester.pump();
    await render(true);
    expect(find.text('系统供电'), findsOneWidget);
    await render(false);
    await tester.tap(find.text('系统'));
    await tester.pump();
    expect(find.text('心率'), findsOneWidget);
    expect(find.text('系统供电'), findsNothing);
  });

  testWidgets('hull icons track door, light, gear and VTOL states',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(home: FlightPage()));
    await tester.tap(find.text('系统'));
    await tester.pump();
    for (final (label, before, after) in [
      (
        '全船舱门',
        MaterialCommunityIcons.door_sliding,
        MaterialCommunityIcons.door_sliding_open
      ),
      ('外灯', Scmdi.lightsOff, Scmdi.lights),
      ('起落架', Scmdi.landingGearUp, Scmdi.landingGearDown),
      ('VTOL', Scmdi.vtolOff, Scmdi.vtol),
    ]) {
      expect(find.byIcon(before), findsOneWidget);
      await tester.tap(find.text(label));
      await tester.pump();
      expect(find.byIcon(after), findsOneWidget);
      expect(find.byIcon(before), findsNothing);
    }
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
      'offline systems fit portrait windows and reveal advanced settings',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    for (final size in [
      const Size(320, 568),
      const Size(393, 800),
      const Size(500, 900)
    ]) {
      tester.view.physicalSize = size;
      await tester.pumpWidget(const MaterialApp(home: FlightPage()));
      await tester.tap(find.text('系统'));
      await tester.pump();
      for (final g in PowerGroup.values) {
        expect(find.text(g.label), findsOneWidget);
      }
      expect(find.text('模拟中'), findsOneWidget);
      expect(find.text('目标与航点标签'), findsNothing);
      final extra = find.text('加力与抬头显示');
      await tester.ensureVisible(extra);
      await tester.pump();
      await tester.tap(extra);
      await tester.pump();
      await tester.pump(); // Start the scroll animation scheduled after layout.
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text('目标与航点标签').hitTestable(), findsOneWidget);
      await tester.tap(extra);
      await tester.pump();
      expect(find.text('目标与航点标签'), findsNothing);
      await tester.tap(find.text('飞行'));
      await tester.pump();
      expect(find.text('系统供电'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });
}
