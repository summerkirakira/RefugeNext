import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grpc/grpc.dart';
import 'package:refuge_next/src/lan/dashboard_layout.dart';
import 'package:refuge_next/src/lan/dashboard_view.dart';
import 'package:refuge_next/src/lan/flight_page.dart';
import 'package:refuge_next/src/lan/flight_telemetry.dart';
import 'package:refuge_next/src/lan/game_telemetry.dart';
import 'package:refuge_next/src/lan/sc/telemetry.pbgrpc.dart';
import 'package:scmdi/scmdi.dart';
import 'package:shared_preferences/shared_preferences.dart';

TelemetryStreamResponse snapshot(List<double> faces) => TelemetryStreamResponse(
      vehicle: VehicleFrame(
          state: VehicleState(
        className: 'DRAK_Corsair',
        masterMode: VehicleMasterModeState(mode: 2),
        shields: VehicleShields(level: .75, faces: faces),
        flight: VehicleFlight(
            instruments: VehicleFlightInstruments(
          speed: 123,
          hydrogenFuel: .5,
          altitude: 3.4028234e38,
          quantumFuel: 0,
        )),
      )),
    );

class FakeGame extends GameTelemetryServiceBase {
  @override
  Future<ListTriggerableActionsResponse> listTriggerableActions(
      ServiceCall call, ListTriggerableActionsRequest request) async {
    if (call.clientMetadata?['authorization'] != 'Bearer test pass') {
      throw GrpcError.unauthenticated();
    }
    return ListTriggerableActionsResponse(actions: [
      TriggerableAction(
          actionName: 'v_lights_on', category: 'lights_controller')
    ]);
  }

  @override
  Future<TriggerGameActionResponse> triggerGameAction(
      ServiceCall call, TriggerGameActionRequest request) async {
    if (call.clientMetadata?['authorization'] != 'Bearer test pass') {
      throw GrpcError.unauthenticated();
    }
    if (request.hasHoldMs() || request.actionName != 'v_lights_on') {
      throw GrpcError.invalidArgument();
    }
    return TriggerGameActionResponse(
        status: TriggerGameActionStatus.TRIGGER_GAME_ACTION_STATUS_OK);
  }

  @override
  Stream<TelemetryStreamResponse> telemetryStream(
      ServiceCall call, TelemetryStreamRequest request) async* {
    if (call.clientMetadata?['authorization'] != 'Bearer test pass') {
      throw GrpcError.unauthenticated('rejected client');
    }
    yield TelemetryStreamResponse();
    yield snapshot([.5, .25, 1, 0]);
    yield TelemetryStreamResponse();
  }
}

void main() {
  test('a failed socket owner check prevents even the authentication probe',
      () async {
    final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(server.close);
    final received = Completer<int>();
    server.listen((socket) async {
      final count = await socket.fold<int>(0, (n, data) => n + data.length);
      socket.destroy();
      received.complete(count);
    });
    final client =
        GameTelemetry(port: server.port, verify: (port) async => false);
    addTearDown(client.close);
    await expectLater(
        client.authenticate('test pass'), throwsA(isA<GrpcError>()));
    expect(await received.future.timeout(const Duration(seconds: 2)), 0);
  });

  test(
      'local gRPC stream authenticates and reports entering and leaving a vehicle',
      () async {
    final server = Server.create(services: [FakeGame()]);
    await server.serve(address: InternetAddress.loopbackIPv4, port: 0);
    addTearDown(server.shutdown);
    final client =
        GameTelemetry(port: server.port!, verify: (port) async => port > 0);
    addTearDown(client.close);
    await expectLater(
        client.authenticate('wrong'),
        throwsA(predicate<Object>(
            (e) => GameTelemetry.describe(e).contains('认证失败'))));
    expect(await client.authenticate('test pass'), {'v_lights_on'});
    expect(await client.trigger('test pass', 'v_lights_on'),
        TriggerGameActionStatus.TRIGGER_GAME_ACTION_STATUS_OK);
    final result =
        await client.watch('test pass').map(GameFlight.decode).toList();
    expect(result.length, 3);
    expect(result.first, isNull);
    expect(result.last, isNull);
    final flight = result[1]!;
    expect(flight.ship, 'DRAK_Corsair');
    expect(flight.mode, 'SCM');
    final frame = flight.frame;
    expect(frame.speed, 123);
    expect(frame.quantum, 0);
    expect(frame.hull, isNull);
    expect(frame.gForce, isNull);
    expect(frame.altitude, isNull);
    expect(frame.shieldTotal, .75);
    expect(frame.shields!.front, .5);
    expect(frame.shields!.rear, .25);
    expect(frame.shields!.left, 1);
    expect(frame.shields!.right, 0);
  });

  test(
      'SDK flight readings survive binary encoding and missing radar is not zero',
      () {
    final msg = snapshot([1]);
    final flight = msg.vehicle.state.flight;
    final data = flight.instruments;
    GameFlight decode() => GameFlight.decode(
        TelemetryStreamResponse.fromBuffer(msg.writeToBuffer()))!;
    expect(decode().frame.radarAltitude, isNull);
    for (final invalid in [-1.0, double.nan, double.infinity, 3.4028234e38]) {
      data.radarAltitude = invalid;
      expect(decode().frame.radarAltitude, isNull);
    }
    flight.state = VehicleFlightState(gear: 3, vtol: 4);
    flight.settings = VehicleFlightSettings(
      ifcsCoupled: Availability(enabled: true, active: true),
      ifcsCruiseMode: Availability(enabled: true, active: false),
    );
    data
      ..radarAltitude = 245
      ..altitude = 3420
      ..verticalSpeedIndicator = -8.2
      ..atmosphericDensity = .00435
      ..gMeter = Gauge(current: 1.2, max: 7.5)
      ..boost = VehicleThrusterBoost(
          engaged: true, output: .42, reserves: .82, critical: true);
    final frame = decode().frame;
    expect(frame.gear, Deployment.deployed);
    expect(frame.vtol, Deployment.retracting);
    expect(frame.coupled, isTrue);
    expect(frame.cruise, isFalse);
    expect(frame.radarAltitude, 245);
    expect(frame.altitude, 3420);
    expect(frame.verticalSpeed, closeTo(-8.2, .001));
    expect(frame.density, closeTo(.00435, .00001));
    expect(frame.peakG, 7.5);
    expect(frame.boost!.reserves, closeTo(.82, .001));
    expect(frame.boost!.output, closeTo(.42, .001));
    expect(frame.boost!.engaged, isTrue);
    expect(frame.boost!.critical, isTrue);
    expect(frame.boost!.phase, BoostPhase.locked);
    data.clearRadarAltitude();
    flight.state.isLanded = true;
    expect(decode().frame.radarAltitude, 0);
  });

  test(
      'boost decoding distinguishes an omitted message, zero and invalid ratios',
      () {
    final msg = snapshot([1]);
    final data = msg.vehicle.state.flight.instruments;
    BoostReading? decode() => GameFlight.decode(
            TelemetryStreamResponse.fromBuffer(msg.writeToBuffer()))!
        .frame
        .boost;
    expect(decode(), isNull);
    data.boost = VehicleThrusterBoost();
    expect(decode()!.displayedRatio, 0);
    expect(decode()!.phase, BoostPhase.recovering);
    for (final invalid in [-.1, 1.1, double.nan, double.infinity]) {
      data.boost = VehicleThrusterBoost(output: invalid, reserves: 1);
      expect(decode(), isNull);
      data.boost = VehicleThrusterBoost(output: 1, reserves: invalid);
      expect(decode(), isNull);
    }
  });

  test('boost thresholds use raw ratios and prioritize the game lock', () {
    BoostReading read(double output, double reserves,
            {bool engaged = false, bool critical = false}) =>
        BoostReading(
            engaged: engaged,
            output: output,
            reserves: reserves,
            critical: critical);
    expect(read(.01, .995).phase, BoostPhase.ready);
    expect(read(.01, .9949).phase, BoostPhase.recovering);
    expect(read(.75, .995).phase, BoostPhase.ready);
    expect(read(.75, .58, critical: true).phase, BoostPhase.locked);
    expect(read(0, 1, engaged: true).phase, BoostPhase.spooling);
    expect(read(.9799, .8, engaged: true).displayedRatio, .9799);
    expect(read(.98, .8, engaged: true).phase, BoostPhase.active);
    expect(read(.98, .8, engaged: true).displayedRatio, .8);
    expect(read(1, .01, engaged: true).phase, BoostPhase.active);
    expect(read(.3, .05, engaged: true, critical: true).displayedRatio, .05);
    expect(read(0, .36, critical: true).phase, BoostPhase.locked);
    expect(read(0, .36).phase, BoostPhase.recovering);
  });

  testWidgets('boost changes value source and stops flashing on stale data',
      (tester) async {
    final msg = snapshot([.75]);
    final history = FlightHistory()..add(0, 123);
    Future<void> show(VehicleThrusterBoost? reading,
        {bool stale = false}) async {
      final data = msg.vehicle.state.flight.instruments;
      data.clearBoost();
      if (reading != null) data.boost = reading;
      await tester.pumpWidget(MaterialApp(
          home: FlightPage(
              live: GameFlight.decode(msg), history: history, stale: stale)));
    }

    Color iconColor() => tester
        .widget<Icon>(find.descendant(
            of: find.byTooltip('推力输出 0% · 剩余储量 12%'),
            matching: find.byType(Icon)))
        .color!;
    await show(null);
    expect(find.byTooltip('暂无加力数据'), findsNothing);
    expect(find.text('加力余量'), findsOneWidget);
    await show(VehicleThrusterBoost(engaged: true, output: .42, reserves: .84));
    expect(find.text('加力启动'), findsOneWidget);
    expect(find.text('42%'), findsOneWidget);
    expect(find.byTooltip('推力输出 42% · 剩余储量 84%'), findsOneWidget);
    await show(VehicleThrusterBoost(engaged: true, output: 1, reserves: .84));
    expect(find.text('加力中'), findsOneWidget);
    expect(find.text('84%'), findsOneWidget);
    // The 600i still reports thrust for several frames after release.
    for (final output in [1.0, .75, .18, 0.0]) {
      await show(
          VehicleThrusterBoost(engaged: false, output: output, reserves: .58));
      expect(find.text('恢复中'), findsOneWidget);
      expect(find.text('58%'), findsOneWidget);
      expect(find.text('加力启动'), findsNothing);
    }
    await show(VehicleThrusterBoost(engaged: true, output: .18, reserves: .58));
    expect(find.text('加力启动'), findsOneWidget);
    expect(find.text('18%'), findsOneWidget);
    final locked = VehicleThrusterBoost(critical: true, reserves: .12);
    await show(locked);
    expect(find.text('加力锁定'), findsOneWidget);
    expect(find.text('12%'), findsOneWidget);
    await tester.pump();
    final red = iconColor();
    expect(red, const Color(0xffd53434));
    await tester.pump(const Duration(milliseconds: 550));
    expect(iconColor().a, lessThan(red.a));
    await show(locked, stale: true);
    await tester.pump(const Duration(milliseconds: 550));
    expect(iconColor(), red);
    await show(VehicleThrusterBoost(reserves: .12));
    expect(find.text('恢复中'), findsOneWidget);
    await tester.pump();
    final green = iconColor();
    await tester.pump(const Duration(milliseconds: 900));
    expect(iconColor().a, lessThan(green.a));
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
      'reduced motion keeps the lock steady and long press shows both readings',
      (tester) async {
    final msg = snapshot([.75]);
    msg.vehicle.state.flight.instruments.boost =
        VehicleThrusterBoost(output: .18, reserves: .07, critical: true);
    final history = FlightHistory()..add(0, 123);
    await tester.pumpWidget(MaterialApp(
        home: MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child:
                FlightPage(live: GameFlight.decode(msg), history: history))));
    const details = '推力输出 18% · 剩余储量 7%';
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 550));
    final icon = tester.widget<Icon>(find.descendant(
        of: find.byTooltip(details), matching: find.byType(Icon)));
    expect(icon.color, const Color(0xffd53434));
    await tester.longPress(find.text('加力锁定'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text(details, findRichText: true), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  test('same 6000 m cutoff in both directions, radar takes priority', () {
    final history = FlightHistory()
      ..add(0, 80, radarAltitude: 6000.1, altitude: 1500);
    expect(history.metric, FlightMetric.speed);
    history.add(1000, 75, radarAltitude: 6000, altitude: 8200);
    expect(history.metric, FlightMetric.radarAltitude);
    expect(history.window(30), [(29.0, 6000.1), (30.0, 6000.0)]);
    history.add(2000, 85, radarAltitude: 5999.9);
    history.add(3000, 90, radarAltitude: 6000);
    expect(history.metric, FlightMetric.radarAltitude);
    history.add(4000, 95, radarAltitude: 6000.1);
    expect(history.metric, FlightMetric.speed);
    expect(history.window(30).first, (26.0, 80.0));
    history.add(5000, 97, altitude: 6000);
    expect(history.metric, FlightMetric.altitude);
    history.add(6000, 100, altitude: 6001);
    expect(history.metric, FlightMetric.speed);
    history.add(7000, 100);
    expect(history.metric, FlightMetric.speed);
    history.clear();
    expect(history.window(30), isEmpty);
  });

  testWidgets(
      'switches preserve selected range and separate radar and sea-level traces',
      (tester) async {
    final msg = snapshot([.9, 1, .8, 1]);
    final data = msg.vehicle.state.flight.instruments;
    final history = FlightHistory();
    Future<LineChartData> show(int ms, double? radar, double? altitude) async {
      data
        ..clearRadarAltitude()
        ..clearAltitude();
      if (radar != null) data.radarAltitude = radar;
      if (altitude != null) data.altitude = altitude;
      final live = GameFlight.decode(msg)!;
      history.add(ms, live.frame.speed,
          radarAltitude: live.frame.radarAltitude,
          altitude: live.frame.altitude);
      await tester.pumpWidget(
          MaterialApp(home: FlightPage(live: live, history: history)));
      return tester.widget<LineChart>(find.byType(LineChart)).data;
    }

    data.atmosphericDensity = 1.2;
    await show(0, 6200, 7200);
    expect(find.text('6,200 m'), findsOneWidget);
    await tester.tap(find.text('5分钟'));
    await tester.pump();
    final low = await show(1000, 6000, 7000);
    expect(low.maxX, 300);
    expect(find.text('离地高度'), findsOneWidget);
    expect(low.lineBarsData.single.spots.last.y, 6000);
    final fallback = await show(2000, null, 5900);
    expect(find.text('海拔高度'), findsOneWidget);
    expect(
        fallback.lineBarsData.single.spots.map((s) => s.y), [7200, 7000, 5900]);
    final radar = await show(3000, 5000, 5900);
    expect(radar.lineBarsData.single.spots, [
      const FlSpot(297, 6200),
      const FlSpot(298, 6000),
      FlSpot.nullSpot,
      const FlSpot(300, 5000)
    ]);
    expect(radar.maxY.isFinite, isTrue);
    final negative = await show(4000, null, -40);
    expect(negative.minY, lessThanOrEqualTo(-40));
    final lost = await show(5000, null, null);
    expect(lost.maxX, 300);
    expect(lost.lineBarsData.single.spots.last.y, 123);
    expect(find.text('高度'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'near ground uses radar instead of sea-level altitude and retains speed',
      (tester) async {
    final msg = snapshot([.9, 1, .8, 1]);
    msg.vehicle.state.flight.instruments
      ..altitude = 3200
      ..radarAltitude = 245
      ..verticalSpeedIndicator = -8.2
      ..atmosphericDensity = .0043;
    final history = FlightHistory()..add(0, 123, radarAltitude: 245);
    await tester.pumpWidget(MaterialApp(
        home: FlightPage(live: GameFlight.decode(msg), history: history)));
    expect(find.text('离地高度'), findsOneWidget);
    expect(find.text('245 m', findRichText: true), findsOneWidget);
    expect(find.text('123 m/s'), findsOneWidget);
    expect(find.text('-8.2 m/s'), findsOneWidget);
    expect(find.text('0.0043 kg/m³'), findsOneWidget);
    expect(
        tester
            .widget<LineChart>(find.byType(LineChart))
            .data
            .lineBarsData
            .single
            .spots
            .single
            .y,
        245);
  });

  test('rejects empty, non-ASCII, oversized and multiline credentials', () {
    for (final value in ['', ' ', 'a\nb', 'x' * 129, '中文']) {
      expect(GameTelemetry.validSecret(value), isFalse);
    }
    expect(GameTelemetry.validSecret('x' * 128), isTrue);
  });

  test('flight history timestamps expire without simulated samples', () {
    final history = FlightHistory()
      ..add(0, 1)
      ..add(299000, 2)
      ..add(301000, 3);
    expect(history.window(300), [(298.0, 2.0), (300.0, 3.0)]);
    expect(history.window(30), [(28.0, 2.0), (30.0, 3.0)]);
    history.clear();
    expect(history.window(30), isEmpty);
  });

  Finder shieldShip() => find.descendant(
      of: find.byKey(const ValueKey('source.instruments')),
      matching: find.byIcon(Scmdi.ship));

  testWidgets('small shield icons follow the reported face count',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    addTearDown(() => SharedPreferences.setMockInitialValues({}));
    final view = DashboardView();
    addTearDown(view.dispose);
    await view.restore();
    const cards = [OverviewCard.power, OverviewCard.resources, Reading.shield];
    view.layout = DashboardLayout([
      for (final (id, card) in cards.indexed)
        DashboardTile(id, DashboardWidgetRegistry.bySource[card]!),
    ]);
    view.update(page: DashboardTab.overview);
    final history = FlightHistory();
    for (final (faces, icon) in <(List<double>, IconData)>[
      ([1, 1, 1, 1], Scmdi.shields),
      ([0], Scmdi.shieldBubble),
      ([.5, .25], Scmdi.shields),
      ([.75], Scmdi.shieldBubble),
      ([], Scmdi.shields),
    ]) {
      final message = snapshot(faces)
        ..vehicle.state.power = VehiclePowerState(shieldGenerators: true);
      await tester.pumpWidget(MaterialApp(
          home: FlightPage(
              view: view, live: GameFlight.decode(message), history: history)));
      for (final (id, card) in cards.indexed) {
        expect(
            find.descendant(
                of: find.byKey(ValueKey(id)), matching: find.byIcon(icon)),
            findsOneWidget,
            reason: '$card with ${faces.length} faces');
      }
    }
  });

  testWidgets('single shield ring tracks the face, falling back to the total',
      (tester) async {
    final history = FlightHistory()..add(0, 123);
    final ship = shieldShip();
    final ring =
        find.ancestor(of: ship, matching: find.byType(CustomPaint)).first;
    Finder shieldText(String value) => find.descendant(
        of: find.byKey(const ValueKey('source.instruments')),
        matching: find.text(value));
    Future<void> render(TelemetryStreamResponse message) =>
        tester.pumpWidget(MaterialApp(
            home: FlightPage(
                live: GameFlight.decode(message)!, history: history)));
    for (final level in [1.0, .5, .25, 0.0]) {
      await render(snapshot([level]));
      final label = shieldText('${(level * 100).round()}%');
      expect(tester.getTopLeft(label).dy,
          greaterThan(tester.getBottomLeft(ring).dy));
      expect(tester.getCenter(ship),
          offsetMoreOrLessEquals(tester.getCenter(ring)));
      final pattern = paints
        ..circle(strokeWidth: 8, style: PaintingStyle.stroke);
      if (level > 0 && level < 1) {
        pattern.arc(
            startAngle: -math.pi / 2 - math.pi * level,
            sweepAngle: 2 * math.pi * level,
            strokeCap: StrokeCap.round);
      }
      expect(tester.renderObject(ring), pattern);
    }
    await render(snapshot([]));
    expect(shieldText('75%'), findsOneWidget);
    expect(tester.renderObject(ring), paints..arc(sweepAngle: 1.5 * math.pi));
    await render(snapshot([])..vehicle.state.clearShields());
    expect(ship, findsNothing);
  });

  testWidgets(
      'real instruments use actual shield layout and show missing readings',
      (tester) async {
    final history = FlightHistory()..add(0, 123);
    for (final entry in <String, List<double>>{
      '100%': [1],
      '后  25%': [.5, .25],
      '前 100%': [1, 1, 1, 1],
    }.entries) {
      final flight = GameFlight.decode(snapshot(entry.value))!;
      await tester.pumpWidget(
          MaterialApp(home: FlightPage(live: flight, history: history)));
      expect(find.text('实时'), findsOneWidget);
      expect(find.text('模拟中'), findsNothing);
      expect(find.text(entry.key), findsOneWidget);
      expect(shieldShip(),
          entry.value.length == 2 ? findsNothing : findsOneWidget);
      expect(find.textContaining(RegExp('护盾监控|护盾正常|护盾受损|护盾告急')), findsNothing);
      expect(find.text('75%'), findsOneWidget);
      expect(find.text('—'), findsNWidgets(7));
      final data = tester.widget<LineChart>(find.byType(LineChart)).data;
      expect(data.lineBarsData.single.spots, [const FlSpot(60, 123)]);
    }
  });
}
