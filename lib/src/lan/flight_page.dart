import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show PointerDeviceKind, DisplayFeatureType;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart'
    show SliverGridGeometry, SliverGridLayout, SliverConstraints;
import 'package:flutter/services.dart';
import 'package:flutter_vector_icons/flutter_vector_icons.dart';
import 'package:scmdi/scmdi.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:intl/intl.dart' show NumberFormat;

import '../repo/game_item_translation.dart';
import 'dashboard_layout.dart';
import 'dashboard_view.dart';
import 'flight_telemetry.dart';
import 'game_telemetry.dart';
import 'game_timeline.dart';
import 'system_controls.dart';
import 'personal_telemetry.dart';
import 'performance_telemetry.dart';
import 'quantum_travel.dart';
import 'tactical_telemetry.dart';

part 'overview_panel.dart';
part 'overview_chart.dart';
part 'overview_editor.dart';
part 'overview_source.dart';
part 'overview_library.dart';
part 'overview_grid.dart';
part 'tactical_panel.dart';
part 'system_panel.dart';
part 'performance_panel.dart';
part 'command_panel.dart';
part 'personal_panel.dart';
part 'event_timeline_panel.dart';
part 'dashboard_palette.dart';

void openFlightPage(BuildContext context) {
  Navigator.of(context)
      .push(MaterialPageRoute(builder: (_) => const FlightPage()));
}

typedef _Tab = DashboardTab;

class FlightPage extends StatefulWidget {
  const FlightPage(
      {super.key,
      this.view,
      this.live,
      this.history,
      this.performance,
      this.person,
      this.timeline,
      this.controls,
      this.onManageConnection,
      this.staleHint,
      this.reconnecting = false,
      this.stale = false})
      : assert(!reconnecting || stale),
        assert(live == null || history != null);
  final DashboardView? view;
  final VoidCallback? onManageConnection;
  final String? staleHint;
  final PerformanceHistory? performance;
  final GameTimeline? timeline;
  final SystemControls? controls;
  final PersonalReading? person;
  bool get preview => live == null && person == null && performance == null;

  bool _available(_Tab tab) {
    if (preview) return true;
    final frame = live?.frame;
    return switch (tab) {
      _Tab.overview || _Tab.performance => true,
      _Tab.personal => person != null,
      _Tab.systems => frame?.systems != null,
      _Tab.flight => frame?.speed != null || frame?.travel != null,
      _Tab.tactical => frame?.tactical.turretNightVision != null ||
          frame?.tactical.weapons != null ||
          (frame?.tactical.signals.isNotEmpty ?? false),
    };
  }

  _Tab get _preferred {
    if (preview) return _Tab.flight;
    final target = switch (person?.activity) {
      Activity.gunner => _Tab.tactical,
      Activity.pilot => _Tab.flight,
      Activity.walking ||
      Activity.eva ||
      Activity.crew ||
      Activity.seated =>
        _Tab.personal,
      _ => _available(_Tab.flight) ? _Tab.flight : _Tab.tactical,
    };
    return _available(target)
        ? target
        : _Tab.values.firstWhere((t) => t != _Tab.overview && _available(t));
  }

  final GameFlight? live;
  final bool stale;
  final bool reconnecting;
  final FlightHistory? history;

  @override
  State<FlightPage> createState() => _FlightPageState();
}

class _FlightPageState extends State<FlightPage> with WidgetsBindingObserver {
  late final _simulation = FlightSimulation();
  GameTimeline? _demoTimeline;
  Timer? _timer;
  late final _view = widget.view ?? DashboardView();
  int get _seconds => _view.seconds;
  int get _performanceSeconds => _view.performanceSeconds;
  PerformanceMetric get _metric => _view.metric;
  void _redraw() => setState(() {});
  SystemControls? get _controls =>
      widget.preview || widget.stale ? null : widget.controls;
  void Function(SystemControl, bool)? get _simulate => widget.preview
      ? (c, value) => setState(() => _simulation.setControl(c, value))
      : null;
  _Tab? get _manual => _view.tab;

  @override
  void didUpdateWidget(FlightPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.person?.activity != widget.person?.activity ||
        (_manual != null && !widget._available(_manual!))) {
      _view.resetForSeat();
    }
  }

  @override
  void initState() {
    super.initState();
    _view.addListener(_redraw);
    unawaited(_view.restore());
    if (!widget.preview) return;
    _demoTimeline = GameTimeline.preview();
    WidgetsBinding.instance.addObserver(this);
    didChangeAppLifecycleState(
        WidgetsBinding.instance.lifecycleState ?? AppLifecycleState.resumed);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _timer?.cancel();
    if (state != AppLifecycleState.resumed) return;
    _timer = Timer.periodic(
      const Duration(milliseconds: 1000 ~/ FlightSimulation.hz),
      (timer) {
        _simulation.advance();
        if (timer.tick.isEven) setState(() {});
      },
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    _view.removeListener(_redraw);
    if (widget.view == null) _view.dispose();
    _demoTimeline?.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = _DashboardPalette.of(context);
    final tab = _manual != null && widget._available(_manual!)
        ? _manual!
        : widget._preferred;
    final frame = widget.preview ? _simulation.current : widget.live?.frame;
    final history = widget.preview ? _simulation.history : widget.history;
    final person = widget.preview ? _simulation.person : widget.person;
    final monitor =
        widget.preview ? _simulation.performance : widget.performance;
    final panel = switch (tab) {
      _Tab.overview => _OverviewPanel(
          view: _view,
          readings: _OverviewReadings(
              view: _view,
              frame: frame,
              history: history,
              person: person,
              performance: monitor,
              timeline: widget.preview ? _demoTimeline : widget.timeline,
              controls: _controls,
              stale: widget.stale),
          status: _connectionStatus(palette),
          reconnecting: widget.reconnecting),
      _Tab.performance => _PerformancePanel(
          monitor,
          _metric,
          _performanceSeconds,
          (metric) => _view.update(chart: metric),
          (seconds) => _view.update(performanceRange: seconds)),
      _Tab.flight => null,
      _Tab.personal => _PersonalPanel(palette, person!,
          widget.preview ? _demoTimeline : widget.timeline, monitor),
      _Tab.tactical => _TacticalPanel(palette, frame!, history!, _controls),
      _Tab.systems =>
        _SystemPanel(palette, frame!, controls: _controls, simulate: _simulate),
    };
    return _avoidHinge(
        context,
        AnnotatedRegion<SystemUiOverlayStyle>(
          value: palette.overlay,
          child: Scaffold(
            backgroundColor: palette.background,
            bottomNavigationBar:
                Column(mainAxisSize: MainAxisSize.min, children: [
              if (widget.stale &&
                  !widget.reconnecting &&
                  widget.staleHint != null)
                SafeArea(
                  top: false,
                  bottom: false,
                  child: Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    child: Text(widget.staleHint!,
                        textAlign: TextAlign.center,
                        style: Theme.of(context)
                            .textTheme
                            .bodyMedium
                            ?.copyWith(color: palette.ink)),
                  ),
                ),
              if (tab != _Tab.personal &&
                  person?.notice != null &&
                  !widget.stale)
                _LifeBanner(person!.notice!),
              _FlightTabs(
                  tab, widget._available, (value) => _view.update(page: value))
            ]),
            body: SafeArea(
              bottom: false,
              child: tab == _Tab.overview
                  ? panel!
                  : Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 500),
                        child: panel == null
                            ? _flightLayout(frame!, history!)
                            : Padding(
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 8),
                                child: Column(children: [
                                  _Header(widget.live, frame?.travel != null,
                                      person:
                                          tab == _Tab.personal ? person : null,
                                      performance: tab == _Tab.performance
                                          ? monitor
                                          : null,
                                      preview: widget.preview,
                                      status: _connectionStatus(palette)),
                                  Expanded(
                                      child: Opacity(
                                          opacity: widget.stale &&
                                                  !widget.reconnecting
                                              ? .45
                                              : 1,
                                          child: panel)),
                                ]),
                              ),
                      ),
                    ),
            ),
          ),
        ));
  }

  Widget _connectionStatus(_DashboardPalette palette) {
    final label = widget.preview
        ? '模拟中'
        : widget.reconnecting
            ? '重连中'
            : widget.stale
                ? '数据已过期'
                : '实时';
    final status = Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(Icons.circle,
          color: widget.stale ? palette.muted : palette.liveDot, size: 10),
      const SizedBox(width: 6),
      Text(label,
          style: palette.type(14,
              color: widget.stale ? palette.muted : palette.live)),
    ]);
    if (widget.onManageConnection == null) return status;
    return Tooltip(
      message: '连接管理',
      child: InkWell(
        onTap: widget.onManageConnection,
        borderRadius: BorderRadius.circular(12),
        child: SizedBox(height: 48, child: status),
      ),
    );
  }

  Widget _flightLayout(FlightTelemetry frame, FlightHistory history) {
    final palette = _DashboardPalette.of(context);
    final travel = frame.travel;
    return LayoutBuilder(builder: (context, size) {
      // Keep the instruments above system navigation on compact phones.
      // Shorter windows can scroll the same portrait layout.
      final h = math.max(550.0, size.maxHeight);
      final compact = h < 650;
      final gap = SizedBox(height: compact ? 6 : 9);
      return SingleChildScrollView(
        child: SizedBox(
            height: h,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
              child: Column(children: [
                _Header(widget.live, travel != null,
                    status: _connectionStatus(palette)),
                Expanded(
                    child: Opacity(
                        opacity: widget.stale && !widget.reconnecting ? .45 : 1,
                        child: Column(children: [
                          SizedBox(
                            height: compact ? 36 : 44,
                            child: _SourceCard(
                                OverviewCard.status,
                                _FlightStatus(palette, frame,
                                    controls: _controls, simulate: _simulate)),
                          ),
                          gap,
                          Expanded(
                              child: _SourceCard(
                                  OverviewCard.flightMain,
                                  _FlightMain(frame, history, _seconds,
                                      (s) => _view.update(range: s),
                                      stale: widget.stale,
                                      readingHeight:
                                          (h * .095).clamp(48.0, 83.0),
                                      gap: gap))),
                          gap,
                          SizedBox(
                              height: (h * .26).clamp(144.0, 218.0),
                              child: _SourceCard(
                                  OverviewCard.instruments,
                                  _flightInstruments(
                                      palette, frame, history, _controls))),
                          gap,
                          SizedBox(
                              height: (h * .19).clamp(124.0, 166.0),
                              child: _SourceCard(
                                  OverviewCard.resources,
                                  _Panel(
                                      child: _Resources(
                                          palette, frame, history)))),
                        ]))),
              ]),
            )),
      );
    });
  }
}

class _FlightMain extends StatelessWidget {
  const _FlightMain(this.frame, this.history, this.seconds, this.onRange,
      {required this.stale,
      this.readingHeight = 54,
      this.gap = const SizedBox(height: 6)});
  final FlightTelemetry frame;
  final FlightHistory history;
  final int seconds;
  final ValueChanged<int> onRange;
  final bool stale;
  final double readingHeight;
  final Widget gap;

  @override
  Widget build(BuildContext context) {
    final travel = frame.travel;
    if (travel != null && travel.phase != QuantumPhase.cooldown) {
      return _Panel(
          child: _QuantumPanel(
              _DashboardPalette.of(context), travel, frame.quantum));
    }
    final spots = [
      for (final (t, value) in history.window(seconds))
        value == null ? FlSpot.nullSpot : FlSpot(t, value)
    ];
    return _Panel(
        child: Column(children: [
      SizedBox(
          height: readingHeight,
          child: Row(children: [
            Expanded(child: _MainReading(frame, history.metric)),
            const SizedBox(width: 8),
            Expanded(child: _RangeSwitch(seconds: seconds, onChanged: onRange)),
          ])),
      gap,
      Expanded(child: _HistoryPlot(spots, seconds)),
      gap,
      _BoostBar(frame.boost, stale: stale),
    ]));
  }
}

Widget _flightInstruments(_DashboardPalette palette, FlightTelemetry frame,
    FlightHistory history, SystemControls? controls) {
  final travel = frame.travel;
  final speeds = travel?.speeds;
  return _Panel(
      child: speeds != null
          ? _QuantumSpeedPanel(speeds, travel!.meters != null)
          : _ShieldMonitor(
              palette, frame, history.metric != FlightMetric.speed, controls));
}

class _Panel extends StatelessWidget {
  const _Panel(
      {required this.child,
      this.padding = const EdgeInsets.symmetric(horizontal: 14, vertical: 10)});
  final EdgeInsets padding;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final palette = _DashboardPalette.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [palette.surface, palette.surfaceEnd],
        ),
        boxShadow: [
          BoxShadow(
              color: palette.shadow, blurRadius: 7, offset: const Offset(0, 3))
        ],
      ),
      child: Padding(padding: padding, child: child),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header(this.live, this.quantum,
      {this.person, this.performance, required this.status, bool? preview})
      : preview = preview ?? live == null;
  final PersonalReading? person;
  final bool preview;
  final PerformanceHistory? performance;
  String get title => performance != null
      ? '游戏性能'
      : person == null
          ? live?.ship ?? '英仙座'
          : person!.name.isEmpty
              ? '个人状态'
              : person!.name;
  String get badge =>
      performance?.state ??
      person?.activity.label ??
      (live?.frame.modeReady == false
          ? '${live!.mode} 切换中'
          : live?.mode ?? (quantum ? 'NAV' : 'SCM'));
  final bool quantum;
  final GameFlight? live;
  final Widget status;

  @override
  Widget build(BuildContext context) {
    final palette = _DashboardPalette.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: SizedBox(
          height: 48,
          child: Row(children: [
            Expanded(
              child: Align(
                alignment: Alignment.centerLeft,
                child: preview
                    ? TextButton.icon(
                        onPressed: () => Navigator.maybePop(context),
                        style: TextButton.styleFrom(padding: EdgeInsets.zero),
                        icon: Icon(MaterialCommunityIcons.snowflake,
                            color: palette.accent, size: 23),
                        label: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text('避难所',
                                style:
                                    palette.type(19, weight: FontWeight.w800))),
                      )
                    : Navigator.canPop(context)
                        ? BackButton(color: palette.accent)
                        : null,
              ),
            ),
            Expanded(
                flex: 2,
                child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(children: [
                      Text(title, style: palette.type(16)),
                      if (badge.isNotEmpty) ...[
                        const SizedBox(width: 7),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 5, vertical: 1),
                          decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(5),
                              border: Border.all(color: palette.accent)),
                          child: Text(badge,
                              style: palette.type(12, color: palette.accent)),
                        ),
                      ],
                    ]))),
            Expanded(
                child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: status)),
          ])),
    );
  }
}

class _FlightStatus extends StatelessWidget {
  final _DashboardPalette palette;
  const _FlightStatus(this.palette, this.frame, {this.controls, this.simulate});
  final FlightTelemetry frame;
  final SystemControls? controls;
  final void Function(SystemControl, bool)? simulate;

  @override
  Widget build(BuildContext context) => controls == null
      ? _panel()
      : ListenableBuilder(listenable: controls!, builder: (_, __) => _panel());

  Widget _panel() {
    final entries = [
      _indicator(SystemControl.coupled, Scmdi.decouple, '耦合', frame.coupled),
      _indicator(SystemControl.cruise,
          MaterialCommunityIcons.car_cruise_control, '巡航', frame.cruise),
      _deployment(SystemControl.gear, Scmdi.landingGearDown, '起落架', frame.gear),
      _deployment(SystemControl.vtol, Scmdi.vtol, 'VTOL', frame.vtol),
    ];
    return _Panel(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final entry in entries) ...[
          if (entry != entries.first)
            VerticalDivider(
                width: 1, indent: 12, endIndent: 12, color: palette.line),
          Expanded(child: entry),
        ],
      ]),
    );
  }

  Widget _deployment(SystemControl control, IconData icon, String label,
          Deployment? state) =>
      _indicator(control, icon, label,
          state == null ? null : state == Deployment.deployed,
          detail: state?.label ?? '不可用', moving: state?.moving ?? false);

  Widget _indicator(
      SystemControl control, IconData icon, String label, bool? active,
      {String? detail, bool moving = false}) {
    final color = moving
        ? palette.gaugeWarning
        : active == true
            ? palette.accent
            : active == false
                ? palette.muted
                : palette.disabled;
    final status = detail ??
        switch (frame.systems?.assists[control.assist]) {
          SwitchState.standby => '待生效',
          SwitchState.activeOnly => '仍在生效',
          SwitchState.on => '已开启',
          SwitchState.off => '已关闭',
          null => '不可用',
        };
    return _systemToggle(
        control,
        frame.systems,
        controls,
        simulate,
        (enabled, busy) => Tooltip(
              triggerMode: enabled || busy
                  ? TooltipTriggerMode.manual
                  : TooltipTriggerMode.tap,
              message: '$label · $status',
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 5),
                child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(children: [
                      if (busy && !moving)
                        const SizedBox.square(
                            dimension: 20, child: Center(child: _Working()))
                      else
                        Icon(icon, size: 20, color: color),
                      const SizedBox(width: 6),
                      Text(label, style: palette.type(15, color: color)),
                    ])),
              ),
            ));
  }
}

class _QuantumPanel extends StatelessWidget {
  final _DashboardPalette palette;
  const _QuantumPanel(this.palette, this.reading, this.fuel);
  final QuantumReading reading;
  final double? fuel;

  Widget _bar(String label, double? value, Color accent, IconData icon,
      {bool incomplete = false}) {
    final displayed =
        incomplete && value != null ? math.min(.99, value) : value;
    return Row(children: [
      Icon(icon, color: accent, size: 20),
      const SizedBox(width: 5),
      Text(label, style: palette.type(14), textScaler: TextScaler.noScaling),
      const SizedBox(width: 12),
      Expanded(
        child: LinearProgressIndicator(
          semanticsLabel: label,
          value: displayed ?? 0,
          minHeight: 8,
          color: accent,
          backgroundColor: palette.line,
          borderRadius: BorderRadius.circular(8),
          stopIndicatorRadius: 0,
          trackGap: 0,
        ),
      ),
      SizedBox(
          width: 52,
          child: Text(displayed == null ? '—' : '${(displayed * 100).round()}%',
              textAlign: TextAlign.right,
              textScaler: TextScaler.noScaling,
              style: palette.type(15))),
    ]);
  }

  Widget _stat(String label, String value, double size, Color color) =>
      FittedBox(
          fit: BoxFit.scaleDown,
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: palette.type(13, color: palette.muted)),
            Text(value,
                style:
                    palette.type(size, color: color, weight: FontWeight.w800)),
          ]));

  @override
  Widget build(BuildContext context) {
    final phase = reading.phase;
    final accent = switch (phase) {
      QuantumPhase.ready || QuantumPhase.arriving => palette.live,
      _ => palette.accent,
    };
    return Column(children: [
      Row(children: [
        Icon(Scmdi.quantumTravel, color: accent, size: 21),
        const SizedBox(width: 6),
        Text('量子航行', style: palette.type(17), textScaler: TextScaler.noScaling),
        const Spacer(),
        Container(
          decoration: BoxDecoration(
            color: accent.withValues(alpha: .09),
            borderRadius: BorderRadius.circular(7),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
          child: Text(phase.label,
              style: palette.type(13, color: accent),
              textScaler: TextScaler.noScaling),
        ),
      ]),
      Expanded(
          flex: reading.preparing ? 3 : 2,
          child: Align(
            alignment: Alignment.centerLeft,
            child: Row(children: [
              Icon(Icons.location_on_outlined, color: palette.muted, size: 19),
              const SizedBox(width: 5),
              Expanded(
                  child: Tooltip(
                message: reading.destination ?? '',
                child: Text(reading.destination ?? '—',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textScaler: TextScaler.noScaling,
                    style: palette.type(reading.preparing ? 22 : 17)),
              )),
            ]),
          )),
      if (reading.preparing) ...[
        Expanded(
            flex: 2, child: _bar('引擎预热', reading.spool, accent, Icons.bolt)),
        Expanded(
            flex: 2,
            child: _bar('目标校准', reading.calibration, accent, Icons.gps_fixed)),
      ] else ...[
        Expanded(
            flex: 4,
            child: Row(children: [
              Expanded(
                  flex: 6,
                  child: Align(
                      alignment: Alignment.centerLeft,
                      child: _stat('剩余时间', reading.countdown, 49, accent))),
              const SizedBox(width: 12),
              Expanded(
                  flex: 5,
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                            child: _stat(
                                '剩余距离', reading.distance, 19, palette.ink)),
                        Expanded(
                            child: _stat(
                                '预计抵达', reading.arrivalTime, 19, palette.ink)),
                      ])),
            ])),
        Expanded(
            flex: 2,
            child: _bar('航程进度', reading.progress, accent, Icons.route_outlined,
                incomplete: (reading.meters ?? 0) > 0)),
      ],
      Divider(color: palette.line, height: 8),
      Expanded(
          flex: 2,
          child: _bar('量子燃料', fuel, palette.curve, Scmdi.quantumDrive)),
    ]);
  }
}

class _QuantumSpeedPanel extends StatelessWidget {
  const _QuantumSpeedPanel(this.history, this.hasDistance);
  final QuantumSpeedHistory history;
  final bool hasDistance;

  @override
  Widget build(BuildContext context) {
    final palette = _DashboardPalette.of(context);
    final speed = history.current;
    final spots = [
      for (final (t, value) in history.window)
        value == null ? FlSpot.nullSpot : FlSpot(t, value)
    ];
    final fraction =
        speed == null ? null : speed / QuantumSpeedHistory.lightSpeed;
    return Column(children: [
      SizedBox(
          height: 26,
          child: Row(children: [
            Text('跃迁速度',
                style: palette.type(16), textScaler: TextScaler.noScaling),
            const SizedBox(width: 8),
            Expanded(
                child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Row(children: [
                      if (fraction != null)
                        Text('${fraction.toStringAsFixed(3)} c   ',
                            style: palette.type(14, color: palette.muted)),
                      Text(speed == null ? '—' : speed.toStringAsFixed(2),
                          style: palette.type(21,
                              color: palette.accent, weight: FontWeight.w800)),
                      if (speed != null)
                        Text(' Mm/s',
                            style: palette.type(14, color: palette.muted)),
                    ]))),
          ])),
      const SizedBox(height: 6),
      Expanded(
          child: spots.isEmpty
              ? Center(
                  child: Text(hasDistance ? '正在采样…' : '等待数据',
                      style: palette.type(14, color: palette.muted)))
              : _HistoryPlot(spots, history.seconds)),
    ]);
  }
}

class _MainReading extends StatelessWidget {
  const _MainReading(this.frame, this.metric);
  final FlightTelemetry frame;
  final FlightMetric metric;

  @override
  Widget build(BuildContext context) {
    final palette = _DashboardPalette.of(context);
    final (label, value) = switch (metric) {
      FlightMetric.speed => ('航速', frame.speed),
      FlightMetric.radarAltitude => ('离地高度', frame.radarAltitude!),
      FlightMetric.altitude => ('海拔高度', frame.altitude!),
    };
    final height = metric != FlightMetric.speed;
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Text(label, style: palette.type(18)),
          if (frame.travel?.phase == QuantumPhase.cooldown)
            Text(' · 量子引擎冷却', style: palette.type(14, color: palette.accent)),
        ]),
        Text.rich(
            TextSpan(
                text: value == null
                    ? '—'
                    : height && value.abs() < 10
                        ? value.toStringAsFixed(1)
                        : '${value.round()}',
                children: [
                  TextSpan(
                      text: value == null
                          ? ''
                          : height
                              ? ' m'
                              : ' m/s',
                      style: palette.type(22, color: palette.unit)),
                ]),
            style: palette.type(54, weight: FontWeight.w800)),
      ]),
    );
  }
}

class _RangeSwitch extends StatelessWidget {
  const _RangeSwitch({required this.seconds, required this.onChanged});
  final int seconds;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final palette = _DashboardPalette.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
          border: Border.all(color: palette.line),
          borderRadius: BorderRadius.circular(8)),
      child: Row(children: [
        for (final entry in const {30: '30秒', 60: '1分钟', 300: '5分钟'}.entries)
          Expanded(
              child: Semantics(
            selected: seconds == entry.key,
            child: TextButton(
              onPressed: () => onChanged(entry.key),
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                minimumSize: const Size(0, 40),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                backgroundColor:
                    seconds == entry.key ? palette.accent : Colors.transparent,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8)),
              ),
              child: FittedBox(
                  child: Text(entry.value,
                      style: palette.type(14,
                          color: seconds == entry.key
                              ? palette.onAccent
                              : palette.muted))),
            ),
          )),
      ]),
    );
  }
}

// Keep the scale useful for both the last few meters and cruising speed.
double _gridStep(double peak, {bool fractional = false}) {
  final target =
      math.max(fractional && peak > 0 ? 1e-10 : 1.0, peak * 1.05 / 3);
  final scale = math.pow(10, (math.log(target) / math.ln10).floor()).toDouble();
  return [1, 1.5, 2, 2.5, 3, 4, 5, 6, 8, 10]
      .map((n) => fractional ? n * scale : (n * scale).ceilToDouble())
      .firstWhere((step) => step >= target);
}

class _HistoryPlot extends StatelessWidget {
  const _HistoryPlot(this.spots, this.seconds,
      {this.other = const [],
      this.cursor,
      this.onInspect,
      this.percent = false});
  final List<(List<FlSpot>, Color)> other;
  final double? cursor;
  final ValueChanged<double?>? onInspect;
  final bool percent;
  final List<FlSpot> spots;
  final int seconds;

  @override
  Widget build(BuildContext context) {
    final palette = _DashboardPalette.of(context);
    double low = 0, high = 0;
    final lines = [
      (spots, other.isEmpty ? palette.curve : palette.accent),
      ...other
    ];
    for (final spot in lines.expand((l) => l.$1)) {
      if (spot == FlSpot.nullSpot) continue;
      low = math.min(low, spot.y);
      high = math.max(high, spot.y);
    }
    final step = percent
        ? 25.0
        : _gridStep(high - low,
            fractional: onInspect != null && high - low < 10);
    final precision = math.max(0, -(math.log(step) / math.ln10).floor());
    final scaled = step * math.pow(10, precision);
    final digits =
        (scaled - scaled.round()).abs() < 1e-8 ? precision : precision + 1;
    final left = onInspect == null
        ? (step >= 350 ? 54.0 : 32.0)
        : step >= 1e5 || digits > 3
            ? 64.0
            : step >= 350 || digits > 1
                ? 54.0
                : 36.0;
    String axisLabel(double value) {
      if (onInspect == null) return value.toStringAsFixed(0);
      if (value == 0) return '0';
      if (value.abs() >= 1e9) return '${(value / 1e9).toStringAsFixed(1)}G';
      if (value.abs() >= 1e6) return '${(value / 1e6).toStringAsFixed(1)}M';
      if (value.abs() >= 1e5) return '${(value / 1e3).toStringAsFixed(0)}k';
      return digits > 5
          ? value.toStringAsExponential(1)
          : value.toStringAsFixed(digits);
    }

    final minY = (low / step).floor() * step;
    final maxY = percent
        ? 100.0
        : math.max(minY + step * 3, (high / step).ceil() * step);
    final label =
        palette.type(13, color: palette.muted, weight: FontWeight.w500);
    const hidden = AxisTitles(sideTitles: SideTitles(showTitles: false));
    final axis = BorderSide(color: palette.axis);
    final plot = Padding(
      padding: const EdgeInsets.only(right: 4, top: 4),
      child: LineChart(
          LineChartData(
            minX: 0,
            maxX: seconds.toDouble(),
            minY: minY,
            maxY: maxY,
            lineTouchData: const LineTouchData(enabled: false),
            gridData: FlGridData(
              drawVerticalLine: false,
              horizontalInterval: step,
              getDrawingHorizontalLine: (_) =>
                  FlLine(color: palette.line, strokeWidth: 1),
            ),
            borderData: FlBorderData(
                border: Border(
              left: axis,
              bottom: axis,
              top: BorderSide(color: palette.line),
            )),
            titlesData: FlTitlesData(
              topTitles: hidden,
              rightTitles: hidden,
              leftTitles: AxisTitles(
                  sideTitles: SideTitles(
                showTitles: true,
                reservedSize: left,
                interval: step,
                getTitlesWidget: (v, meta) => SideTitleWidget(
                  meta: meta,
                  space: 5,
                  child: Text(axisLabel(v),
                      style: label, textScaler: TextScaler.noScaling),
                ),
              )),
              bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 24,
                interval: seconds == 30 ? 10 : seconds / 4,
                getTitlesWidget: (v, meta) => SideTitleWidget(
                  meta: meta,
                  space: 6,
                  child: Transform.translate(
                    offset: Offset(v == seconds ? -10 : 0, 0),
                    child: Text(
                        v == seconds ? '现在' : '-${seconds - v.round()}s',
                        style: label,
                        textScaler: TextScaler.noScaling),
                  ),
                ),
              )),
            ),
            extraLinesData: ExtraLinesData(verticalLines: [
              if (cursor != null)
                VerticalLine(
                    x: cursor!,
                    color: palette.ink,
                    strokeWidth: 1.2,
                    dashArray: [4, 3])
            ]),
            lineBarsData: [
              for (final (points, color) in lines)
                if (points.any((p) => p != FlSpot.nullSpot))
                  LineChartBarData(
                    spots: points,
                    color: color,
                    barWidth: 2.5,
                    isStrokeCapRound: true,
                    isStrokeJoinRound: true,
                    belowBarData: BarAreaData(
                        show: other.isEmpty,
                        gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              color.withValues(alpha: .35),
                              color.withValues(alpha: .04)
                            ])),
                    dotData: FlDotData(
                      checkToShowDot: (point, _) => onInspect == null
                          ? point.x == seconds
                          : point == points.last && point.x >= seconds - 1,
                      getDotPainter: (_, __, ___, ____) => FlDotCirclePainter(
                          radius: 3.3,
                          color: color,
                          strokeWidth: 3,
                          strokeColor: color.withValues(alpha: .27)),
                    ),
                  ),
            ],
          ),
          duration: Duration.zero),
    );
    if (onInspect == null) return plot;
    return LayoutBuilder(builder: (_, bounds) {
      void inspect(Offset at) =>
          onInspect!(((at.dx - left) / math.max(1, bounds.maxWidth - left - 4))
                  .clamp(0.0, 1.0) *
              seconds);
      return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onLongPressStart: (d) => inspect(d.localPosition),
          onLongPressMoveUpdate: (d) => inspect(d.localPosition),
          onLongPressEnd: (_) => onInspect!(null),
          onLongPressCancel: () => onInspect!(null),
          child: plot);
    });
  }
}

class _BoostBar extends StatefulWidget {
  const _BoostBar(this.reading, {required this.stale});
  final BoostReading? reading;
  final bool stale;

  @override
  State<_BoostBar> createState() => _BoostBarState();
}

class _BoostBarState extends State<_BoostBar>
    with SingleTickerProviderStateMixin {
  late final _effect = AnimationController(vsync: this);
  bool _reduceMotion = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion = MediaQuery.disableAnimationsOf(context) ||
        !TickerMode.valuesOf(context).enabled;
    _syncEffect();
  }

  @override
  void didUpdateWidget(_BoostBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.reading?.phase != widget.reading?.phase ||
        oldWidget.stale != widget.stale) {
      _syncEffect();
    }
  }

  void _syncEffect() {
    final period = switch (widget.reading?.phase) {
      BoostPhase.locked => const Duration(milliseconds: 900),
      BoostPhase.recovering => const Duration(milliseconds: 1800),
      _ => null,
    };
    if (_reduceMotion || widget.stale || period == null) {
      _effect.reset();
    } else {
      _effect.repeat(period: period);
    }
  }

  @override
  void dispose() {
    _effect.dispose();
    super.dispose();
  }

  static String _percent(double value) => '${(value * 100).round()}%';

  @override
  Widget build(BuildContext context) {
    final palette = _DashboardPalette.of(context);
    final reading = widget.reading;
    final phase = reading?.phase;
    final (label, color) = switch (phase) {
      BoostPhase.ready => ('加力就绪', palette.accent),
      BoostPhase.spooling => ('加力启动', palette.gaugeWarning),
      BoostPhase.active => ('加力中', palette.boost),
      BoostPhase.locked => ('加力锁定', palette.gaugeDanger),
      BoostPhase.recovering => ('恢复中', palette.live),
      null => ('加力余量', palette.muted),
    };
    final value = reading == null ? '—' : _percent(reading.displayedRatio);
    final explanation = reading == null
        ? ''
        : '推力输出 ${_percent(reading.output)} · 剩余储量 ${_percent(reading.reserves)}';
    return Tooltip(
      message: explanation,
      child: AnimatedBuilder(
        animation: _effect,
        builder: (context, _) {
          final strength = switch (phase) {
            BoostPhase.locked => _effect.value < .5 ? 1.0 : .48,
            BoostPhase.recovering =>
              .8 + .2 * math.cos(_effect.value * 2 * math.pi),
            _ => 1.0,
          };
          final accent = color.withValues(alpha: strength);
          return Row(children: [
            Icon(Scmdi.afterburner, size: 23, color: accent),
            const SizedBox(width: 6),
            SizedBox(
                width: 60,
                child: FittedBox(
                    alignment: Alignment.centerLeft,
                    fit: BoxFit.scaleDown,
                    child: Text(label, style: palette.type(14, color: color)))),
            const SizedBox(width: 8),
            Expanded(
                child: CustomPaint(
              size: const Size.fromHeight(8),
              painter:
                  _BoostPainter(palette, reading?.displayedRatio ?? 0, accent),
            )),
            const SizedBox(width: 8),
            SizedBox(
                width: 48,
                child: FittedBox(
                    alignment: Alignment.centerRight,
                    fit: BoxFit.scaleDown,
                    child: Text(value,
                        style: palette.type(16,
                            color: phase == BoostPhase.locked
                                ? color
                                : palette.ink)))),
          ]);
        },
      ),
    );
  }
}

class _BoostPainter extends CustomPainter {
  final _DashboardPalette palette;
  const _BoostPainter(this.palette, this.amount, this.color);
  final Color color;
  final double amount;

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    final track =
        RRect.fromRectAndRadius(bounds, Radius.circular(size.height / 2));
    canvas.drawRRect(track, Paint()..color = palette.line);
    if (amount <= 0) return;
    canvas.save();
    canvas.clipRRect(track);
    final fill = Rect.fromLTWH(0, 0, size.width * amount, size.height);
    canvas.drawRRect(
        RRect.fromRectAndRadius(fill, Radius.circular(size.height / 2)),
        Paint()..color = color);
    final tick = Paint()
      ..color = palette.onAccent.withValues(alpha: .6)
      ..strokeWidth = 1;
    for (var i = 1; i < 16; ++i) {
      final x = i * size.width / 16;
      canvas.drawLine(Offset(x + 1.5, 0), Offset(x - 1.5, size.height), tick);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_BoostPainter oldDelegate) =>
      palette != oldDelegate.palette ||
      amount != oldDelegate.amount ||
      color != oldDelegate.color;
}

class _ShieldMonitor extends StatelessWidget {
  final _DashboardPalette palette;
  const _ShieldMonitor(
      this.palette, this.frame, this.showingHeight, this.controls);
  final SystemControls? controls;
  final bool showingHeight;
  final FlightTelemetry frame;
  static final _meters = NumberFormat.decimalPattern('en_US');

  @override
  Widget build(BuildContext context) => Row(children: [
        Expanded(flex: 10, child: _shieldFaces(palette, frame)),
        Container(
          width: 1,
          color: palette.line,
          margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        ),
        Expanded(
            flex: 12,
            child: LayoutBuilder(builder: (context, size) {
              final height = frame.radarAltitude ?? frame.altitude;
              final rows = [
                if (showingHeight)
                  (
                    Icons.speed,
                    '航速',
                    frame.speed == null ? '—' : '${frame.speed!.round()} m/s'
                  )
                else
                  (
                    MaterialCommunityIcons.image_filter_hdr,
                    '高度',
                    height == null ? '—' : '${_meters.format(height.round())} m'
                  ),
                (
                  MaterialCommunityIcons.arrow_up_down,
                  '垂直速度',
                  _verticalSpeed(frame.verticalSpeed)
                ),
                (MaterialCommunityIcons.crosshairs_gps, '过载', _g(frame.gForce)),
                (Feather.layers, '峰值过载', _g(frame.peakG)),
                (Feather.wind, '大气密度', _density(frame.density)),
              ];
              return Column(children: [
                for (final (icon, label, value) in rows) ...[
                  if (label != rows.first.$2)
                    Divider(height: 1, color: palette.line),
                  Expanded(
                      child: label == '峰值过载' &&
                              frame.peakG != null &&
                              controls != null &&
                              controls!.canRun(QuickAction.reset)
                          ? ListenableBuilder(
                              listenable: controls!,
                              builder: (context, _) => Tooltip(
                                  message: '重置峰值过载',
                                  child: Material(
                                      type: MaterialType.transparency,
                                      child: InkWell(
                                          splashFactory:
                                              InkRipple.splashFactory,
                                          overlayColor:
                                              _commandOverlay(palette.accent),
                                          onTap: controls!.busy(QuickAction.reset)
                                              ? null
                                              : () => _showCommandResult(
                                                  context,
                                                  controls!
                                                      .run(QuickAction.reset)),
                                          child: _reading(size.maxWidth,
                                              Icons.restart_alt, label, value,
                                              reset: true)))))
                          : _reading(size.maxWidth, icon, label, value)),
                ]
              ]);
            })),
      ]);

  String _g(double? value) =>
      value == null ? '—' : '${value.toStringAsFixed(1)} G';

  String _verticalSpeed(double? speed) {
    if (speed == null) return '—';
    if (speed.abs() < .05) return '0 m/s';
    final digits = speed.abs() < 10 ? 1 : 0;
    return '${speed > 0 ? "+" : ""}${speed.toStringAsFixed(digits)} m/s';
  }

  String _density(double? value) {
    if (value == null) return '—';
    if (value == 0) return '0 kg/m³';
    if (value < .0001) return '<0.0001 kg/m³';
    return '${value.toStringAsFixed(value < .01 ? 4 : 3)} kg/m³';
  }

  Widget _reading(double width, IconData icon, String label, String value,
      {bool reset = false}) {
    final compact = width < 175;
    return Row(children: [
      if (!compact || reset) ...[
        Icon(icon, color: reset ? palette.accent : palette.muted, size: 16),
        const SizedBox(width: 5),
      ],
      Text(label,
          style: palette.type(compact ? 13 : 14, color: palette.muted),
          textScaler: TextScaler.noScaling),
      const SizedBox(width: 5),
      Expanded(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerRight,
          child: Text(value,
              style: palette.type(compact ? 16 : 18, weight: FontWeight.bold)),
        ),
      ),
    ]);
  }
}

// A total without face readings does not identify a single-face shield.
IconData _shieldIcon(FlightTelemetry? frame) =>
    frame?.partialFaces.length == 1 ? Scmdi.shieldBubble : Scmdi.shields;

Widget _shieldFaces(_DashboardPalette palette, FlightTelemetry frame) {
  if (frame.shields != null) return _ShieldDiagram(palette, frame.shields!);
  final faces = frame.partialFaces;
  final level = faces.firstOrNull ?? frame.shieldTotal;
  if (faces.length != 2 && level != null) {
    final percent = (level * 100).round();
    final condition = ShieldCondition.fromPercent(percent);
    return Center(
        child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              _shieldRing(_ShieldArcs.single(palette, level)),
              const SizedBox(height: 6),
              Text('$percent%',
                  semanticsLabel: '护盾余量 $percent%',
                  style: palette.type(20,
                      color: condition == ShieldCondition.normal
                          ? palette.ink
                          : palette.shield(condition))),
            ])));
  }
  return Center(
      child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.shield_outlined, size: 36, color: palette.accent),
              const SizedBox(height: 8),
              if (faces.length == 2)
                for (var i = 0; i < 2; ++i)
                  Text('${i == 0 ? "前" : "后"}  ${(faces[i] * 100).round()}%',
                      style: palette.type(20))
              else
                Text('—', style: palette.type(26)),
            ],
          )));
}

Widget _shieldRing(_ShieldArcs arcs) => CustomPaint(
    painter: arcs,
    child: SizedBox.square(
        dimension: 104,
        child: Center(
            child: Icon(Scmdi.ship, size: 44, color: arcs.palette.accent))));

class _ShieldDiagram extends StatelessWidget {
  final _DashboardPalette palette;
  const _ShieldDiagram(this.palette, this.levels);
  final ShieldLevels levels;

  Widget _label(ShieldSide side, Alignment alignment, {bool stacked = false}) {
    final condition = levels.condition(side);
    final number = '${levels.percent(side)}%';
    return Align(
      alignment: alignment,
      child: Text(
        '${side.label}${stacked ? "\n" : " "}$number',
        semanticsLabel: '${side.label}侧护盾 $number',
        textAlign: TextAlign.center,
        style: palette.type(14,
            color: condition == ShieldCondition.normal
                ? palette.ink
                : palette.shield(condition)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => FittedBox(
        child: SizedBox(
            width: 188,
            height: 154,
            child: Stack(
              alignment: Alignment.center,
              children: [
                _shieldRing(_ShieldArcs(palette, levels)),
                _label(ShieldSide.front, Alignment.topCenter),
                _label(ShieldSide.rear, Alignment.bottomCenter),
                _label(ShieldSide.left, Alignment.centerLeft, stacked: true),
                _label(ShieldSide.right, Alignment.centerRight, stacked: true),
              ],
            )),
      );
}

class _ShieldArcs extends CustomPainter {
  final _DashboardPalette palette;
  const _ShieldArcs(this.palette, ShieldLevels this.levels) : single = null;
  const _ShieldArcs.single(this.palette, double this.single) : levels = null;
  final ShieldLevels? levels;
  final double? single;

  @override
  void paint(Canvas canvas, Size size) {
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 8
      ..strokeCap = StrokeCap.round;
    final bounds = (Offset.zero & size).deflate(pen.strokeWidth / 2);
    final faces = levels;
    if (faces == null) {
      final level = single!;
      final color =
          palette.shield(ShieldCondition.fromPercent((level * 100).round()));
      canvas.drawCircle(bounds.center, bounds.width / 2,
          pen..color = level == 1 ? color : palette.line);
      if (level > 0 && level < 1) {
        // As with the front shield, the arc recedes equally on both sides.
        final sweep = 2 * math.pi * level;
        canvas.drawArc(
            bounds, -math.pi / 2 - sweep / 2, sweep, false, pen..color = color);
      }
      return;
    }
    const sweep = math.pi * .41;
    for (final side in ShieldSide.values) {
      final center = switch (side) {
        ShieldSide.front => -math.pi / 2,
        ShieldSide.right => 0.0,
        ShieldSide.rear => math.pi / 2,
        ShieldSide.left => math.pi,
      };
      canvas.drawArc(
          bounds, center - sweep / 2, sweep, false, pen..color = palette.line);
      final filled = sweep * faces[side];
      if (filled > 0) {
        canvas.drawArc(bounds, center - filled / 2, filled, false,
            pen..color = palette.shield(faces.condition(side)));
      }
    }
  }

  @override
  bool shouldRepaint(_ShieldArcs oldDelegate) =>
      palette != oldDelegate.palette ||
      levels != oldDelegate.levels ||
      single != oldDelegate.single;
}

String _durationText(int s) {
  if (s < 60) return '$s秒';
  if (s < 3600) return '${s ~/ 60}分${s % 60}秒';
  return '${s ~/ 3600}时${(s ~/ 60) % 60}分';
}

class _Resources extends StatelessWidget {
  final _DashboardPalette palette;
  const _Resources(this.palette, this.frame, this.history);
  final FlightHistory history;

  Widget _trend(ResourceTrend? trend) => Expanded(
      child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
              trend == null
                  ? '消耗 —  ·  续航 —'
                  : '${(trend.fractionPerSecond * 6000).toStringAsFixed(2)}%/分  ·  约 ${_durationText(trend.secondsLeft)}',
              style: palette.type(12, color: palette.muted))));
  final FlightTelemetry frame;

  Widget _meter(IconData icon, String name, double? amount) => Expanded(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Row(children: [
            Icon(icon, size: 22, color: palette.resourceIcon),
            const SizedBox(width: 6),
            Expanded(
                child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(name,
                        style: palette.type(15),
                        textScaler: TextScaler.noScaling))),
            Text(amount == null ? '—' : '${(100 * amount).round()}%',
                style: palette.type(16), textScaler: TextScaler.noScaling),
          ]),
          const SizedBox(height: 8),
          LinearProgressIndicator(
            value: amount ?? 0,
            minHeight: 8,
            color: palette.resource,
            backgroundColor: palette.line,
            borderRadius: BorderRadius.circular(8),
            stopIndicatorRadius: 0,
            trackGap: 0,
            semanticsLabel: name,
          ),
        ]),
      );

  @override
  Widget build(BuildContext context) =>
      Column(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
        Row(children: [
          _meter(Scmdi.ship, '船体', frame.hull),
          const SizedBox(width: 20),
          _meter(_shieldIcon(frame), '护盾', frame.shieldLevel),
        ]),
        Row(children: [
          _meter(Feather.droplet, '氢燃料', frame.hydrogen),
          const SizedBox(width: 20),
          _meter(Scmdi.quantumDrive, '量子燃料', frame.quantum),
        ]),
        Row(children: [
          _trend(history.hydrogenBurn),
          const SizedBox(width: 20),
          _trend(history.quantumBurn)
        ]),
      ]);
}

class _FlightTabs extends StatelessWidget {
  const _FlightTabs(this.selected, this._available, this.onChanged);
  final _Tab selected;
  final bool Function(_Tab) _available;
  final ValueChanged<_Tab> onChanged;

  @override
  Widget build(BuildContext context) {
    final palette = _DashboardPalette.of(context);
    final colors = Theme.of(context).colorScheme;

    return Material(
        key: const ValueKey("dashboard-navigation"),
        color: palette.surface,
        child: SafeArea(
            maintainBottomViewPadding: true,
            top: false,
            child: SizedBox(
                height: kBottomNavigationBarHeight,
                child: LayoutBuilder(builder: (context, size) {
                  final hinge = _verticalHinge(context);
                  // Keep the central tab reachable on dual screens with a physical gap.
                  final left = hinge == null
                      ? (size.maxWidth - 48) / 2
                      : hinge.left - 48;
                  return Row(children: [
                    SizedBox(
                        width: left.clamp(0, size.maxWidth),
                        child: Row(children: [
                          for (final tab in [_Tab.personal, _Tab.flight])
                            Expanded(child: _item(tab, colors, palette)),
                        ])),
                    SizedBox(
                        width: 48,
                        child: _item(_Tab.overview, colors, palette)),
                    if (hinge != null) SizedBox(width: hinge.width),
                    for (final tab in [
                      _Tab.tactical,
                      _Tab.systems,
                      _Tab.performance
                    ])
                      Expanded(child: _item(tab, colors, palette)),
                  ]);
                }))));
  }

  Widget _item(_Tab tab, ColorScheme colors, _DashboardPalette palette) {
    final active = colors.primary;
    final (label, outline, filled) = switch (tab) {
      _Tab.personal => ('个人', Icons.person_outlined, Icons.person_rounded),
      _Tab.flight => ('飞行', Scmdi.ship, Scmdi.ship),
      _Tab.overview => (
          '总览',
          Icons.grid_view_outlined,
          Icons.grid_view_rounded
        ),
      _Tab.tactical => ('战术', Scmdi.weapons, Scmdi.weapons),
      _Tab.systems => ('系统', Icons.settings_outlined, Icons.settings_rounded),
      _Tab.performance => (
          '性能',
          Icons.monitor_heart_outlined,
          Icons.monitor_heart_rounded
        ),
    };
    final available = _available(tab);
    final chosen = selected == tab;
    final color = chosen
        ? active
        : available
            ? palette.navIdle
            : palette.navDisabled;
    final description = available ? label : '$label，暂无数据';
    return Semantics(
        selected: chosen,
        enabled: available,
        button: true,
        label: description,
        child: Tooltip(
            message: description,
            excludeFromSemantics: true,
            child: InkResponse(
              key: ValueKey(tab),
              onTap: available ? () => onChanged(tab) : null,
              child: ExcludeSemantics(
                  child: Stack(clipBehavior: Clip.none, children: [
                AnimatedAlign(
                    duration: const Duration(milliseconds: 150),
                    alignment:
                        chosen ? const Alignment(0, -.55) : Alignment.center,
                    child: chosen && tab == _Tab.overview
                        ? Transform.translate(
                            offset: const Offset(0, -5),
                            child: DecoratedBox(
                                decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: active,
                                    boxShadow: [
                                      BoxShadow(
                                          color: palette.shadow,
                                          blurRadius: 6,
                                          offset: const Offset(0, 2))
                                    ]),
                                child: Padding(
                                    padding: const EdgeInsets.all(7),
                                    child: Icon(filled,
                                        size: 23, color: colors.onPrimary))))
                        : Icon(chosen ? filled : outline, color: color)),
                Align(
                    alignment: const Alignment(0, .83),
                    child: AnimatedOpacity(
                        duration: const Duration(milliseconds: 150),
                        opacity: chosen ? 1 : 0,
                        child: Text(label,
                            textScaler: TextScaler.noScaling,
                            style: palette.type(12, color: color))))
              ])),
            )));
  }
}
