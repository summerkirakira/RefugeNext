import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:scmdi/scmdi.dart';

import 'flight_telemetry.dart' show Reading;
import 'performance_telemetry.dart';
import 'system_controls.dart';
import 'tactical_telemetry.dart';

export 'flight_telemetry.dart' show Reading;

enum ComponentGroup {
  personal('个人', Icons.person_outline),
  flight('飞行', Icons.flight),
  ship('舰船', Icons.shield_outlined),
  quantum('量子航行', Icons.rocket_launch_outlined),
  tactical('战术', Icons.gps_fixed),
  systems('系统', Icons.tune),
  performance('性能', Icons.speed),
  chart('曲线', Icons.show_chart),
  control('控制', Icons.touch_app_outlined);

  const ComponentGroup(this.label, this.icon);
  final String label;
  final IconData icon;
}

enum TileSize {
  small('小', 2),
  medium('中', 4),
  large('大', 8),
  full('通栏', 12);

  const TileSize(this.label, this.columns);
  final String label;
  final int columns;
}

enum OverviewChart {
  automatic(null),
  speed(Reading.speed),
  radar(Reading.radar),
  altitude(Reading.altitude),
  shield(Reading.shield),
  travel(Reading.travelSpeed),
  fps(Reading.fps),
  frame(Reading.frame),
  server(Reading.server),
  ping(Reading.ping),
  heart(Reading.heart),
  health(Reading.health),
  oxygen(Reading.oxygen),
  food(Reading.food),
  water(Reading.water),
  height(Reading.height),
  vertical(Reading.vertical),
  g(Reading.g),
  peak(Reading.peak),
  density(Reading.density),
  hull(Reading.hull),
  hydrogen(Reading.hydrogen),
  quantum(Reading.quantum),
  calibration(Reading.calibration),
  distance(Reading.distance),
  decoys(Reading.decoys),
  noise(Reading.noise),
  recovery(Reading.recovery),
  memory(Reading.memory);

  const OverviewChart(this.reading);
  final Reading? reading;
  static final byReading = {
    for (final c in values)
      if (c.reading != null) c.reading!: c
  };
}

enum OverviewCard {
  identity,
  vitals,
  environment,
  mission,
  events,
  boost,
  status,
  faces,
  resources,
  travel,
  signals,
  weapons,
  defense,
  settings,
  power,
  hull,
  assists,
  commands,
  network,
  session,
  flightMain,
  instruments,
  jumpSpeed,
  countermeasures,
  performance,
  rendering,
  server,
  performanceSummary,
  assistGrid
}

/// The persisted key always resolves through this registry, never to a raw SDK action.
class ComponentSpec {
  const ComponentSpec(this.source, this.group, this.label, {this.rows = 1});
  final Enum source;
  final ComponentGroup group;
  final String label;
  final int rows;

  IconData get icon => switch (source) {
        Reading.hydrogen => Icons.water_drop_outlined,
        Reading.quantum => Scmdi.quantumDrive,
        Reading.shield => Scmdi.shields,
        Reading.hull => Scmdi.ship,
        Reading.decoys => Scmdi.shipDecoy,
        Reading.noise => Scmdi.shipNoiseField,
        Reading.heart => Icons.favorite_border,
        Reading.oxygen => Icons.bubble_chart_outlined,
        Reading.food => Icons.restaurant,
        Reading.water => Icons.local_drink_outlined,
        Reading.ping => Icons.wifi_rounded,
        Reading.memory => Icons.memory,
        Reading.speed => Icons.speed,
        Reading.height ||
        Reading.radar ||
        Reading.altitude =>
          Icons.terrain_outlined,
        Reading.vertical => Icons.swap_vert,
        Reading.g || Reading.peak => Icons.gps_fixed,
        Reading.density => Icons.air,
        QuickAction.power => Icons.power_settings_new,
        _ => group.icon,
      };
  bool get chart => source is OverviewChart;
  bool get hasRange =>
      chart ||
      source == OverviewCard.flightMain ||
      source == OverviewCard.performance;
  bool get compact => source is Reading || group == ComponentGroup.control;
  List<TileSize> get sizes => compact
      ? TileSize.values
      : const [TileSize.medium, TileSize.large, TileSize.full];
  String get key => '${switch (source) {
        Reading() => 'value',
        OverviewChart() => 'chart',
        OverviewCard() => 'card',
        QuickAction() => 'quick',
        SystemControl() => 'system',
        WeaponSetting() => 'weapon',
        _ => throw StateError('Unsupported dashboard component')
      }}.${source.name}';
}

abstract final class DashboardWidgetRegistry {
  static final List<ComponentSpec> _cardsAndValues = [
    for (final (source, group, title, rows) in const [
      (OverviewCard.identity, ComponentGroup.personal, '角色信息', 2),
      (OverviewCard.vitals, ComponentGroup.personal, '个人状态', 2),
      (OverviewCard.environment, ComponentGroup.personal, '身体与环境', 3),
      (OverviewCard.mission, ComponentGroup.personal, '追踪任务', 2),
      (OverviewCard.events, ComponentGroup.personal, '最近事件', 2),
      (OverviewCard.session, ComponentGroup.personal, '游戏会话', 2),
      (OverviewCard.status, ComponentGroup.flight, '飞行状态', 1),
      (OverviewCard.flightMain, ComponentGroup.flight, '飞行主图', 3),
      (OverviewCard.instruments, ComponentGroup.flight, '护盾与飞行参数', 2),
      (OverviewCard.boost, ComponentGroup.flight, '加力条', 1),
      (OverviewCard.faces, ComponentGroup.flight, '四向护盾', 2),
      (OverviewCard.resources, ComponentGroup.flight, '资源总览', 2),
      (OverviewCard.travel, ComponentGroup.flight, '量子航行', 3),
      (OverviewCard.jumpSpeed, ComponentGroup.flight, '跃迁速度', 2),
      (OverviewCard.signals, ComponentGroup.tactical, '战术监测', 2),
      (OverviewCard.countermeasures, ComponentGroup.tactical, '对抗措施余量', 1),
      (OverviewCard.weapons, ComponentGroup.tactical, '舰载武器', 3),
      (OverviewCard.defense, ComponentGroup.tactical, '护盾变化与恢复', 3),
      (OverviewCard.settings, ComponentGroup.tactical, '武器设置', 3),
      (OverviewCard.power, ComponentGroup.systems, '系统供电', 3),
      (OverviewCard.hull, ComponentGroup.systems, '舰体状态', 3),
      (OverviewCard.assists, ComponentGroup.systems, '飞行辅助', 5),
      (OverviewCard.assistGrid, ComponentGroup.systems, '飞行辅助 · 精简', 3),
      (OverviewCard.commands, ComponentGroup.systems, '快捷操作', 2),
      (OverviewCard.performance, ComponentGroup.performance, '性能主图', 4),
      (OverviewCard.performanceSummary, ComponentGroup.performance, '性能读数', 1),
      (OverviewCard.rendering, ComponentGroup.performance, '渲染耗时与显存', 2),
      (OverviewCard.server, ComponentGroup.performance, '服务器性能', 2),
      (OverviewCard.network, ComponentGroup.performance, '网络连接', 2),
    ])
      ComponentSpec(source, group, title, rows: rows),
    for (final (source, group, title) in const [
      (Reading.heart, ComponentGroup.personal, '心率'),
      (Reading.health, ComponentGroup.personal, '生命值'),
      (Reading.oxygen, ComponentGroup.personal, '血氧'),
      (Reading.food, ComponentGroup.personal, '饱食度'),
      (Reading.water, ComponentGroup.personal, '水分'),
      (Reading.speed, ComponentGroup.flight, '航速'),
      (Reading.height, ComponentGroup.flight, '高度'),
      (Reading.radar, ComponentGroup.flight, '离地高度'),
      (Reading.altitude, ComponentGroup.flight, '海拔高度'),
      (Reading.vertical, ComponentGroup.flight, '垂直速度'),
      (Reading.g, ComponentGroup.flight, '过载'),
      (Reading.peak, ComponentGroup.flight, '峰值过载'),
      (Reading.density, ComponentGroup.flight, '大气密度'),
      (Reading.shield, ComponentGroup.ship, '总护盾'),
      (Reading.hull, ComponentGroup.ship, '船体'),
      (Reading.hydrogen, ComponentGroup.ship, '氢燃料'),
      (Reading.quantum, ComponentGroup.ship, '量子燃料'),
      (Reading.destination, ComponentGroup.quantum, '跃迁目标'),
      (Reading.calibration, ComponentGroup.quantum, '校准进度'),
      (Reading.distance, ComponentGroup.quantum, '剩余距离'),
      (Reading.arrival, ComponentGroup.quantum, '预计抵达'),
      (Reading.travelSpeed, ComponentGroup.quantum, '跃迁速度'),
      (Reading.decoys, ComponentGroup.tactical, '诱饵弹'),
      (Reading.noise, ComponentGroup.tactical, '噪声弹'),
      (Reading.recovery, ComponentGroup.tactical, '护盾恢复'),
      (Reading.fps, ComponentGroup.performance, '帧率 FPS'),
      (Reading.frame, ComponentGroup.performance, '帧时间'),
      (Reading.server, ComponentGroup.performance, '服务器 FPS'),
      (Reading.ping, ComponentGroup.performance, '延迟'),
      (Reading.memory, ComponentGroup.performance, '显存占用'),
    ])
      ComponentSpec(source, group, title),
  ];
  static final values = {
    for (final spec in _cardsAndValues)
      if (spec.source is Reading) spec.source as Reading: spec
  };
  static final List<ComponentSpec> entries = [
    ..._cardsAndValues,
    for (final chart in OverviewChart.values)
      ComponentSpec(chart, ComponentGroup.chart,
          '${values[chart.reading]?.label ?? "自动航速与高度"}曲线',
          rows: 3),
    for (final item in QuickAction.values)
      ComponentSpec(item, ComponentGroup.control, item.label),
    for (final item in SystemControl.values)
      ComponentSpec(
          item,
          ComponentGroup.control,
          item.assist?.label ??
              item.power?.label ??
              const {
                SystemControl.doors: '全船舱门',
                SystemControl.locks: '全船门锁',
                SystemControl.lights: '外灯',
                SystemControl.gear: '起落架',
                SystemControl.vtol: 'VTOL',
                SystemControl.transformation: '变形'
              }[item]!),
    for (final item in WeaponSetting.values)
      ComponentSpec(item, ComponentGroup.control, item.label),
  ];
  static final byKey = {for (final spec in entries) spec.key: spec};
  static final bySource = {for (final spec in entries) spec.source: spec};
}

class DashboardTile {
  DashboardTile(this.id, this.spec,
      {TileSize? size,
      this.seconds = 60,
      this.performanceMetric = PerformanceMetric.fps,
      List<Reading> comparisons = const []})
      : size = spec.sizes.contains(size) ? size! : spec.sizes.first,
        comparisons = List.unmodifiable(comparisons) {
    if (comparisons.isNotEmpty &&
        (!spec.chart || primary == null || chartError(metrics) != null)) {
      throw ArgumentError('Invalid chart comparison');
    }
  }

  final List<Reading> comparisons;
  Reading? get primary => switch (spec.source) {
        Reading r => r,
        OverviewChart c => c.reading,
        _ => null,
      };
  List<Reading> get metrics => [if (primary != null) primary!, ...comparisons];
  String get label => comparisons.isEmpty
      ? spec.label
      : metrics
          .map((r) => DashboardWidgetRegistry.values[r]!.label)
          .join(' · ');

  static String? chartError(List<Reading> items) {
    if (items.isEmpty) return '请选择指标';
    if (items.length > 4) return '每张曲线卡最多 4 个指标';
    if (items.toSet().length != items.length) return '指标不能重复';
    if (items.any((r) => !OverviewChart.byReading.containsKey(r))) {
      return '部分指标仅支持实时读数';
    }
    if (items.any((r) => r.unit != items.first.unit)) return '请选择单位相同的指标';
    return null;
  }

  factory DashboardTile.plot(int id, List<Reading> items,
      {TileSize? size, int seconds = 60}) {
    final error = chartError(items);
    if (error != null) throw ArgumentError(error);
    final chart = OverviewChart.byReading[items.first]!;
    return DashboardTile(id, DashboardWidgetRegistry.bySource[chart]!,
        size: size, seconds: seconds, comparisons: items.sublist(1));
  }
  final int id;
  final ComponentSpec spec;
  final TileSize size;
  final int seconds;
  final PerformanceMetric performanceMetric;
  int get rows => spec.rows + (spec.chart && size == TileSize.large ? 1 : 0);
  static const ranges = [30, 60, 300];

  DashboardTile configure(
          {TileSize? size,
          OverviewChart? chart,
          int? seconds,
          PerformanceMetric? performanceMetric}) =>
      DashboardTile(
          id, chart == null ? spec : DashboardWidgetRegistry.bySource[chart]!,
          size: size ?? this.size,
          seconds: seconds ?? this.seconds,
          performanceMetric: performanceMetric ?? this.performanceMetric,
          comparisons: chart == null ? comparisons : const []);

  Map<String, Object> toJson() => {
        'id': id,
        'type': spec.key,
        'size': size.name,
        if (spec.hasRange) 'seconds': seconds,
        if (spec.source == OverviewCard.performance)
          'metric': performanceMetric.name,
        if (comparisons.isNotEmpty)
          'compare': comparisons.map((r) => r.name).toList(),
      };
}

class DashboardLayout {
  DashboardLayout(Iterable<DashboardTile> tiles)
      : tiles = List.unmodifiable(tiles);
  final List<DashboardTile> tiles;
  int get nextId =>
      tiles.fold(0, (next, tile) => tile.id >= next ? tile.id + 1 : next);
  static const storageKey = 'refuge.dashboard.layout.v1';
  static final defaults = DashboardLayout([
    for (final (i, item) in const [
      OverviewCard.flightMain,
      OverviewCard.instruments,
      OverviewCard.countermeasures,
      OverviewCard.performanceSummary,
      OverviewCard.power,
      OverviewCard.assistGrid,
      OverviewCard.status,
    ].indexed)
      DashboardTile(i, DashboardWidgetRegistry.bySource[item]!)
  ]);

  String encode() => jsonEncode({'version': 1, 'items': tiles});
  static DashboardLayout decode(String? saved) {
    if (saved == null) return defaults;
    try {
      final doc = jsonDecode(saved) as Map<String, dynamic>;
      if (doc['version'] != 1) return defaults;
      final items = doc['items'] as List;
      final ids = <int>{};
      final tiles = <DashboardTile>[];
      for (final item in items) {
        final spec = DashboardWidgetRegistry.byKey[item['type']];
        if (spec == null) continue;
        final id = item['id'] as int;
        if (id < 0 || !ids.add(id)) return defaults;
        final size =
            spec.sizes.where((s) => s.name == item['size']).firstOrNull;
        final range = item['seconds'];
        final compare = <Reading>[];
        final source = spec.source;
        if (source is OverviewChart &&
            source.reading != null &&
            item['compare'] is List) {
          for (final name in item['compare']) {
            final r = Reading.values.where((r) => r.name == name).firstOrNull;
            if (r != null &&
                DashboardTile.chartError([source.reading!, ...compare, r]) ==
                    null) {
              compare.add(r);
            }
            if (compare.length == 3) break;
          }
        }
        tiles.add(DashboardTile(id, spec,
            comparisons: compare,
            performanceMetric:
                PerformanceMetric.values.asNameMap()[item['metric']] ??
                    PerformanceMetric.fps,
            size: size,
            seconds: range is int && DashboardTile.ranges.contains(range)
                ? range
                : 60));
      }
      return items.isNotEmpty && tiles.isEmpty
          ? defaults
          : DashboardLayout(tiles);
    } on Object {
      return defaults;
    }
  }
}
