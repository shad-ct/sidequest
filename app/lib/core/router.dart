import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/adventures/adventure_detail_screen.dart';
import '../features/adventures/adventures_screen.dart';
import '../features/auth/auth_screen.dart';
import '../features/collection/collection_screen.dart';
import '../features/conversation/companion_screen.dart';
import '../features/explore/explore_screen.dart';
import '../features/home/home_screen.dart';
import '../features/onboarding/onboarding_screen.dart';
import '../features/profile/avatar_screen.dart';
import '../features/profile/friends_screen.dart';
import '../features/profile/packs_screen.dart';
import '../features/profile/privacy_screen.dart';
import '../features/profile/profile_screen.dart';
import '../features/quests/mission_detail_screen.dart';
import '../features/quests/quests_screen.dart';
import '../features/shell/shell_scaffold.dart';
import '../features/stories/stories_screen.dart';
import '../state/settings.dart';

final routerProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    initialLocation: '/home',
    redirect: (context, state) {
      final onboarded = ref.read(settingsProvider).onboarded;
      final atOnboarding = state.matchedLocation == '/onboarding';
      if (!onboarded && !atOnboarding) return '/onboarding';
      if (onboarded && atOnboarding) return '/home';
      return null;
    },
    routes: [
      GoRoute(path: '/onboarding', builder: (c, s) => const OnboardingScreen()),
      StatefulShellRoute.indexedStack(
        builder: (c, s, shell) => ShellScaffold(navigationShell: shell),
        branches: [
          StatefulShellBranch(routes: [GoRoute(path: '/home', builder: (c, s) => const HomeScreen())]),
          StatefulShellBranch(routes: [GoRoute(path: '/explore', builder: (c, s) => const ExploreScreen())]),
          StatefulShellBranch(routes: [GoRoute(path: '/quests', builder: (c, s) => QuestsScreen(initialTab: s.uri.queryParameters['tab']))]),
          StatefulShellBranch(routes: [GoRoute(path: '/collection', builder: (c, s) => const CollectionScreen())]),
          StatefulShellBranch(routes: [GoRoute(path: '/profile', builder: (c, s) => const ProfileScreen())]),
        ],
      ),
      GoRoute(path: '/mission/:id', builder: (c, s) => MissionDetailScreen(missionId: s.pathParameters['id']!)),
      GoRoute(path: '/companion', builder: (c, s) => const CompanionScreen()),
      GoRoute(path: '/adventures', builder: (c, s) => const AdventuresScreen()),
      GoRoute(path: '/adventures/:id', builder: (c, s) => AdventureDetailScreen(adventureId: s.pathParameters['id']!)),
      GoRoute(path: '/stories', builder: (c, s) => const StoriesScreen()),
      GoRoute(path: '/auth', builder: (c, s) => const AuthScreen()),
      GoRoute(path: '/friends', builder: (c, s) => const FriendsScreen()),
      GoRoute(path: '/privacy', builder: (c, s) => const PrivacyScreen()),
      GoRoute(path: '/avatar', builder: (c, s) => const AvatarScreen()),
      GoRoute(path: '/packs', builder: (c, s) => const PacksScreen()),
    ],
  );
});
