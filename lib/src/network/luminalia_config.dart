import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/rsi_session_service.dart';

class LuminaliaConfig {
  static const _url =
      'https://image.biaoju.site/starcitizen/events/luminalia.json';
  static const _cacheKey = 'vip.kirakira.luminalia.config';
  static const _cacheLifetime = Duration(hours: 24);

  final bool enabled;
  final String title;
  final Uri page;
  final String anchor;
  final DateTime startTime;
  final DateTime endTime;

  LuminaliaConfig._(this.enabled, this.title, this.page, this.anchor,
      this.startTime, this.endTime);

  Uri get calendarUrl => anchor.isEmpty ? page : page.replace(fragment: anchor);

  bool isActive(DateTime now) =>
      enabled && !now.isBefore(startTime) && now.isBefore(endTime);

  factory LuminaliaConfig.fromJson(Map<String, dynamic> json) {
    final enabled = json['enabled'];
    final title = json['title'];
    final url = json['url'];
    final anchor = json['anchor'] ?? '';
    if (enabled is! bool ||
        title is! String ||
        title.trim().isEmpty ||
        url is! String ||
        anchor is! String) {
      throw const FormatException('光灯节活动配置不完整');
    }
    final page = Uri.parse(url);
    if (page.scheme != 'https' ||
        page.host != RsiSessionService.origin.host ||
        page.port != 443 ||
        page.userInfo.isNotEmpty ||
        page.hasFragment) {
      throw const FormatException('光灯节活动地址无效');
    }
    final start = _utcTime(json['startTime']);
    final end = _utcTime(json['endTime']);
    if (!start.isBefore(end)) {
      throw const FormatException('光灯节活动时间范围无效');
    }
    return LuminaliaConfig._(enabled, title.trim(), page, anchor, start, end);
  }

  static DateTime _utcTime(Object? value) {
    if (value is! String || !value.endsWith('Z')) {
      throw const FormatException('光灯节时间须为 UTC 格式');
    }
    final time = DateTime.parse(value);
    // DateTime.parse normalizes invalid dates such as February 30.
    if (!value.startsWith(time.toIso8601String().substring(0, 19))) {
      throw const FormatException('光灯节日期无效');
    }
    return time;
  }

  static Future<String> _download() async {
    final client = Dio(BaseOptions(
      responseType: ResponseType.plain,
      followRedirects: false,
      headers: {'Cache-Control': 'no-cache'},
    ));
    try {
      final response =
          await client.get<String>(_url).timeout(const Duration(seconds: 3));
      return response.data!;
    } finally {
      client.close(force: true);
    }
  }

  static Future<LuminaliaConfig?> load({
    Future<String> Function() fetch = _download,
    DateTime Function() now = DateTime.now,
  }) async {
    final String body;
    final LuminaliaConfig config;
    try {
      body = await fetch();
      config = LuminaliaConfig.fromJson(jsonDecode(body));
    } catch (_) {
      return _readCache(now());
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
          _cacheKey,
          jsonEncode({
            'savedAt': now().toUtc().toIso8601String(),
            'body': body,
          }));
    } catch (_) {
      // A valid online response takes precedence even if storage is unavailable.
    }
    return config;
  }

  static Future<LuminaliaConfig?> _readCache(DateTime now) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_cacheKey);
      if (raw == null) return null;
      final cache = jsonDecode(raw);
      final age = now.difference(DateTime.parse(cache['savedAt']));
      if (age.isNegative || age >= _cacheLifetime) return null;
      return LuminaliaConfig.fromJson(jsonDecode(cache['body']));
    } catch (_) {
      return null;
    }
  }
}
