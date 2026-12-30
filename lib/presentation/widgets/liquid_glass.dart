import 'dart:ui';

import 'package:flutter/material.dart';

/// Fondo ambiental con degradados suaves y halos de color.
class LiquidGlassBackground extends StatelessWidget {
  const LiquidGlassBackground({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: const Color(0xFF04100B),
      child: Stack(
        fit: StackFit.expand,
        children: [
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color(0xFF071A12),
                  Color(0xFF082117),
                  Color(0xFF06160F),
                  Color(0xFF030B08),
                ],
                stops: [0, 0.32, 0.68, 1],
              ),
            ),
          ),
          const Positioned(
            top: -170,
            left: -140,
            child: _GlowBlob(
              size: 500,
              colors: [Color(0x7734D399), Color(0x0034D399)],
            ),
          ),
          const Positioned(
            top: 180,
            right: -180,
            child: _GlowBlob(
              size: 470,
              colors: [Color(0x552DD4BF), Color(0x002DD4BF)],
            ),
          ),
          const Positioned(
            bottom: -240,
            left: -120,
            child: _GlowBlob(
              size: 560,
              colors: [Color(0x4422C55E), Color(0x0022C55E)],
            ),
          ),
          const Positioned(
            bottom: 90,
            right: -80,
            child: _GlowBlob(
              size: 320,
              colors: [Color(0x336EE7B7), Color(0x006EE7B7)],
            ),
          ),
          const IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.centerRight,
                  colors: [Color(0x0AFFFFFF), Color(0x00FFFFFF)],
                ),
              ),
            ),
          ),
          child,
        ],
      ),
    );
  }
}

class _GlowBlob extends StatelessWidget {
  const _GlowBlob({required this.size, required this.colors});

  final double size;
  final List<Color> colors;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(colors: colors),
        ),
      ),
    );
  }
}

/// Superficie translúcida con desenfoque, borde luminoso y sombra suave.
class GlassSurface extends StatelessWidget {
  const GlassSurface({
    super.key,
    required this.child,
    this.padding = EdgeInsets.zero,
    this.margin = EdgeInsets.zero,
    this.borderRadius = const BorderRadius.all(Radius.circular(24)),
    this.blurSigma = 18,
    this.tint,
    this.shadow = true,
    this.borderColor,
    this.borderWidth = 1,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry margin;
  final BorderRadius borderRadius;
  final double blurSigma;
  final Color? tint;
  final bool shadow;
  final Color? borderColor;
  final double borderWidth;

  @override
  Widget build(BuildContext context) {
    final base = tint ?? const Color(0xFF4ADE80);
    final content = Container(
      padding: padding,
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            base.withValues(alpha: tint == null ? 0.13 : 0.20),
            base.withValues(alpha: tint == null ? 0.045 : 0.09),
            Colors.white.withValues(alpha: 0.018),
          ],
          stops: const [0, 0.55, 1],
        ),
        border: Border.all(
          color: borderColor ?? base.withValues(alpha: 0.20),
          width: borderWidth,
        ),
      ),
      child: child,
    );

    Widget surface = ClipRRect(
      borderRadius: borderRadius,
      child: blurSigma > 0
          ? BackdropFilter(
              filter: ImageFilter.blur(sigmaX: blurSigma, sigmaY: blurSigma),
              child: content,
            )
          : content,
    );

    return Container(
      margin: margin,
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        boxShadow: shadow
            ? [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.34),
                  blurRadius: 28,
                  offset: const Offset(0, 14),
                ),
                BoxShadow(
                  color: base.withValues(alpha: 0.06),
                  blurRadius: 18,
                  offset: const Offset(0, 2),
                ),
              ]
            : null,
      ),
      child: surface,
    );
  }
}

/// Botón circular con acabado de cristal.
class GlassIconButton extends StatelessWidget {
  const GlassIconButton({
    super.key,
    required this.icon,
    this.onPressed,
    this.tooltip,
    this.color,
  });

  final IconData icon;
  final VoidCallback? onPressed;
  final String? tooltip;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      icon: Icon(icon, size: 21, color: color ?? Colors.white),
      style: ButtonStyle(
        foregroundColor: const WidgetStatePropertyAll(Colors.white),
        backgroundColor: WidgetStatePropertyAll(
          const Color(0xFF4ADE80).withValues(alpha: 0.10),
        ),
        overlayColor: WidgetStatePropertyAll(
          const Color(0xFF4ADE80).withValues(alpha: 0.16),
        ),
        side: WidgetStatePropertyAll(
          BorderSide(color: const Color(0xFF4ADE80).withValues(alpha: 0.22)),
        ),
        shape: const WidgetStatePropertyAll(CircleBorder()),
      ),
    );
  }
}

/// Barra superior con fondo de cristal que respeta el área segura.
class GlassAppBar extends StatelessWidget implements PreferredSizeWidget {
  const GlassAppBar({
    super.key,
    this.title,
    this.actions,
    this.bottom,
    this.leading,
    this.automaticallyImplyLeading = true,
  });

  final Widget? title;
  final List<Widget>? actions;
  final PreferredSizeWidget? bottom;
  final Widget? leading;
  final bool automaticallyImplyLeading;

  @override
  Size get preferredSize =>
      Size.fromHeight(kToolbarHeight + (bottom?.preferredSize.height ?? 0));

  @override
  Widget build(BuildContext context) {
    return AppBar(
      title: title,
      actions: actions,
      bottom: bottom,
      leading: leading,
      automaticallyImplyLeading: automaticallyImplyLeading,
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      foregroundColor: Colors.white,
      flexibleSpace: ClipRect(
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  const Color(0xFF34D399).withValues(alpha: 0.10),
                  const Color(0xFF34D399).withValues(alpha: 0.025),
                ],
              ),
              border: Border(
                bottom: BorderSide(
                  color: const Color(0xFF34D399).withValues(alpha: 0.16),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class GlassNavDestination {
  const GlassNavDestination({
    required this.icon,
    required this.selectedIcon,
    required this.label,
    this.badgeCount = 0,
    this.onDoubleTap,
  });

  final IconData icon;
  final IconData selectedIcon;
  final String label;
  final int badgeCount;

  /// Acción adicional al hacer doble toque sobre este destino.
  final VoidCallback? onDoubleTap;
}

/// Navegación inferior flotante de cristal.
class GlassNavigationBar extends StatelessWidget {
  const GlassNavigationBar({
    super.key,
    required this.destinations,
    required this.selectedIndex,
    required this.onSelected,
  });

  final List<GlassNavDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: GlassSurface(
        padding: const EdgeInsets.all(6),
        borderRadius: const BorderRadius.all(Radius.circular(30)),
        blurSigma: 30,
        child: Row(
          children: [
            for (var index = 0; index < destinations.length; index++)
              Expanded(
                child: _GlassNavItem(
                  destination: destinations[index],
                  selected: index == selectedIndex,
                  onTap: () => onSelected(index),
                  onDoubleTap: destinations[index].onDoubleTap,
                  accent: theme.colorScheme.primary,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _GlassNavItem extends StatelessWidget {
  const _GlassNavItem({
    required this.destination,
    required this.selected,
    required this.onTap,
    required this.accent,
    this.onDoubleTap,
  });

  final GlassNavDestination destination;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback? onDoubleTap;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: destination.label,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          onDoubleTap: onDoubleTap,
          borderRadius: const BorderRadius.all(Radius.circular(24)),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            padding: const EdgeInsets.symmetric(vertical: 9),
            decoration: BoxDecoration(
              borderRadius: const BorderRadius.all(Radius.circular(24)),
              gradient: selected
                  ? LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        accent.withValues(alpha: 0.38),
                        accent.withValues(alpha: 0.16),
                      ],
                    )
                  : null,
              border: Border.all(
                color: selected
                    ? Colors.white.withValues(alpha: 0.22)
                    : Colors.transparent,
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Icon(
                      selected ? destination.selectedIcon : destination.icon,
                      size: 21,
                      color: selected ? Colors.white : Colors.white54,
                    ),
                    if (destination.badgeCount > 0)
                      Positioned(
                        top: -5,
                        right: -9,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 1,
                          ),
                          constraints: const BoxConstraints(minWidth: 15),
                          decoration: BoxDecoration(
                            color: Colors.redAccent,
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: const Color(0xFF06120D),
                              width: 1.4,
                            ),
                          ),
                          child: Text(
                            destination.badgeCount > 99
                                ? '99+'
                                : '${destination.badgeCount}',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 8.5,
                              height: 1.2,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  destination.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: selected ? Colors.white : Colors.white54,
                    letterSpacing: -0.1,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
