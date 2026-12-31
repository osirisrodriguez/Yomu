import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/app_providers.dart';

/// Interruptor del modo sin internet.
class OfflineModeSwitch extends ConsumerWidget {
  const OfflineModeSwitch({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final enabled = ref.watch(
      settingsProvider.select((item) => item.offlineMode),
    );
    return SwitchListTile(
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(24)),
      ),
      secondary: Icon(enabled ? Icons.wifi_off_rounded : Icons.wifi_rounded),
      title: const Text('Modo sin internet'),
      subtitle: Text(
        enabled
            ? 'Activado: sólo ves tus mangas importados.'
            : 'Actívalo para ver sólo tus mangas importados.',
      ),
      value: enabled,
      onChanged: ref.read(settingsProvider.notifier).setOfflineMode,
    );
  }
}
