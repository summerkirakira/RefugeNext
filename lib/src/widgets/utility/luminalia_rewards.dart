import 'package:flutter/material.dart';

import '../../network/graphql/luminalia.dart';
import '../webview/rsi_webpage.dart';

class LuminaliaRewards extends StatefulWidget {
  const LuminaliaRewards({super.key});

  @override
  State<LuminaliaRewards> createState() => _LuminaliaRewardsState();
}

class _LuminaliaRewardsState extends State<LuminaliaRewards> {
  late Future<LuminaliaCalendar> _calendar = LuminaliaCalendar.load();
  String? _claiming;
  String? _notice;
  final Set<String> _received = {};
  final Set<String> _unconfirmed = {};

  void _refresh() {
    setState(() {
      _notice = null;
      _received.clear();
      _unconfirmed.clear();
      _calendar = LuminaliaCalendar.load();
    });
  }

  Future<void> _claim(LuminaliaCalendar calendar, CalendarGift gift) async {
    if (_claiming != null) return;
    setState(() {
      _claiming = gift.slug;
      _notice = null;
    });
    try {
      final ok = await calendar.claim(gift.slug);
      if (!mounted) return;
      setState(() {
        if (ok) {
          _received.add(gift.slug);
        } else {
          _unconfirmed.add(gift.slug);
        }
        _notice = ok ? '${gift.label}领取成功' : '官网未确认领取，请刷新查看状态';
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
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Expanded(
            child: Text('2956 光灯节',
                style: Theme.of(context).textTheme.titleMedium)),
        IconButton(
            tooltip: '刷新领奖状态',
            onPressed: _claiming == null ? _refresh : null,
            icon: const Icon(Icons.refresh)),
      ]),
      FutureBuilder<LuminaliaCalendar>(
        future: _calendar,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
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
                          onPressed: _claiming == null &&
                                  !_unconfirmed.contains(gift.slug)
                              ? () => _claim(calendar, gift)
                              : null,
                          child: Text(_claiming == gift.slug
                              ? '领取中…'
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
              onPressed: _claiming == null
                  ? () async {
                      await openRsiWebview(
                          context: context, url: '$luminaliaPage#e9d7babe');
                      if (mounted) _refresh();
                    }
                  : null,
              child: const Text('打开官网日历'))),
      const Divider(),
    ]);
  }
}
