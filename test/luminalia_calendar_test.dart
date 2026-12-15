import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:refuge_next/src/network/graphql/luminalia.dart';

void main() {
  test('immediately reads back redeemed status after the claim', () async {
    final calls = <String>[];
    expect(
        await confirmCalendarGift(
          submit: () async {
            calls.add('submit');
          },
          onConfirming: () => calls.add('confirming'),
          isRedeemed: () async {
            calls.add('read');
            return true;
          },
        ),
        isTrue);
    expect(calls, ['submit', 'confirming', 'read']);
  });

  test(
      'recovers a lost acknowledgement and a delayed update without resubmitting',
      () async {
    int writes = 0, reads = 0;
    expect(
        await confirmCalendarGift(
          submit: () async {
            writes++;
            throw DioException(requestOptions: RequestOptions());
          },
          onConfirming: () {},
          isRedeemed: () async => ++reads == 2,
        ),
        isTrue);
    expect(writes, 1);
    expect(reads, 2);
  });

  test('a successful submission alone does not confirm receipt', () async {
    int reads = 0;
    expect(
        await confirmCalendarGift(
          submit: () async {},
          onConfirming: () {},
          isRedeemed: () async {
            reads++;
            return false;
          },
        ),
        isFalse);
    expect(reads, 3);
  });

  test('reads the official content URL and the ordered reward widget settings',
      () {
    final contentUrl =
        'https://robertsspaceindustries.com/alexandria/html/example';
    String page(String url) =>
        "<script data-platform-client-props='${jsonEncode({
              'routerParams': {
                'props': {
                  'content': {'htmlUrl': url}
                }
              }
            })}'></script>";
    expect(luminaliaContentUrl(page(contentUrl)).toString(), contentUrl);
    expect(() => luminaliaContentUrl(page('https://example.com/calendar')),
        throwsFormatException);
    final settings = parseLuminaliaWidget(
        '<section><rsi-store-component name="RewardsWidget" data-rewards="json://{&quot;rewardsToken&quot;:&quot;test&quot;,&quot;items&quot;:[{&quot;slug&quot;:&quot;a&quot;},{&quot;slug&quot;:&quot;b&quot;}]}"></rsi-store-component></section>');
    expect(settings.token, 'test');
    expect(settings.slugs, ['a', 'b']);
  });

  test(
      'uses official day order and availability, including unnamed and claimed gifts',
      () {
    Map entry(String slug,
            {String? name, bool redeemed = false, int start = 10}) =>
        {
          'redeemed': redeemed,
          'reward': {
            'slug': slug,
            'name': name,
            'publishStart': DateTime.utc(2026, 12, start, 16).toIso8601String(),
            'publishEnd': DateTime.utc(2027, 1, 11, 20).toIso8601String()
          }
        };
    final rows = [
      entry('b', name: 'Gift', redeemed: true),
      entry('c', start: 16),
      entry('a')
    ];
    final gifts = availableCalendarGifts(
        ['a', 'b', 'c', 'd'], rows, DateTime.utc(2026, 12, 15));
    expect(gifts.map((g) => g.label), ['第 1 天', '第 2 天 · Gift']);
    expect(gifts.map((g) => g.redeemed), [false, true]);
    final end = DateTime.utc(2027, 1, 11, 20);
    expect(availableCalendarGifts(['a'], rows, end), isEmpty);
  });
}
