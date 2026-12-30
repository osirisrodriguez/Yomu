import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../providers/app_providers.dart';
import '../providers/updates_provider.dart';
import '../widgets/age_gate_dialog.dart';
import '../widgets/liquid_glass.dart';

/// Contenedor de las cuatro pestañas principales con NavigationBar.
class RootShell extends ConsumerStatefulWidget {
  const RootShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  @override
  ConsumerState<RootShell> createState() => _RootShellState();
}

class _RootShellState extends ConsumerState<RootShell> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final settings = ref.read(settingsProvider);
      if (!settings.ageGateShown) {
        showAgeGateDialog(context, ref);
      }
    });
  }

  Future<void> _openAdultExplore() async {
    widget.navigationShell.goBranch(1);
    final settings = ref.read(settingsProvider);
    if (!settings.ageConfirmed) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Confirma tu mayoría de edad en Ajustes para abrir la sección +18.',
          ),
        ),
      );
      return;
    }
    if (!settings.adultSectionUnlocked) {
      await ref.read(settingsProvider.notifier).setAdultSectionUnlocked(true);
    }
    if (!mounted) return;
    context.push('/explore/adult');
  }

  @override
  Widget build(BuildContext context) {
    final updateCount =
        ref.watch(mangaUpdatesProvider).valueOrNull?.length ?? 0;
    return Scaffold(
      backgroundColor: Colors.transparent,
      extendBody: true,
      body: widget.navigationShell,
      bottomNavigationBar: GlassNavigationBar(
        selectedIndex: widget.navigationShell.currentIndex,
        onSelected: (index) {
          widget.navigationShell.goBranch(
            index,
            initialLocation: index == widget.navigationShell.currentIndex,
          );
        },
        destinations: [
          const GlassNavDestination(
            icon: Icons.home_outlined,
            selectedIcon: Icons.home_rounded,
            label: 'Inicio',
          ),
          GlassNavDestination(
            icon: Icons.explore_outlined,
            selectedIcon: Icons.explore_rounded,
            label: 'Explorar',
            onDoubleTap: _openAdultExplore,
          ),
          GlassNavDestination(
            icon: Icons.collections_bookmark_outlined,
            selectedIcon: Icons.collections_bookmark_rounded,
            label: 'Biblioteca',
            badgeCount: updateCount,
            onDoubleTap: () {
              widget.navigationShell.goBranch(2);
              final notifier = ref.read(libraryHiddenOnlyProvider.notifier);
              notifier.state = !notifier.state;
            },
          ),
          const GlassNavDestination(
            icon: Icons.settings_outlined,
            selectedIcon: Icons.settings_rounded,
            label: 'Ajustes',
          ),
        ],
      ),
    );
  }
}
