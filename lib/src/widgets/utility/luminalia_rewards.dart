import 'dart:async';

import 'package:flutter/material.dart';

import '../../network/graphql/luminalia.dart';
import '../../network/luminalia_config.dart';
import '../webview/rsi_webpage.dart';

class LuminaliaRewards extends StatefulWidget {
  const LuminaliaRewards({
    super.key,
    required this.initialConfig,
    this.now = DateTime.now,
    this.loadCalendar = LuminaliaCalendar.load,
  });

  final Future<LuminaliaConfig?> initialConfig;
  final DateTime Function() now;
  final Future<LuminaliaCalendar> Function(LuminaliaConfig) loadCalendar;

  @override
  State<LuminaliaRewards> createState() => _LuminaliaRewardsState();
}

class _LuminaliaRewardsState extends State<LuminaliaRewards> {
  late final AppLifecycleListener _lifecycle;
  Timer? _deadline;
  LuminaliaConfig? _config;
  Future<LuminaliaCalendar>? _calendar;
  bool _refreshing = false;
  String? _claiming;
  bool _confirming = false;
  String? _notice;
  final Set<String> _received = {};
  final Set<String> _unconfirmed = {};

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _checkDeadline);
    _load(widget.initialConfig);
  }

  @override
  void dispose() {
    _deadline?.cancel();
    _lifecycle.dispose();
    super.dispose();
  }

  void _checkDeadline() {
    _deadline?.cancel();
    final config = _config;
    if (config == null) return;
    final now = widget.now();
    if (!config.isActive(now)) {
      setState(() {
        _config = null;
        _calendar = null;
      });
      return;
    }
    _deadline = Timer(config.endTime.difference(now), _checkDeadline);
  }

  Future<void> _load(Future<LuminaliaConfig?> request) async {
    final config = await request;
    if (!mounted) return;
    setState(() {
      _refreshing = false;
      _notice = null;
      _received.clear();
      _unconfirmed.clear();
      _config = config;
      _calendar = config != null && config.isActive(widget.now())
          ? widget.loadCalendar(config)
          : null;
    });
    _checkDeadline();
  }

  void _refresh() {
    if (_refreshing || _claiming != null) return;
    setState(() => _refreshing = true);
    _load(LuminaliaConfig.load());
  }

  Future<void> _claim(LuminaliaCalendar calendar, CalendarGift gift) async {
    if (_claiming != null) return;
    setState(() {
      _claiming = gift.slug;
      _confirming = false;
      _notice = null;
    });
    try {
      final ok = await calendar.claim(gift.slug, onConfirming: () {
        if (mounted) setState(() => _confirming = true);
      });
      if (!mounted) return;
      setState(() {
        if (ok) {
          _received.add(gift.slug);
        } else {
          _unconfirmed.add(gift.slug);
        }
        _notice = ok ? '${gift.label}领取成功' : '尚未查到这份礼物的领取记录，可稍后刷新';
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _unconfirmed.add(gift.slug);
          _notice = '领取结果待确认，请刷新查看状态';
        });
      }
    } finally {
      if (mounted) setState(() => _claiming = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final config = _config;
    if (config == null || !config.isActive(widget.now())) {
      return const SizedBox.shrink();
    }
    final canInteract = _claiming == null && !_refreshing;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Expanded(
            child: Text(config.title,
                style: Theme.of(context).textTheme.titleMedium)),
        IconButton(
            tooltip: '刷新领奖状态',
            onPressed: canInteract ? _refresh : null,
            icon: const Icon(Icons.refresh)),
      ]),
      FutureBuilder<LuminaliaCalendar>(
        future: _calendar,
        builder: (context, snapshot) {
          if (_refreshing || snapshot.connectionState != ConnectionState.done) {
            return const LinearProgressIndicator();
          }
          final calendar = snapshot.data;
          if (calendar == null) return const Text('日历加载失败，可刷新或前往官网领取。');
          if (calendar.anonymous) return const Text('请先登录 RSI 账号，或前往官网领取。');
          if (calendar.gifts.isEmpty) return const Text('当前没有已开放的礼物。');
          return Column(children: [
            for (final gift in calendar.gifts)
              ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(gift.label),
                  trailing: gift.redeemed || _received.contains(gift.slug)
                      ? const Text('已领取')
                      : TextButton(
                          onPressed:
                              canInteract && !_unconfirmed.contains(gift.slug)
                                  ? () => _claim(calendar, gift)
                                  : null,
                          child: Text(_claiming == gift.slug
                              ? (_confirming ? '确认中…' : '领取中…')
                              : _unconfirmed.contains(gift.slug)
                                  ? '待确认'
                                  : '领取'))),
          ]);
        },
      ),
      if (_notice != null) Text(_notice!),
      Align(
          alignment: Alignment.centerRight,
          child: TextButton(
              onPressed: canInteract
                  ? () async {
                      await openRsiWebview(
                          context: context, url: config.calendarUrl.toString());
                      if (mounted) _refresh();
                    }
                  : null,
              child: const Text('打开官网日历'))),
      const Divider(),
    ]);
  }
}
