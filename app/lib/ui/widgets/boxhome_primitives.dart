import 'package:material_ui/material_ui.dart';

import '../../core/theme/boxhome_tokens.dart';

String formatShortDateIso(String? iso) {
  if (iso == null || iso.trim().isEmpty) return '—';
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})T(\d{2}:\d{2})').firstMatch(iso);
  if (m == null) return iso;
  return '${m.group(3)}/${m.group(2)}/${m.group(1)} · ${m.group(4)}';
}

enum BoxHomeButtonVariant {
  primary,
  dark,
  outline,
  dangerOutline,
  danger,
  emerald,
}

class BoxHomeButton extends StatelessWidget {
  const BoxHomeButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.variant = BoxHomeButtonVariant.outline,
    this.small = false,
    this.leadingIcon,
    this.expandWidth = false,
    this.tooltip,
  });

  final String label;
  final VoidCallback? onPressed;
  final BoxHomeButtonVariant variant;
  final bool small;
  final IconData? leadingIcon;
  final bool expandWidth;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final (bg, fg, border) = switch (variant) {
      BoxHomeButtonVariant.primary => (
        BoxHomeTokens.amber600,
        Colors.white,
        Colors.transparent,
      ),
      BoxHomeButtonVariant.dark => (
        BoxHomeTokens.inkSurface,
        Colors.white,
        Colors.transparent,
      ),
      BoxHomeButtonVariant.outline => (
        BoxHomeTokens.surface,
        BoxHomeTokens.slate800,
        BoxHomeTokens.slate300,
      ),
      BoxHomeButtonVariant.dangerOutline => (
        BoxHomeTokens.surface,
        BoxHomeTokens.red600,
        BoxHomeTokens.red200,
      ),
      BoxHomeButtonVariant.danger => (
        BoxHomeTokens.red600,
        Colors.white,
        Colors.transparent,
      ),
      BoxHomeButtonVariant.emerald => (
        BoxHomeTokens.emerald600,
        Colors.white,
        Colors.transparent,
      ),
    };

    final radius = small ? BoxHomeTokens.radiusSm : BoxHomeTokens.radiusBtn;
    final pad = small
        ? const EdgeInsets.symmetric(horizontal: 11, vertical: 7)
        : const EdgeInsets.symmetric(horizontal: 15, vertical: 10);

    Widget btn = Opacity(
      opacity: onPressed == null ? 0.48 : 1.0,
      child: Material(
        color: bg,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radius),
          side: BorderSide(color: border),
        ),
        child: InkWell(
          onTap: onPressed,
          borderRadius: BorderRadius.circular(radius),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: small ? 34 : 38),
            child: Padding(
              padding: pad,
              child: Row(
                mainAxisSize: expandWidth ? MainAxisSize.max : MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (leadingIcon != null) ...[
                    Icon(leadingIcon, size: small ? 15 : 16, color: fg),
                    const SizedBox(width: 6),
                  ],
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: BoxHomeTokens.fontSans,
                        fontSize: small ? 12.5 : 13.5,
                        fontWeight: FontWeight.w600,
                        color: fg,
                        height: 1.2,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    if (expandWidth) {
      btn = SizedBox(width: double.infinity, child: btn);
    }
    if (tooltip != null && tooltip!.isNotEmpty) {
      btn = Tooltip(message: tooltip!, child: btn);
    }
    return btn;
  }
}

/// Botón cuadrado compacto (`34×34`) para el ícono de papelera en tarjetas.
class BoxHomeTrashIconButton extends StatelessWidget {
  const BoxHomeTrashIconButton({
    super.key,
    required this.onPressed,
    required this.tooltip,
  });

  final VoidCallback? onPressed;
  final String tooltip;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: BoxHomeTokens.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(BoxHomeTokens.radiusSm),
          side: BorderSide(color: BoxHomeTokens.red200),
        ),
        child: InkWell(
          onTap: onPressed,
          borderRadius: BorderRadius.circular(BoxHomeTokens.radiusSm),
          child: SizedBox(
            width: 34,
            height: 34,
            child: Icon(
              Icons.delete_outline_rounded,
              size: 18,
              color: BoxHomeTokens.red600,
            ),
          ),
        ),
      ),
    );
  }
}

enum BoxHomePillTone { id, slate, sky, emerald, danger }

class BoxHomePill extends StatelessWidget {
  const BoxHomePill({
    super.key,
    required this.text,
    this.tone = BoxHomePillTone.slate,
    this.leadingIcon,
    this.onTap,
  });

  final String text;
  final BoxHomePillTone tone;
  final IconData? leadingIcon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final (bg, fg, border, isMono) = switch (tone) {
      BoxHomePillTone.id => (
        BoxHomeTokens.amber100,
        BoxHomeTokens.amber700,
        BoxHomeTokens.amber300,
        true,
      ),
      BoxHomePillTone.slate => (
        BoxHomeTokens.slate100,
        BoxHomeTokens.slate700,
        BoxHomeTokens.slate200,
        false,
      ),
      BoxHomePillTone.sky => (
        BoxHomeTokens.sky50,
        BoxHomeTokens.sky700,
        BoxHomeTokens.sky200,
        false,
      ),
      BoxHomePillTone.emerald => (
        BoxHomeTokens.emerald50,
        BoxHomeTokens.emerald700,
        BoxHomeTokens.emerald200,
        false,
      ),
      BoxHomePillTone.danger => (
        BoxHomeTokens.red50,
        BoxHomeTokens.red700,
        BoxHomeTokens.red200,
        false,
      ),
    };

    final content = Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(BoxHomeTokens.radiusPill),
        border: Border.all(color: border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (leadingIcon != null) ...[
            Icon(leadingIcon, size: 13, color: fg),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: isMono
                    ? BoxHomeTokens.fontMono
                    : BoxHomeTokens.fontSans,
                fontSize: 12,
                fontWeight: isMono ? FontWeight.w700 : FontWeight.w600,
                color: fg,
                height: 1.25,
              ),
            ),
          ),
        ],
      ),
    );

    if (onTap == null) return content;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(BoxHomeTokens.radiusPill),
      child: content,
    );
  }
}

class BoxHomeCard extends StatelessWidget {
  const BoxHomeCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: BoxHomeTokens.surface,
        borderRadius: BorderRadius.circular(BoxHomeTokens.radiusLg),
        border: Border.all(color: BoxHomeTokens.slate200),
        boxShadow: BoxHomeTokens.cardShadow,
      ),
      padding: padding,
      child: child,
    );
  }
}

enum StatTone { slate, amber, sky }

/// Tarjeta resumen `.stat-box` con barra lateral de acento de 4px e ícono.
class BoxHomeStatBox extends StatelessWidget {
  const BoxHomeStatBox({
    super.key,
    required this.value,
    required this.label,
    required this.icon,
    this.tone = StatTone.slate,
    this.compact = false,
  });

  final int value;
  final String label;
  final IconData icon;
  final StatTone tone;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final (accent, iconBg, iconFg) = switch (tone) {
      StatTone.slate => (
        BoxHomeTokens.slate700,
        BoxHomeTokens.slate100,
        BoxHomeTokens.slate800,
      ),
      StatTone.amber => (
        BoxHomeTokens.amber600,
        BoxHomeTokens.amber100,
        BoxHomeTokens.amber700,
      ),
      StatTone.sky => (
        BoxHomeTokens.sky600,
        BoxHomeTokens.sky50,
        BoxHomeTokens.sky700,
      ),
    };

    return Container(
      decoration: BoxDecoration(
        color: BoxHomeTokens.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: BoxHomeTokens.slate200),
        boxShadow: BoxHomeTokens.cardShadow,
      ),
      clipBehavior: Clip.antiAlias,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(width: 4, color: accent),
            Expanded(
              child: Padding(
                padding: compact
                    ? const EdgeInsets.fromLTRB(8, 10, 9, 10)
                    : const EdgeInsets.fromLTRB(15, 14, 16, 14),
                child: compact
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 28,
                                height: 28,
                                decoration: BoxDecoration(
                                  color: iconBg,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Icon(icon, size: 15, color: iconFg),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  '$value',
                                  style: TextStyle(
                                    fontSize: 20,
                                    fontWeight: FontWeight.w700,
                                    color: BoxHomeTokens.slate900,
                                    height: 1.1,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            label,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                              color: BoxHomeTokens.slate500,
                              height: 1.25,
                            ),
                          ),
                        ],
                      )
                    : Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  '$value',
                                  style: TextStyle(
                                    fontSize: 25,
                                    fontWeight: FontWeight.w700,
                                    color: BoxHomeTokens.slate900,
                                    height: 1.1,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  label,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w500,
                                    color: BoxHomeTokens.slate500,
                                    height: 1.25,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: iconBg,
                              borderRadius: BorderRadius.circular(11),
                            ),
                            child: Icon(icon, size: 19, color: iconFg),
                          ),
                        ],
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Marco vacío de miniatura (`68×60`) con texto `"No hay ninguna foto"`,
/// fiel a `.item-row__thumb--empty` en `prototipo/css/styles.css`.
class EmptyItemPhotoThumb extends StatelessWidget {
  const EmptyItemPhotoThumb({super.key});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _DashedRectPainter(
        color: BoxHomeTokens.slate300,
        radius: 10,
      ),
      child: Container(
        width: 68,
        height: 60,
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 5),
        decoration: BoxDecoration(
          color: BoxHomeTokens.slate50,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.image_outlined,
              size: 15,
              color: BoxHomeTokens.slate400,
            ),
            SizedBox(height: 3),
            Text(
              'No hay ninguna foto',
              textAlign: TextAlign.center,
              maxLines: 2,
              style: TextStyle(
                fontSize: 9.5,
                fontWeight: FontWeight.w600,
                height: 1.15,
                color: BoxHomeTokens.slate500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DashedRectPainter extends CustomPainter {
  const _DashedRectPainter({required this.color, required this.radius});

  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1;

    final rrect = RRect.fromRectAndRadius(
      Rect.fromLTWH(0.5, 0.5, size.width - 1, size.height - 1),
      Radius.circular(radius),
    );
    final path = Path()..addRRect(rrect);
    for (final metric in path.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        final next = (distance + 4.5).clamp(0.0, metric.length);
        canvas.drawPath(metric.extractPath(distance, next), paint);
        distance += 8.0;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedRectPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.radius != radius;
}

class ResponsiveCardGrid extends StatelessWidget {
  const ResponsiveCardGrid({
    super.key,
    required this.children,
    required this.isMobile,
  });

  final List<Widget> children;
  final bool isMobile;

  @override
  Widget build(BuildContext context) {
    if (children.isEmpty) return const SizedBox.shrink();
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final cols = isMobile
            ? 1
            : ((width + 14) / (280 + 14)).floor().clamp(1, 4);
        if (cols == 1) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < children.length; i++) ...[
                if (i > 0) const SizedBox(height: 14),
                // Las tarjetas usan `Expanded` por dentro: necesitan una
                // altura acotada, igual que en la grilla de varias columnas.
                IntrinsicHeight(child: children[i]),
              ],
            ],
          );
        }

        final rows = <Widget>[];
        for (var i = 0; i < children.length; i += cols) {
          final slice = children.sublist(
            i,
            (i + cols).clamp(0, children.length),
          );
          rows.add(
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var j = 0; j < cols; j++) ...[
                    if (j > 0) const SizedBox(width: 14),
                    Expanded(
                      child: j < slice.length
                          ? slice[j]
                          : const SizedBox.shrink(),
                    ),
                  ],
                ],
              ),
            ),
          );
        }

        return Column(
          children: [
            for (var r = 0; r < rows.length; r++) ...[
              if (r > 0) const SizedBox(height: 14),
              rows[r],
            ],
          ],
        );
      },
    );
  }
}
