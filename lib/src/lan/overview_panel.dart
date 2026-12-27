part of 'flight_page.dart';

class _OverviewPanel extends StatelessWidget {
  const _OverviewPanel(
      {required this.view,
      required this.readings,
      required this.status,
      required this.reconnecting});
  final DashboardView view;
  final _OverviewReadings readings;
  final Widget status;
  final bool reconnecting;

  Future<void> _edit(BuildContext context) async {
    await view.restore();
    if (!context.mounted || ModalRoute.of(context)?.isCurrent == false) return;
    await Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => _OverviewEditor(view)));
  }

  @override
  Widget build(BuildContext context) {
    final palette = _DashboardPalette.of(context);
    final tiles = view.layout.tiles;
    final stale = readings.stale;
    return Column(children: [
      SizedBox(
          height: 48,
          child: Row(children: [
            if (Navigator.canPop(context))
              BackButton(color: palette.accent)
            else
              const SizedBox(width: 14),
            Text('总览', style: palette.type(19, weight: FontWeight.w800)),
            const Spacer(),
            status,
            IconButton(
                tooltip: '编辑总览',
                icon: Icon(Icons.edit_outlined, color: palette.accent),
                onPressed: () => _edit(context)),
          ])),
      Expanded(
          child: tiles.isEmpty
              ? Center(
                  child: FilledButton.icon(
                      onPressed: () => _edit(context),
                      icon: const Icon(Icons.add),
                      label: const Text('添加组件')))
              : Opacity(
                  opacity: stale && !reconnecting ? .45 : 1,
                  child: _OverviewGrid(tiles, readings.buildTile))),
    ]);
  }
}

/// All components read the same session histories. A preview or stale snapshot
/// carries no control capability, including inside compound cards.
class _OverviewReadings {
  const _OverviewReadings(
      {this.view,
      this.exampleTrip,
      required this.frame,
      required this.history,
      required this.person,
      required this.performance,
      required this.timeline,
      required this.controls,
      required this.stale});
  final DashboardView? view;
  final QuantumReading? exampleTrip;
  final FlightTelemetry? frame;
  final FlightHistory? history;
  final PersonalReading? person;
  final PerformanceHistory? performance;
  final GameTimeline? timeline;
  final SystemControls? controls;
  final bool stale;

  Widget buildTile(BuildContext context, DashboardTile tile) {
    final palette = _DashboardPalette.of(context);
    final spec = tile.spec;
    Widget build() => switch (spec.source) {
          Reading r => _numberTile(palette, spec, _values.display(r)),
          OverviewChart() => _chart(palette, tile),
          OverviewCard card => _card(context, palette, tile, card) ??
              _numberTile(palette, spec, '—'),
          _ => _OverviewButton(spec, frame, controls),
        };
    final c = controls;
    if (c != null &&
        (spec.group == ComponentGroup.systems ||
            spec.group == ComponentGroup.control ||
            spec.source == OverviewCard.instruments)) {
      return ListenableBuilder(listenable: c, builder: (_, __) => build());
    }
    return build();
  }

  OverviewValues get _values =>
      OverviewValues(frame, person, performance, history);

  Widget _numberTile(
      _DashboardPalette palette, ComponentSpec spec, String value) {
    final source = spec.source;
    final ratio =
        source is Reading && source.unit == '%' ? _values.number(source) : null;
    return _Panel(
        padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(source == Reading.shield ? _shieldIcon(frame) : spec.icon,
                size: 16, color: palette.accent),
            const SizedBox(width: 5),
            Expanded(
                child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(spec.label,
                        style: palette.type(14, color: palette.muted))))
          ]),
          Expanded(
              child: Align(
                  alignment: Alignment.centerLeft,
                  child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(value,
                          style: palette.type(25, weight: FontWeight.w800))))),
          if (ratio != null)
            LinearProgressIndicator(
                value: (ratio / 100).clamp(0, 1),
                minHeight: 5,
                color: palette.accent,
                backgroundColor: palette.line,
                borderRadius: BorderRadius.circular(6),
                stopIndicatorRadius: 0)
        ]));
  }

  Widget? _card(BuildContext context, _DashboardPalette palette,
      DashboardTile tile, OverviewCard card) {
    final f = frame,
        h = history,
        t = f?.tactical,
        travel = f?.travel ?? exampleTrip;
    final speeds = travel?.speeds;
    final perf = performance;
    Future<void> update({int? seconds, PerformanceMetric? metric}) async {
      if (view == null) return;
      final ok =
          await view!.updateCard(tile.id, seconds: seconds, metric: metric);
      if (!ok && context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('卡片设置保存失败')));
      }
    }

    void changeRange(int seconds) => unawaited(update(seconds: seconds));
    final personal = person == null
        ? null
        : _PersonalPanel(palette, person!, timeline, performance);
    final system = f?.systems == null
        ? null
        : _SystemPanel(palette, f!, controls: controls);
    // Variable-length lists scroll inside their reserved space. Neighboring
    // controls keep their positions even as equipment or event counts change.
    Widget? scroll(Widget? child) => child == null
        ? null
        : LayoutBuilder(
            builder: (_, size) => SingleChildScrollView(
                primary: false,
                child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: size.maxHeight),
                    child: child)));
    return switch (card) {
      OverviewCard.identity => scroll(personal?._identity()),
      OverviewCard.vitals => scroll(personal?._vitals()),
      OverviewCard.environment => scroll(personal?._environment()),
      OverviewCard.mission => scroll(personal?._mission()),
      OverviewCard.events =>
        timeline == null ? null : scroll(_RecentEvents(timeline!)),
      OverviewCard.session => perf?.game == null
          ? null
          : scroll(_PersonalPanel._session(palette, perf!)),
      OverviewCard.flightMain => f == null || h == null
          ? null
          : _FlightMain(f, h, tile.seconds, changeRange, stale: stale),
      OverviewCard.instruments => f == null || h == null
          ? null
          : _flightInstruments(palette, f, h, controls),
      OverviewCard.jumpSpeed => speeds == null
          ? null
          : _Panel(child: _QuantumSpeedPanel(speeds, travel!.meters != null)),
      OverviewCard.status => f?.systems == null
          ? null
          : _FlightStatus(palette, f!, controls: controls),
      OverviewCard.boost => f?.boost == null
          ? null
          : _Panel(child: Center(child: _BoostBar(f?.boost, stale: stale))),
      OverviewCard.faces =>
        f == null ? null : _Panel(child: _shieldFaces(palette, f)),
      OverviewCard.resources => f == null || h == null
          ? null
          : _Panel(child: _Resources(palette, f, h)),
      OverviewCard.travel => travel == null
          ? null
          : _Panel(child: _QuantumPanel(palette, travel, f?.quantum)),
      OverviewCard.signals => f == null || h == null
          ? null
          : scroll(_TacticalPanel(palette, f, h, controls)._signals()),
      OverviewCard.countermeasures => f == null || h == null
          ? null
          : _TacticalPanel(palette, f, h, controls)
              ._countermeasures(f.tactical, false),
      OverviewCard.weapons =>
        t?.weapons == null ? null : scroll(_Weapons(t!, false)),
      OverviewCard.defense =>
        f == null || h == null ? null : scroll(_Defense(f, h, false)),
      OverviewCard.settings =>
        t == null || t.settings.isEmpty && t.turretNightVision == null
            ? null
            : scroll(_WeaponSettings(t, controls)),
      OverviewCard.power => system?._powerCard(fill: true),
      OverviewCard.hull => scroll(system?._hullCard()),
      OverviewCard.assists => scroll(system?._assistCard()),
      OverviewCard.assistGrid => system?._assistGrid(),
      OverviewCard.commands => scroll(_QuickCommands(controls)),
      OverviewCard.performanceSummary =>
        _PerformancePanel._summary(palette, perf),
      OverviewCard.performance => perf?.debug == null
          ? null
          : scroll(_PerformancePanel(perf, tile.performanceMetric, tile.seconds,
                  (metric) => unawaited(update(metric: metric)), changeRange)
              ._chart(context, plotHeight: 180)),
      OverviewCard.rendering => perf?.debug == null
          ? null
          : scroll(_PerformancePanel._rendering(palette, perf!)),
      OverviewCard.server => perf?.debug?.hasServer() != true
          ? null
          : scroll(_PerformancePanel._server(palette, perf!)),
      OverviewCard.network => performance?.debug?.hasNetwork() != true
          ? null
          : scroll(_PerformancePanel._network(palette, performance)),
    };
  }

  Widget _chart(_DashboardPalette palette, DashboardTile tile) {
    final f = frame, h = history, q = f?.travel;
    final automatic = tile.spec.source == OverviewChart.automatic;
    if (automatic && q != null && q.phase != QuantumPhase.cooldown) {
      return _Panel(child: _QuantumPanel(palette, q, f?.quantum));
    }
    final metrics = automatic
        ? [
            switch (h?.metric) {
              FlightMetric.radarAltitude => Reading.radar,
              FlightMetric.altitude => Reading.altitude,
              _ => Reading.speed,
            }
          ]
        : tile.metrics;
    final lines = <_MetricLine>[];
    for (final metric in metrics) {
      // Switch the whole window when the height reference changes.
      final r = metric == Reading.height
          ? (f?.radarAltitude != null ? Reading.radar : Reading.altitude)
          : metric;
      final samples =
          h?.overview.window(r, tile.seconds) ?? const <MetricPoint>[];
      lines.add(_MetricLine(metric, _values.display(r), samples));
    }
    return _MetricChart(lines, tile.seconds);
  }
}

class _OverviewButton extends StatelessWidget {
  const _OverviewButton(this.spec, this.frame, this.controls);
  final ComponentSpec spec;
  final FlightTelemetry? frame;
  final SystemControls? controls;
  @override
  Widget build(BuildContext context) {
    final palette = _DashboardPalette.of(context);
    final c = controls;
    final action = spec.source;
    final busy = c?.busy(action) ?? false;
    bool? state;
    Future<String?> Function()? send;
    switch (action) {
      case QuickAction a:
        if (frame?.systems != null && c != null && c.canRun(a)) {
          send = () => c.run(a);
        }
      case SystemControl a:
        final data = frame?.systems;
        final current = data == null ? null : a.value(data);
        state = current;
        if (current != null && c != null && c.available(a, current)) {
          send = () => c.request(a, current);
        }
      case WeaponSetting a:
        final current = frame?.tactical.settings[a];
        state = current;
        if (current != null && c != null && c.canToggle(a, current)) {
          send = () => c.toggleWeapon(a, current);
        }
    }
    final accent = send == null
        ? palette.muted
        : action == QuickAction.power
            ? palette.danger
            : palette.accent;
    return _Panel(
        padding: EdgeInsets.zero,
        child: Material(
            type: MaterialType.transparency,
            child: InkWell(
                key: ValueKey(action),
                splashFactory: InkRipple.splashFactory,
                overlayColor: _commandOverlay(accent),
                borderRadius: BorderRadius.circular(16),
                onTap: busy || send == null
                    ? null
                    : () => _showCommandResult(context, send!()),
                child: Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          if (busy)
                            const _Working()
                          else if (action is QuickAction)
                            Icon(
                                action == QuickAction.power
                                    ? Icons.power_settings_new
                                    : Icons.touch_app_outlined,
                                color: accent)
                          else if (state != null)
                            _ControlSwitch(state)
                          else
                            Text('—',
                                style: palette.type(17, color: palette.muted)),
                          const SizedBox(height: 5),
                          Flexible(
                              child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(spec.label,
                                      style: palette.type(15, color: accent)))),
                        ])))));
  }
}
