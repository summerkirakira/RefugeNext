part of 'flight_page.dart';

class _SystemPanel extends StatelessWidget {
  final _DashboardPalette palette;
  const _SystemPanel(this.palette, this.frame, {this.controls, this.simulate});
  final SystemControls? controls;
  final void Function(SystemControl, bool)? simulate;
  final FlightTelemetry frame;
  SystemTelemetry get data => frame.systems!;

  static const _mainAssists = [
    Assist.coupled,
    Assist.cruise,
    Assist.aim,
    Assist.speed,
    Assist.gravity,
    Assist.gSafe,
    Assist.proximity,
    Assist.landing,
    Assist.stability,
    Assist.wind,
    Assist.core,
    Assist.attitude,
    Assist.course,
    Assist.nightVision,
  ];
  static const _extraAssists = [
    Assist.brakeBoost,
    Assist.boostOverride,
    Assist.scmHud,
    Assist.navHud,
    Assist.labels,
  ];

  Widget _powerCard({bool fill = false}) {
    final powered = data.power.values.where((v) => v).length;
    Widget powerRow(int start) {
      final row = Row(
          crossAxisAlignment:
              fill ? CrossAxisAlignment.stretch : CrossAxisAlignment.center,
          children: [
            for (var j = 0; j < 3; j++) ...[
              if (j > 0) const SizedBox(width: 6),
              Expanded(child: _power(PowerGroup.values[start + j])),
            ],
          ]);
      return fill ? Expanded(child: row) : row;
    }

    return _Panel(
        child: Column(children: [
      _title(Icons.bolt, '系统供电',
          trailing: data.power.isEmpty
              ? null
              : Text('$powered / ${data.power.length} 已供电',
                  style: palette.type(14, color: palette.accent))),
      if (data.power.isEmpty && !fill)
        _empty()
      else ...[
        const SizedBox(height: 9),
        for (var i = 0; i < PowerGroup.values.length; i += 3) ...[
          if (i > 0) const SizedBox(height: 6),
          powerRow(i),
        ],
      ],
    ]));
  }

  Widget _hullCard() {
    return _Panel(
        child: Column(children: [
      _title(Scmdi.ship, '舰体状态'),
      Divider(color: palette.line, height: 14),
      _pair(
          _hull(
              SystemControl.doors,
              '全船舱门',
              data.doorsOpen == true
                  ? MaterialCommunityIcons.door_sliding_open
                  : MaterialCommunityIcons.door_sliding,
              data.doorsOpen == null
                  ? '—'
                  : data.doorsOpen!
                      ? '已打开'
                      : '已关闭',
              data.doorsOpen == true ? palette.warning : palette.muted),
          _hull(
              SystemControl.locks,
              '全船门锁',
              data.locked == false
                  ? Icons.lock_open_outlined
                  : Icons.lock_outline,
              data.locked == null
                  ? '—'
                  : data.locked!
                      ? '已锁定'
                      : '已解锁',
              data.locked == true
                  ? palette.ready
                  : data.locked == false
                      ? palette.warning
                      : palette.muted)),
      _pair(
          _hull(
              SystemControl.lights,
              '外灯',
              data.lights ? Scmdi.lights : Scmdi.lightsOff,
              data.lights ? '开启' : '关闭',
              data.lights ? palette.accent : palette.muted),
          _deployment(SystemControl.transformation, '变形', Icons.unfold_more,
              data.transformation)),
      _pair(
          _deployment(
              SystemControl.gear,
              '起落架',
              switch (data.gear) {
                Deployment.retracted ||
                Deployment.retracting =>
                  Scmdi.landingGearUp,
                _ => Scmdi.landingGearDown,
              },
              data.gear),
          _deployment(
              SystemControl.vtol,
              'VTOL',
              switch (data.vtol) {
                Deployment.retracted || Deployment.retracting => Scmdi.vtolOff,
                _ => Scmdi.vtol,
              },
              data.vtol)),
    ]));
  }

  Widget _assistCard() {
    return _Panel(
        child: Column(children: [
      _title(Icons.tune, '飞行辅助'),
      if (data.assists.isEmpty)
        _empty()
      else ...[
        Divider(color: palette.line, height: 14),
        for (var i = 0; i < _mainAssists.length; i += 2)
          _pair(_assist(_mainAssists[i]), _assist(_mainAssists[i + 1])),
        Divider(color: palette.line, height: 12),
        _ExtraSettings(data),
      ],
    ]));
  }

  // Coupled and cruise already have controls in the adjacent flight status bar.
  static const _gridAssists = [
    (Assist.speed, Assist.gravity),
    (Assist.gSafe, Assist.wind),
    (Assist.nightVision, Assist.aim),
    (Assist.proximity, Assist.landing),
    (Assist.stability, Assist.core),
    (Assist.attitude, Assist.course),
  ];

  Widget _assistGrid() => _Panel(
          child: Column(children: [
        _title(Icons.tune, '飞行辅助'),
        Divider(color: palette.line, height: 12),
        for (final (left, right) in _gridAssists)
          Expanded(
              child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                Expanded(child: _assist(left)),
                VerticalDivider(
                    width: 22, indent: 7, endIndent: 7, color: palette.line),
                Expanded(child: _assist(right)),
              ])),
      ]));

  @override
  Widget build(BuildContext context) => controls == null
      ? _panel()
      : ListenableBuilder(listenable: controls!, builder: (_, __) => _panel());

  Widget _panel() {
    const gap = SizedBox(height: 9);
    return SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: 12),
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _SourceCard(OverviewCard.commands, _QuickCommands(controls)),
          gap,
          _SourceCard(OverviewCard.power, _powerCard()),
          gap,
          _SourceCard(OverviewCard.hull, _hullCard()),
          gap,
          _SourceCard(OverviewCard.assists, _assistCard()),
        ]));
  }

  Widget _title(IconData icon, String label, {Widget? trailing}) =>
      Row(children: [
        Icon(icon, size: 21, color: palette.accent),
        const SizedBox(width: 6),
        Expanded(child: Text(label, style: palette.type(16))),
        if (trailing != null) trailing,
      ]);

  Widget _empty() => Padding(
      padding: const EdgeInsets.only(top: 14, bottom: 6),
      child: Text('暂无数据', style: palette.type(14, color: palette.muted)));

  Widget _power(PowerGroup group) {
    final state = data.power[group];
    final on = state == true;
    final icon = switch (group) {
      PowerGroup.reactor => Scmdi.powerPlant,
      PowerGroup.engines => Scmdi.thrusters,
      PowerGroup.weapons => Scmdi.weapons,
      PowerGroup.coolers => Scmdi.cooler,
      PowerGroup.lifeSupport => MaterialCommunityIcons.heart_pulse,
      PowerGroup.gravity => Icons.vertical_align_bottom,
      PowerGroup.sensors => Scmdi.radar,
      PowerGroup.shieldGenerators => _shieldIcon(frame),
      PowerGroup.shieldEmitters => Icons.sensors,
    };
    final color = on ? palette.accent : palette.muted;
    return _control(
        SystemControl.byPower[group],
        (enabled, busy) => Ink(
            padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 5),
            decoration: BoxDecoration(
                border: Border.all(
                    color: enabled
                        ? palette.accent.withValues(alpha: .55)
                        : Colors.transparent),
                color: color.withValues(alpha: on ? .075 : .06),
                borderRadius: BorderRadius.circular(10)),
            child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(children: [
                  if (busy)
                    const _Working()
                  else
                    Icon(icon, color: color, size: 22),
                  const SizedBox(width: 6),
                  Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(group.label,
                            style: palette.type(13,
                                color: on ? palette.ink : palette.muted)),
                        const SizedBox(height: 3),
                        Text(
                            state == null
                                ? '—'
                                : on
                                    ? '已供电'
                                    : '已关闭',
                            style: palette.type(11,
                                color: on ? palette.ready : palette.muted)),
                      ]),
                ]))));
  }

  Widget _deployment(SystemControl control, String label, IconData icon,
          Deployment? value) =>
      _hull(
          control,
          label,
          icon,
          value?.label ?? '—',
          value?.moving == true
              ? palette.warning
              : value == Deployment.deployed
                  ? palette.accent
                  : palette.muted);

  Widget _hull(SystemControl control, String label, IconData icon, String value,
          Color color) =>
      _control(
          control,
          (enabled, busy) => _reading(palette, label, value,
              icon: icon,
              color: color,
              interactive: enabled,
              trailing: busy ? const _Working() : null));

  Widget _control(SystemControl? control,
          Widget Function(bool enabled, bool busy) child) =>
      _systemToggle(control, data, controls, simulate, child);

  Widget _pair(Widget a, Widget b) => Row(children: [
        Expanded(child: a),
        SizedBox(
            width: 22,
            height: 16,
            child: VerticalDivider(width: 1, color: palette.line)),
        Expanded(child: b),
      ]);

  Widget _assist(Assist assist) {
    final value = data.assists[assist];
    final mismatch = value != null && value.enabled != value.active;
    Widget reading(bool canTap, bool busy) {
      final row = _reading(palette, assist.label, value?.label ?? '—',
          color: value?.enabled == true ? palette.ready : palette.muted,
          icon: mismatch ? Icons.info_outline : null,
          trailing: busy
              ? const _Working()
              : canTap && value != null
                  ? _ControlSwitch(value.enabled)
                  : null);
      if (!mismatch) return row;
      return Tooltip(message: value.enabled ? '待生效' : '仍在生效', child: row);
    }

    final control = SystemControl.byAssist[assist];
    return control == null ? reading(false, false) : _control(control, reading);
  }

  static Widget _reading(_DashboardPalette palette, String label, String value,
          {required Color color,
          IconData? icon,
          bool interactive = false,
          Widget? trailing}) =>
      Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(children: [
            if (icon != null) ...[
              Icon(icon,
                  size: 17,
                  color: interactive ? palette.accent : palette.muted),
              const SizedBox(width: 5)
            ],
            Expanded(
                child: FittedBox(
                    alignment: Alignment.centerLeft,
                    fit: BoxFit.scaleDown,
                    child: Text(label, style: palette.type(14)))),
            const SizedBox(width: 4),
            trailing ?? Text(value, style: palette.type(13, color: color)),
          ]));
}

Widget _systemToggle(
    SystemControl? control,
    SystemTelemetry? data,
    SystemControls? controls,
    void Function(SystemControl, bool)? simulate,
    Widget Function(bool enabled, bool busy) child) {
  final current = data == null ? null : control?.value(data);
  final busy = control != null && (controls?.busy(control) ?? false);
  final enabled = control != null &&
      current != null &&
      !busy &&
      (simulate != null || (controls?.available(control, current) ?? false));
  return Material(
      type: MaterialType.transparency,
      child: Builder(
          builder: (context) => InkWell(
                key: control == null ? null : ValueKey(control),
                borderRadius: BorderRadius.circular(10),
                onTap: !enabled
                    ? null
                    : () async {
                        if (simulate != null) {
                          simulate(control, !current);
                          return;
                        }
                        await _showCommandResult(
                            context, controls!.request(control, current));
                      },
                child: child(enabled, busy),
              )));
}

class _Working extends StatelessWidget {
  const _Working();
  @override
  Widget build(BuildContext context) {
    final palette = _DashboardPalette.of(context);
    return SizedBox.square(
        dimension: 16,
        child: CircularProgressIndicator(
            strokeWidth: 2, color: palette.accent, semanticsLabel: '等待游戏确认'));
  }
}

class _ControlSwitch extends StatelessWidget {
  const _ControlSwitch(this.isOn);
  final bool isOn;
  @override
  Widget build(BuildContext context) {
    final palette = _DashboardPalette.of(context);
    return Semantics(
        toggled: isOn,
        child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            width: 32,
            height: 18,
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(
                color: isOn ? palette.accent : palette.switchOff,
                borderRadius: BorderRadius.circular(10)),
            alignment: isOn ? Alignment.centerRight : Alignment.centerLeft,
            child: Container(
                width: 14,
                decoration: const BoxDecoration(
                    color: Colors.white, shape: BoxShape.circle))));
  }
}

class _ExtraSettings extends StatefulWidget {
  const _ExtraSettings(this.data);
  final SystemTelemetry data;
  @override
  State<_ExtraSettings> createState() => _ExtraSettingsState();
}

class _ExtraSettingsState extends State<_ExtraSettings> {
  bool expanded = false;

  void _toggle() {
    setState(() => expanded = !expanded);
    if (!expanded) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !expanded) return;
      Scrollable.ensureVisible(context,
          alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 200),
          curve: Curves.easeOut);
    });
  }

  @override
  Widget build(BuildContext context) {
    final palette = _DashboardPalette.of(context);
    return Column(children: [
      Semantics(
          button: true,
          expanded: expanded,
          child: Material(
              type: MaterialType.transparency,
              child: InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: _toggle,
                  child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text('加力与抬头显示',
                                style: palette.type(14, color: palette.accent)),
                            const SizedBox(width: 4),
                            Icon(
                                expanded
                                    ? Icons.expand_less
                                    : Icons.expand_more,
                                size: 18,
                                color: palette.accent)
                          ]))))),
      if (expanded)
        for (final assist in _SystemPanel._extraAssists)
          _SystemPanel._reading(
              palette, assist.label, widget.data.assists[assist]?.label ?? '—',
              color: widget.data.assists[assist] == SwitchState.on
                  ? palette.ready
                  : palette.muted),
    ]);
  }
}
