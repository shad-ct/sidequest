import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/cosmetics.dart';
import 'providers.dart';

@immutable
class AppSettings {
  const AppSettings({
    this.onboarded = false,
    this.language = 'en',
    this.themeMode = ThemeMode.dark,
    this.localName = '',
    this.avatar = const AvatarConfig(),
    this.interests = const [],
    this.shareInterests = false,
    this.discoverable = false,
    this.notificationsMuted = false,
    this.serverAchievements = const {},
    this.lastPullAt,
  });

  final bool onboarded;
  final String language;
  final ThemeMode themeMode;
  final String localName;
  final AvatarConfig avatar;
  final List<String> interests;
  final bool shareInterests;
  final bool discoverable;
  final bool notificationsMuted;
  final Set<String> serverAchievements;
  final String? lastPullAt;

  AppSettings copyWith({
    bool? onboarded,
    String? language,
    ThemeMode? themeMode,
    String? localName,
    AvatarConfig? avatar,
    List<String>? interests,
    bool? shareInterests,
    bool? discoverable,
    bool? notificationsMuted,
    Set<String>? serverAchievements,
    String? lastPullAt,
    bool clearLastPull = false,
  }) =>
      AppSettings(
        onboarded: onboarded ?? this.onboarded,
        language: language ?? this.language,
        themeMode: themeMode ?? this.themeMode,
        localName: localName ?? this.localName,
        avatar: avatar ?? this.avatar,
        interests: interests ?? this.interests,
        shareInterests: shareInterests ?? this.shareInterests,
        discoverable: discoverable ?? this.discoverable,
        notificationsMuted: notificationsMuted ?? this.notificationsMuted,
        serverAchievements: serverAchievements ?? this.serverAchievements,
        lastPullAt: clearLastPull ? null : (lastPullAt ?? this.lastPullAt),
      );

  Map<String, dynamic> toJson() => {
        'onboarded': onboarded,
        'language': language,
        'themeMode': themeMode.name,
        'localName': localName,
        'avatar': avatar.toJson(),
        'interests': interests,
        'shareInterests': shareInterests,
        'discoverable': discoverable,
        'notificationsMuted': notificationsMuted,
        'serverAchievements': serverAchievements.toList(),
        'lastPullAt': lastPullAt,
      };

  factory AppSettings.fromJson(Map<String, dynamic> j) => AppSettings(
        onboarded: j['onboarded'] == true,
        language: (j['language'] as String?) ?? 'en',
        themeMode: ThemeMode.values.firstWhere((m) => m.name == j['themeMode'], orElse: () => ThemeMode.dark),
        localName: (j['localName'] as String?) ?? '',
        avatar: AvatarConfig.fromJson(j['avatar'] as Map<String, dynamic>?),
        interests: ((j['interests'] as List?) ?? const []).map((e) => e.toString()).toList(),
        shareInterests: j['shareInterests'] == true,
        discoverable: j['discoverable'] == true,
        notificationsMuted: j['notificationsMuted'] == true,
        serverAchievements: ((j['serverAchievements'] as List?) ?? const []).map((e) => e.toString()).toSet(),
        lastPullAt: j['lastPullAt'] as String?,
      );
}

class SettingsNotifier extends Notifier<AppSettings> {
  static const _key = 'sidequest_settings';

  @override
  AppSettings build() {
    final raw = ref.read(prefsProvider).getString(_key);
    if (raw == null) return const AppSettings();
    try {
      return AppSettings.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return const AppSettings();
    }
  }

  void update(AppSettings Function(AppSettings) change) {
    state = change(state);
    ref.read(prefsProvider).setString(_key, jsonEncode(state.toJson()));
  }
}

final settingsProvider = NotifierProvider<SettingsNotifier, AppSettings>(SettingsNotifier.new);
