import 'package:flutter/material.dart';

/// Purely cosmetic unlocks by level. Mirrors backend/src/lib/cosmetics.ts. No purchases.
class CosmeticOption {
  const CosmeticOption(this.id, this.level, this.label, {this.glyph = '', this.colors = const []});
  final String id;
  final int level;
  final String label;
  final String glyph;
  final List<Color> colors;
}

const avatarStyles = [
  CosmeticOption('explorer', 1, 'Explorer', glyph: '🧭'),
  CosmeticOption('scout', 1, 'Scout', glyph: '🦊'),
  CosmeticOption('dreamer', 1, 'Dreamer', glyph: '🌙'),
  CosmeticOption('sage', 3, 'Sage', glyph: '🦉'),
  CosmeticOption('voyager', 5, 'Voyager', glyph: '🐋'),
  CosmeticOption('legend', 8, 'Legend', glyph: '🐉'),
];
const avatarOutfits = [
  CosmeticOption('basic', 1, 'Basic', colors: [Color(0x55FFFFFF)]),
  CosmeticOption('hoodie', 2, 'Hoodie', colors: [Color(0xFF4FD1C5)]),
  CosmeticOption('cloak', 4, 'Cloak', colors: [Color(0xFF9F7AEA)]),
  CosmeticOption('starlight', 6, 'Starlight', colors: [Color(0xFFFFB547)]),
];
const avatarAccessories = [
  CosmeticOption('none', 1, 'None'),
  CosmeticOption('cap', 2, 'Cap', glyph: '🧢'),
  CosmeticOption('headphones', 3, 'Headphones', glyph: '🎧'),
  CosmeticOption('lantern', 4, 'Lantern', glyph: '🏮'),
  CosmeticOption('map', 5, 'Map', glyph: '🗺️'),
  CosmeticOption('crown', 10, 'Crown', glyph: '👑'),
];
const avatarBackgrounds = [
  CosmeticOption('dusk', 1, 'Dusk', colors: [Color(0xFF3B2F63), Color(0xFFFF7A59)]),
  CosmeticOption('forest', 2, 'Forest', colors: [Color(0xFF1F4037), Color(0xFF99F2C8)]),
  CosmeticOption('ocean', 3, 'Ocean', colors: [Color(0xFF0F2027), Color(0xFF4FD1C5)]),
  CosmeticOption('ember', 5, 'Ember', colors: [Color(0xFF7F1D1D), Color(0xFFFFB547)]),
  CosmeticOption('aurora', 7, 'Aurora', colors: [Color(0xFF0B1220), Color(0xFF9F7AEA), Color(0xFF4FD1C5)]),
];

CosmeticOption _find(List<CosmeticOption> list, String id) => list.firstWhere((o) => o.id == id, orElse: () => list.first);

class AvatarConfig {
  const AvatarConfig({this.style = 'explorer', this.outfit = 'basic', this.accessory = 'none', this.background = 'dusk'});
  final String style, outfit, accessory, background;

  CosmeticOption get styleOption => _find(avatarStyles, style);
  CosmeticOption get outfitOption => _find(avatarOutfits, outfit);
  CosmeticOption get accessoryOption => _find(avatarAccessories, accessory);
  CosmeticOption get backgroundOption => _find(avatarBackgrounds, background);

  AvatarConfig copyWith({String? style, String? outfit, String? accessory, String? background}) => AvatarConfig(
        style: style ?? this.style,
        outfit: outfit ?? this.outfit,
        accessory: accessory ?? this.accessory,
        background: background ?? this.background,
      );

  Map<String, dynamic> toJson() => {'style': style, 'outfit': outfit, 'accessory': accessory, 'background': background};

  factory AvatarConfig.fromJson(Map<String, dynamic>? j) => AvatarConfig(
        style: (j?['style'] as String?) ?? 'explorer',
        outfit: (j?['outfit'] as String?) ?? 'basic',
        accessory: (j?['accessory'] as String?) ?? 'none',
        background: (j?['background'] as String?) ?? 'dusk',
      );
}
