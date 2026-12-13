import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/cosmetics.dart';
import '../../core/theme.dart';
import '../../state/settings.dart';
import '../../widgets/common.dart';

class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});
  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final _pc = PageController();
  final _name = TextEditingController();
  int _page = 0;
  String _lang = 'en';
  String _style = 'explorer';

  @override
  void dispose() {
    _pc.dispose();
    _name.dispose();
    super.dispose();
  }

  void _finish() {
    ref.read(settingsProvider.notifier).update((s) => s.copyWith(
          onboarded: true,
          language: _lang,
          localName: _name.text.trim(),
          avatar: s.avatar.copyWith(style: _style),
        ));
    context.go('/home');
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final pages = <Widget>[
      _Page(emoji: '🗺️', title: 'SIDEQUEST', body: 'Collect experiences. Not followers.\n\nReal-world missions that give you a reason to explore, get curious and talk to people, at your own pace.'),
      const _Page(emoji: '🎒', title: 'How it works', body: '1. Pick a mission\n2. Put your phone away and go\n3. Come back and collect the experience\n\nEvery mission works offline.'),
      const _Page(
        emoji: '🛡️',
        title: 'You are in control',
        body: '• Works fully offline, no account needed\n'
            '• Nobody can see you unless you turn on discoverability\n'
            '• Only your rough area (about 1 km), never your exact spot\n'
            '• Both people must say yes before any encounter\n'
            '• Skip anything, anytime. Breaks are never punished.',
      ),
      ListView(padding: const EdgeInsets.all(28), children: [
        const SizedBox(height: 24),
        Center(child: AvatarBadge(avatar: AvatarConfig(style: _style), size: 104)),
        const SizedBox(height: 24),
        Text('Make it yours', style: t.headlineSmall, textAlign: TextAlign.center),
        const SizedBox(height: 20),
        TextField(controller: _name, maxLength: 24, decoration: const InputDecoration(labelText: 'What should we call you? (optional)', border: OutlineInputBorder())),
        const SizedBox(height: 8),
        Text('Language', style: t.titleSmall),
        const SizedBox(height: 8),
        SegmentedButton<String>(
          segments: const [ButtonSegment(value: 'en', label: Text('English')), ButtonSegment(value: 'ml', label: Text('മലയാളം'))],
          selected: {_lang},
          onSelectionChanged: (v) => setState(() => _lang = v.first),
        ),
        const SizedBox(height: 20),
        Text('Pick your adventurer', style: t.titleSmall),
        const SizedBox(height: 8),
        Wrap(spacing: 10, runSpacing: 10, children: [
          for (final o in avatarStyles.where((o) => o.level == 1))
            ChoiceChip(label: Text('${o.glyph} ${o.label}'), selected: _style == o.id, onSelected: (_) => setState(() => _style = o.id)),
        ]),
      ]),
    ];

    return Scaffold(
      body: SafeArea(
        child: Column(children: [
          Expanded(child: PageView(controller: _pc, onPageChanged: (i) => setState(() => _page = i), children: pages)),
          Padding(
            padding: const EdgeInsets.all(20),
            child: Row(children: [
              for (var i = 0; i < pages.length; i++)
                AnimatedContainer(
                  duration: const Duration(milliseconds: 250),
                  margin: const EdgeInsets.only(right: 6),
                  width: i == _page ? 22 : 8,
                  height: 8,
                  decoration: BoxDecoration(color: i == _page ? SQColors.amber : Colors.white24, borderRadius: BorderRadius.circular(8)),
                ),
              const Spacer(),
              FilledButton(
                onPressed: _page == pages.length - 1
                    ? _finish
                    : () => _pc.nextPage(duration: const Duration(milliseconds: 300), curve: Curves.easeOut),
                child: Text(_page == pages.length - 1 ? 'Start as guest' : 'Next'),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _Page extends StatelessWidget {
  const _Page({required this.emoji, required this.title, required this.body});
  final String emoji, title, body;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.all(32),
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        Text(emoji, style: const TextStyle(fontSize: 84)),
        const SizedBox(height: 24),
        Text(title, style: t.headlineMedium?.copyWith(fontWeight: FontWeight.w900), textAlign: TextAlign.center),
        const SizedBox(height: 16),
        Text(body, style: t.bodyLarge?.copyWith(height: 1.5), textAlign: TextAlign.center),
      ]),
    );
  }
}
