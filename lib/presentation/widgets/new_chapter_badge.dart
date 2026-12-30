import 'package:flutter/material.dart';

/// Insignia compacta para indicar capítulos nuevos sin leer.
class NewChapterBadge extends StatelessWidget {
  const NewChapterBadge({super.key, required this.count, this.compact = false});

  final int count;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    if (count <= 0) return const SizedBox.shrink();
    final label = count > 1 ? (compact ? '$count' : '$count nuevos') : 'Nuevo';
    return Container(
      padding: EdgeInsets.symmetric(horizontal: compact ? 6 : 8, vertical: 3),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(999),
        boxShadow: [
          BoxShadow(color: Colors.black.withValues(alpha: 0.28), blurRadius: 8),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.new_releases_outlined,
            size: compact ? 11 : 12,
            color: Colors.white,
          ),
          if (!compact) const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: compact ? 9.5 : 10,
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );
  }
}
