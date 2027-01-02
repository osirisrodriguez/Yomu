import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/app_providers.dart';

/// Aviso de mayoría de edad del primer arranque.
Future<void> showAgeGateDialog(BuildContext context, WidgetRef ref) async {
  final confirmed = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) {
      return AlertDialog(
        icon: const Icon(Icons.shield_outlined, size: 34),
        title: const Text('Contenido para adultos'),
        content: const Text(
          'Yomu puede mostrar manga con clasificación erótica o pornográfica. '
          'Si confirmas que eres mayor de 18 años, se mostrarán todas las '
          'clasificaciones. Puedes cambiarlo en Ajustes.\n\n'
          'Si eliges continuar en modo seguro, sólo se mostrará contenido '
          'seguro y sugerente.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Continuar en modo seguro'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Confirmo que soy mayor de 18 años'),
          ),
        ],
      );
    },
  );

  await ref
      .read(settingsProvider.notifier)
      .completeAgeGate(confirmed: confirmed ?? false);
}
