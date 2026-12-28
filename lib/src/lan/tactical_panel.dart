part of 'flight_page.dart';

class _TacticalPanel extends StatelessWidget {
  final _DashboardPalette palette;
  const _TacticalPanel(this.palette, this.frame, this.history, this.controls);
  final SystemControls? controls;
  final FlightTelemetry frame;
  final FlightHistory history;

  static const _lampGap = 4.0;

  Widget _signals({double lampHeight = 44}) {
    final data = frame.tactical;
    return _Panel(
        child: Column(children: [
      Row(children: [
        Text('战术监测', style: palette.type(17)),
        const Spacer(),
        Icon(Icons.center_focus_strong, color: palette.accent, size: 18),
        const SizedBox(width: 5),
        Text(data.mode ?? '—', style: palette.type(15, color: palette.accent)),
      ]),
      const SizedBox(height: 8),
      for (final row in [0, 5]) ...[
        if (row > 0) const SizedBox(height: _lampGap),
        Row(children: [
          for (final lamp in Indicator.values.skip(row).take(5))
            Expanded(
                child: _lamp(
                    lamp, data.signals[lamp] ?? Signal.unknown, lampHeight)),
        ]),
      ],
    ]));
  }

  Widget _countermeasures(TacticalTelemetry data, bool tall) => _Panel(
      padding: EdgeInsets.symmetric(horizontal: 14, vertical: tall ? 18 : 10),
      child: Row(children: [
        _counter(Scmdi.shipDecoy, '诱饵弹', data.decoys),
        Container(
            width: 1,
            height: 36,
            color: palette.line,
            margin: const EdgeInsets.symmetric(horizontal: 12)),
        _counter(Scmdi.shipNoiseField, '噪声弹', data.noise),
      ]));

  @override
  Widget build(BuildContext context) {
    final data = frame.tactical;
    final tall = MediaQuery.sizeOf(context).height >= 780;
    const gap = SizedBox(height: 9);
    return LayoutBuilder(builder: (context, constraints) {
      // The header, safe areas and telemetry hint already consume window space.
      final height = constraints.maxHeight;
      final pinSignals = height >= 180;
      final signals = _SourceCard(
          OverviewCard.signals, _signals(lampHeight: height < 240 ? 32 : 44));
      final cards = SingleChildScrollView(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (!pinSignals) signals,
        gap,
        _SourceCard(OverviewCard.countermeasures, _countermeasures(data, tall)),
        gap,
        _SourceCard(OverviewCard.weapons, _Weapons(data, tall)),
        gap,
        _SourceCard(OverviewCard.defense, _Defense(frame, history, tall)),
        if (data.settings.isNotEmpty || data.turretNightVision != null) ...[
          gap,
          _SourceCard(OverviewCard.settings, _WeaponSettings(data, controls))
        ],
        gap,
      ]));
      if (!pinSignals) return cards;
      return Column(children: [signals, Expanded(child: cards)]);
    });
  }

  IconData _alertIcon(Indicator lamp) => switch (lamp) {
        Indicator.missile => Scmdi.missileAlert,
        Indicator.hit => Scmdi.projectileHitAlert,
        Indicator.proximity => Scmdi.proximityAlert,
        Indicator.radar => Scmdi.radarAlert,
        Indicator.shield => Scmdi.shieldsAlert,
        Indicator.weapon => Scmdi.weaponsAlert,
        Indicator.power => Scmdi.powerPlantAlert,
        Indicator.thrust => Scmdi.thrustersAlert,
        Indicator.cooling => Scmdi.coolerAlert,
        Indicator.quantum => Scmdi.quantumDriveAlert,
      };

  Widget _lamp(Indicator lamp, Signal state, double height) {
    final (fg, bg) = switch (state) {
      Signal.major => (Colors.white, palette.alert),
      Signal.minor => (palette.warning, palette.warningSurface),
      Signal.nominal => (palette.muted, palette.nominalSurface),
      _ => (palette.unknown, palette.unknownSurface),
    };
    return Tooltip(
        triggerMode: TooltipTriggerMode.tap,
        message: '${lamp.label} · ${state.label}',
        child: Container(
          height: height,
          margin: const EdgeInsets.symmetric(horizontal: _lampGap / 2),
          alignment: Alignment.center,
          decoration:
              BoxDecoration(color: bg, borderRadius: BorderRadius.circular(8)),
          child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(
                    switch (state) {
                      Signal.nominal => MaterialCommunityIcons.circle_medium,
                      Signal.unknown => Icons.remove,
                      Signal.off => Icons.power_settings_new,
                      Signal.minor || Signal.major => _alertIcon(lamp),
                    },
                    size: 22,
                    color: state == Signal.nominal ? palette.ready : fg),
                const SizedBox(width: 5),
                Text(lamp.label, style: palette.type(14, color: fg)),
              ])),
        ));
  }

  Widget _counter(IconData icon, String label, int? count) => Expanded(
        child: Row(children: [
          Icon(icon, color: palette.accent, size: 23),
          const SizedBox(width: 5),
          Text(label, style: palette.type(14, color: palette.muted)),
          const SizedBox(width: 4),
          Expanded(
              child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: Text(count?.toString() ?? '—',
                      style: palette.type(32,
                          weight: FontWeight.w800,
                          color: count == 0 ? palette.danger : palette.ink)))),
        ]),
      );
}

class _Weapons extends StatelessWidget {
  const _Weapons(this.data, this.tall);
  final bool tall;
  final TacticalTelemetry data;
  @override
  Widget build(BuildContext context) {
    final palette = _DashboardPalette.of(context);
    final guns = data.weapons;
    final ready = guns?.where((g) => g.powered && g.ready).length;
    return _Panel(
        child: Column(children: [
      Row(children: [
        Text('舰载武器', style: palette.type(17)),
        const SizedBox(width: 10),
        if (data.preset != null)
          Expanded(
              child: Text(data.preset!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: palette.type(13, color: palette.muted)))
        else
          const Spacer(),
        if (guns != null && guns.isNotEmpty)
          Text('就绪  $ready / ${guns.length}',
              style: palette.type(15, color: palette.accent)),
      ]),
      if (guns == null || guns.isEmpty)
        Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: Text(guns == null ? '暂无武器数据' : '暂无武器',
                style: palette.type(14, color: palette.muted)))
      else
        for (final (i, gun) in guns.indexed) ...[
          Divider(color: palette.line, height: tall ? 28 : 18),
          Row(children: [
            Text((i + 1).toString().padLeft(2, '0'),
                style: palette.type(14, color: palette.muted)),
            const SizedBox(width: 10),
            Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  Tooltip(
                      message: gun.name,
                      child: Text(
                          gun.name.isEmpty
                              ? '未命名武器'
                              : GameItemTranslationRepo()
                                  .getWeaponName(gun.name),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: palette.type(15))),
                  const SizedBox(height: 4),
                  FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Icon(Icons.bolt_rounded,
                            size: 15,
                            color:
                                gun.powered ? palette.accent : palette.muted),
                        Text(gun.powered ? '已供电' : '未供电',
                            style: palette.type(12, color: palette.muted)),
                        if (gun.selected)
                          Text('  ·  当前编组',
                              style: palette.type(12, color: palette.accent)),
                      ])),
                ])),
            const SizedBox(width: 4),
            _status(palette, gun),
          ]),
        ],
    ]));
  }

  Widget _status(_DashboardPalette palette, WeaponReading gun) {
    final (label, color) = !gun.powered
        ? ('离线', palette.muted)
        : gun.ready
            ? ('已就绪', palette.ready)
            : ('未就绪', palette.warning);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
          color: color.withValues(alpha: .09),
          borderRadius: BorderRadius.circular(8)),
      child: Text(label, style: palette.type(13, color: color)),
    );
  }
}

class _Defense extends StatelessWidget {
  const _Defense(this.frame, this.history, this.tall);
  final bool tall;
  final FlightTelemetry frame;
  final FlightHistory history;

  String _percent(double? n) => n == null ? '—' : '${(100 * n).round()}%';
  @override
  Widget build(BuildContext context) {
    final palette = _DashboardPalette.of(context);
    final recovery = history.shieldRecovery;
    const seconds = 30;
    final spots = [
      for (final (x, y) in history.shieldWindow(seconds))
        y == null ? FlSpot.nullSpot : FlSpot(x, y)
    ];
    return _Panel(
        child: Column(children: [
      Row(children: [
        Text('护盾变化', style: palette.type(17)),
        const SizedBox(width: 8),
        Text(_percent(frame.shieldLevel),
            style: palette.type(17, color: palette.accent)),
        const Spacer(),
        Text('船体  ${_percent(frame.hull)}', style: palette.type(15)),
      ]),
      const SizedBox(height: 10),
      SizedBox(
          height: tall ? 172 : 132,
          child: Row(children: [
            Expanded(flex: 9, child: _shieldFaces(palette, frame)),
            Container(
                width: 1,
                color: palette.line,
                margin:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4)),
            Expanded(
                flex: 11,
                child: Column(children: [
                  Expanded(
                      child: spots.isEmpty
                          ? Center(
                              child: Text('—',
                                  style:
                                      palette.type(13, color: palette.muted)))
                          : LineChart(
                              LineChartData(
                                minX: 0,
                                maxX: seconds.toDouble(),
                                minY: 0,
                                maxY: 1,
                                titlesData: const FlTitlesData(show: false),
                                lineTouchData:
                                    const LineTouchData(enabled: false),
                                borderData: FlBorderData(show: false),
                                gridData: FlGridData(
                                    drawVerticalLine: false,
                                    horizontalInterval: .25,
                                    getDrawingHorizontalLine: (_) => FlLine(
                                        color: palette.line, strokeWidth: 1)),
                                lineBarsData: [
                                  LineChartBarData(
                                    spots: spots,
                                    color: palette.curve,
                                    barWidth: 2.5,
                                    dotData: FlDotData(
                                        checkToShowDot: (spot, bar) =>
                                            spot == spots.last),
                                    belowBarData: BarAreaData(
                                        show: true,
                                        gradient: LinearGradient(
                                            begin: Alignment.topCenter,
                                            end: Alignment.bottomCenter,
                                            colors: [
                                              palette.curve
                                                  .withValues(alpha: .28),
                                              palette.curve
                                                  .withValues(alpha: .02)
                                            ])),
                                  )
                                ],
                              ),
                              duration: Duration.zero)),
                  const SizedBox(height: 7),
                  Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('−30秒',
                            style: palette.type(12, color: palette.muted)),
                        Text('现在',
                            style: palette.type(12, color: palette.muted)),
                      ]),
                ])),
          ])),
      const SizedBox(height: 9),
      Row(children: [
        Text('护盾恢复', style: palette.type(13, color: palette.muted)),
        const SizedBox(width: 8),
        Expanded(
            child: FittedBox(
                alignment: Alignment.centerRight,
                fit: BoxFit.scaleDown,
                child: Text(
                    frame.shieldLevel == 1
                        ? '已充满'
                        : recovery == null
                            ? '—'
                            : '+${(recovery.fractionPerSecond * 100).toStringAsFixed(2)}%/秒  ·  约 ${_durationText(recovery.secondsLeft)}充满',
                    style: palette.type(14,
                        color:
                            recovery == null ? palette.muted : palette.ready))))
      ]),
    ]));
  }
}
