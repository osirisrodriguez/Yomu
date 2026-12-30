import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../screens/detail_screen.dart';
import '../screens/explore_screen.dart';
import '../screens/extensions_screen.dart';
import '../screens/home_screen.dart';
import '../screens/library_screen.dart';
import '../screens/local_library_screen.dart';
import '../screens/reader_screen.dart';
import '../screens/root_shell.dart';
import '../screens/settings_screen.dart';
import '../providers/app_providers.dart';
import '../providers/explore_controller.dart';

final _rootNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'root');

final routerProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    navigatorKey: _rootNavigatorKey,
    initialLocation: '/',
    routes: [
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return RootShell(navigationShell: navigationShell);
        },
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/',
                builder: (context, state) => const HomeScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/explore',
                builder: (context, state) => ExploreScreen(
                  initialQuery: state.uri.queryParameters['q'],
                  initialSource: state.uri.queryParameters['source'],
                  initialLanguage: state.uri.queryParameters['lang'],
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/library',
                builder: (context, state) => const LibraryScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/settings',
                builder: (context, state) => const SettingsScreen(),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: '/manga/:id',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) {
          final id = state.pathParameters['id'] ?? '';
          return DetailScreen(mangaId: id);
        },
      ),
      GoRoute(
        path: '/explore/adult',
        parentNavigatorKey: _rootNavigatorKey,
        redirect: (context, state) {
          final settings = ref.read(settingsProvider);
          if (!settings.ageConfirmed || !settings.adultSectionUnlocked) {
            return '/explore';
          }
          return null;
        },
        builder: (context, state) => ExploreScreen(
          section: ExploreSection.adult,
          initialQuery: state.uri.queryParameters['q'],
          initialSource: state.uri.queryParameters['source'],
          initialLanguage: state.uri.queryParameters['lang'],
        ),
      ),
      GoRoute(
        path: '/local',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const LocalLibraryScreen(),
      ),
      GoRoute(
        path: '/extensions',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const ExtensionsScreen(),
      ),
      GoRoute(
        path: '/extensions/adult',
        parentNavigatorKey: _rootNavigatorKey,
        redirect: (context, state) {
          final settings = ref.read(settingsProvider);
          if (!settings.ageConfirmed || !settings.adultSectionUnlocked) {
            return '/settings';
          }
          return null;
        },
        builder: (context, state) => const ExtensionsScreen(),
      ),
      GoRoute(
        path: '/manga/:id/read/:chapterId',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) {
          final mangaId = state.pathParameters['id'] ?? '';
          final chapterId = state.pathParameters['chapterId'] ?? '';
          return ReaderScreen(
            key: ValueKey('$mangaId/$chapterId'),
            mangaId: mangaId,
            chapterId: chapterId,
            language: state.uri.queryParameters['lang'],
          );
        },
      ),
    ],
    errorBuilder: (context, state) => Scaffold(
      appBar: AppBar(title: const Text('Yomu')),
      body: Center(child: Text('Ruta no encontrada: ${state.uri}')),
    ),
  );
});
