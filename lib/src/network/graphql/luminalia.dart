import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:html/parser.dart' as html;

import '../api_service.dart';

const luminaliaPage =
    'https://robertsspaceindustries.com/en/comm-link/transmission/21461-Luminalia-2956';

bool luminaliaSeason(DateTime now) =>
    !now.isBefore(DateTime.utc(2026, 12, 10, 16)) &&
    now.isBefore(DateTime.utc(2027, 1, 11, 20));

Uri luminaliaContentUrl(String page) {
  final props = html
      .parse(page)
      .querySelector('[data-platform-client-props]')
      ?.attributes['data-platform-client-props'];
  final data = jsonDecode(props ?? '');
  final uri =
      Uri.parse(data['routerParams']['props']['content']['htmlUrl'] as String);
  if (uri.origin != Uri.parse(luminaliaPage).origin ||
      !uri.path.startsWith('/alexandria/html/')) {
    throw const FormatException('无法识别活动页');
  }
  return uri;
}

typedef CalendarSettings = ({String token, List<String> slugs});

CalendarSettings parseLuminaliaWidget(String markup) {
  final raw = html
      .parseFragment(markup)
      .querySelector('rsi-store-component[name="RewardsWidget"]')
      ?.attributes['data-rewards'];
  if (raw == null || !raw.startsWith('json://')) {
    throw const FormatException('未找到官方日历');
  }
  final data = jsonDecode(raw.substring(7));
  final token = data['rewardsToken'] as String;
  final slugs = [
    for (final item in data['items'] as List) item['slug'] as String
  ];
  if (token.isEmpty ||
      slugs.isEmpty ||
      slugs.any((s) => s.isEmpty) ||
      slugs.toSet().length != slugs.length) {
    throw const FormatException('官方日历信息不完整');
  }
  return (token: token, slugs: slugs);
}

const _statusQuery = r'''
query LuminaliaCalendar($query: GetRewardsInput!) {
  account { isAnonymous }
  rewardBundle { getRewards(query: $query) { redeemed reward { slug name publishStart publishEnd } } }
}''';
const _claimMutation = r'''
mutation LuminaliaGift($token: String!, $rewardSlug: String!) {
  rewardBundle { redeemReward(token: $token, rewardSlug: $rewardSlug) { success code } }
}''';

typedef CalendarGift = ({String slug, String label, bool redeemed});

List<CalendarGift> availableCalendarGifts(
    List<String> slugs, List results, DateTime now) {
  final bySlug = {for (final entry in results) entry['reward']['slug']: entry};
  final gifts = <CalendarGift>[];
  for (final (index, slug) in slugs.indexed) {
    final entry = bySlug[slug];
    if (entry == null) continue;
    final reward = entry['reward'];
    final start = DateTime.parse(reward['publishStart'] as String);
    final end = DateTime.parse(reward['publishEnd'] as String);
    if (now.isBefore(start) || !now.isBefore(end)) continue;
    final name = (reward['name'] as String?)?.trim() ?? '';
    final day = '第 ${index + 1} 天';
    gifts.add((
      slug: slug,
      label: name.isEmpty ? day : '$day · $name',
      redeemed: entry['redeemed'] as bool
    ));
  }
  return gifts;
}

class LuminaliaCalendar {
  final CalendarSettings settings;
  final int generation;
  final bool anonymous;
  final List<CalendarGift> gifts;

  LuminaliaCalendar._(
      this.settings, this.generation, this.anonymous, this.gifts);

  static Future<LuminaliaCalendar> load() async {
    final public = Dio(BaseOptions(
        responseType: ResponseType.plain,
        connectTimeout: const Duration(seconds: 12),
        receiveTimeout: const Duration(seconds: 15)));
    try {
      final page = await public.get<String>(luminaliaPage);
      final content =
          await public.getUri<String>(luminaliaContentUrl(page.data!));
      final settings = parseLuminaliaWidget(content.data!);
      final api = RsiApiClient();
      final generation = api.session.generation;
      final response = await api.graphql(data: {
        'query': _statusQuery,
        'variables': {
          'query': {'slugs': settings.slugs}
        }
      });
      final data = response.data['data'];
      final gifts = availableCalendarGifts(settings.slugs,
          data['rewardBundle']['getRewards'] as List, DateTime.now());
      api.session.assertGeneration(generation);
      return LuminaliaCalendar._(
          settings, generation, data['account']['isAnonymous'] as bool, gifts);
    } finally {
      public.close();
    }
  }

  Future<bool> claim(String slug) async {
    final api = RsiApiClient();
    api.session.assertGeneration(generation);
    if (anonymous || !gifts.any((g) => g.slug == slug && !g.redeemed)) {
      return false;
    }
    final response = await api.graphql(data: {
      'query': _claimMutation,
      'variables': {'token': settings.token, 'rewardSlug': slug}
    });
    return response.data['data']?['rewardBundle']?['redeemReward']
            ?['success'] ==
        true;
  }
}
