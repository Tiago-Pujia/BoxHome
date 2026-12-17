import 'dart:async';
import 'dart:ui';

import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/theme/boxhome_tokens.dart';
import '../../data/drive/drive_credentials_store.dart';
import '../../data/drive/drive_sync_engine.dart';
import '../../state/boxhome_controller.dart';
import 'boxhome_primitives.dart';

/// Guardia modal obligatoria sin conectividad (`RNF-04` — `#offline-blocker`).
class OfflineBlockerOverlay extends StatelessWidget {
  const OfflineBlockerOverlay({
    super.key,
    required this.onRetry,
  });

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: BlockSemantics(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {},
          child: ClipRect(
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 4, sigmaY: 4),
              child: Container(
                color: const Color(0xC70F172A),
                alignment: Alignment.center,
                padding: const EdgeInsets.all(20),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 440),
                  child: Container(
                    decoration: BoxDecoration(
                      color: BoxHomeTokens.surface,
                      borderRadius: BorderRadius.circular(BoxHomeTokens.radiusXl),
                      boxShadow: BoxHomeTokens.floatShadow,
                    ),
                    padding: const EdgeInsets.all(28),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 64,
                          height: 64,
                          decoration: BoxDecoration(
                            color: BoxHomeTokens.red50,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.wifi_off_rounded,
                            size: 32,
                            color: BoxHomeTokens.red600,
                          ),
                        ),
                        const SizedBox(height: 14),
                        Text(
                          'Sin conexión a Internet',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                            color: BoxHomeTokens.slate900,
                          ),
                        ),
                        const SizedBox(height: 8),
                        RichText(
                          textAlign: TextAlign.center,
                          text: TextSpan(
                            style: TextStyle(
                              fontFamily: BoxHomeTokens.fontSans,
                              fontSize: 14,
                              height: 1.5,
                              color: BoxHomeTokens.slate600,
                            ),
                            children: [
                              TextSpan(
                                text:
                                    'Para que toda la familia vea siempre el inventario al día y no se pierdan cambios, ',
                              ),
                              TextSpan(
                                text:
                                    'BoxHome necesita conexión activa para consultar o editar',
                                style: TextStyle(fontWeight: FontWeight.w700),
                              ),
                              TextSpan(text: '.'),
                            ],
                          ),
                        ),
                        const SizedBox(height: 18),
                        BoxHomeButton(
                          label: 'Reintentar conexión',
                          variant: BoxHomeButtonVariant.primary,
                          onPressed: onRetry,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Guardia hacia adelante ante un `PRAGMA user_version` superior (`#version-blocker`).
class VersionBlockerOverlay extends StatelessWidget {
  const VersionBlockerOverlay({
    super.key,
    required this.foundVersion,
    required this.supportedVersion,
    required this.onRecheck,
    this.availableAppVersion,
    this.onDownload,
  });

  final int foundVersion;
  final int supportedVersion;
  final VoidCallback onRecheck;

  /// Última versión de BoxHome publicada en GitHub Releases, si ya se
  /// consultó. Con ella el botón principal descarga directamente.
  final String? availableAppVersion;
  final VoidCallback? onDownload;

  static final Uri _releasesUri = Uri.parse(
    'https://github.com/Tiago-Pujia/control-almacen/releases',
  );

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: BlockSemantics(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {},
          child: ClipRect(
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 4, sigmaY: 4),
              child: Container(
                color: const Color(0xC70F172A),
                alignment: Alignment.center,
                padding: const EdgeInsets.all(20),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 440),
                  child: Container(
                    decoration: BoxDecoration(
                      color: BoxHomeTokens.surface,
                      borderRadius: BorderRadius.circular(BoxHomeTokens.radiusXl),
                      boxShadow: BoxHomeTokens.floatShadow,
                    ),
                    padding: const EdgeInsets.all(28),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 64,
                          height: 64,
                          decoration: BoxDecoration(
                            color: BoxHomeTokens.amber100,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.warning_amber_rounded,
                            size: 32,
                            color: BoxHomeTokens.amber700,
                          ),
                        ),
                        const SizedBox(height: 14),
                        Text(
                          'Actualizá BoxHome para continuar',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                            color: BoxHomeTokens.slate900,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Otro dispositivo de tu casa ya actualizó el inventario a una versión más reciente '
                          '(esquema v$foundVersion, instalado v$supportedVersion). '
                          'Descargá la última versión de BoxHome en GitHub Releases para abrirlo de forma segura.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 14,
                            height: 1.5,
                            color: BoxHomeTokens.slate600,
                          ),
                        ),
                        const SizedBox(height: 18),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          alignment: WrapAlignment.center,
                          children: [
                            BoxHomeButton(
                              label: availableAppVersion != null
                                  ? 'Descargar BoxHome $availableAppVersion ↗'
                                  : 'Ir a GitHub Releases ↗',
                              variant: BoxHomeButtonVariant.primary,
                              onPressed:
                                  onDownload ??
                                  () {
                                    launchUrl(
                                      _releasesUri,
                                      mode: LaunchMode.externalApplication,
                                    );
                                  },
                            ),
                            BoxHomeButton(
                              label: 'Volver a comprobar',
                              variant: BoxHomeButtonVariant.outline,
                              onPressed: onRecheck,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Drawer técnico de diagnóstico en vivo de SQLite y bloqueo Drive (`#synclog-drawer`).
class SyncLogDrawerPanel extends StatelessWidget {
  const SyncLogDrawerPanel({
    super.key,
    required this.userVersion,
    required this.binding,
    required this.entries,
    required this.onClose,
  });

  final int userVersion;
  final DriveInventoryBinding? binding;
  final List<SyncLogEntry> entries;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      top: 0,
      right: 0,
      bottom: 0,
      width: 360,
      child: Material(
        color: BoxHomeFixedColors.slate900,
        elevation: 16,
        child: Container(
          decoration: const BoxDecoration(
            border: Border(left: BorderSide(color: BoxHomeFixedColors.slate700)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                child: Row(
                  children: [
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Monitor Técnico SQLite / Drive',
                            style: TextStyle(
                              color: BoxHomeFixedColors.slate50,
                              fontWeight: FontWeight.w700,
                              fontSize: 14,
                            ),
                          ),
                          SizedBox(height: 2),
                          Text(
                            'Registro real de PRAGMA user_version y .lock',
                            style: TextStyle(
                              color: BoxHomeFixedColors.slate400,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: onClose,
                      icon: const Icon(
                        Icons.close_rounded,
                        color: BoxHomeFixedColors.slate300,
                        size: 20,
                      ),
                      tooltip: 'Cerrar monitor',
                    ),
                  ],
                ),
              ),
              Container(
                color: BoxHomeFixedColors.slate800,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Archivo DB: inventario.db · user_version=$userVersion',
                      style: const TextStyle(
                        fontFamily: BoxHomeTokens.fontMono,
                        fontSize: 11.5,
                        color: BoxHomeFixedColors.slate200,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      binding != null
                          ? 'Lock único: ${binding!.lockFileId} · ETag ${binding!.lastKnownLockEtag ?? '—'}'
                          : 'Lock remoto: Sin carpeta Drive vinculada (SQLite local)',
                      style: const TextStyle(
                        fontFamily: BoxHomeTokens.fontMono,
                        fontSize: 11.5,
                        color: BoxHomeFixedColors.slate300,
                      ),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1, color: BoxHomeFixedColors.slate700),
              Expanded(
                child: entries.isEmpty
                    ? const Center(
                        child: Padding(
                          padding: EdgeInsets.all(20),
                          child: Text(
                            'Aún no se registraron operaciones en esta sesión.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: BoxHomeFixedColors.slate400,
                              fontSize: 12.5,
                            ),
                          ),
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.all(16),
                        itemCount: entries.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (context, index) {
                          final e = entries[index];
                          final hhmmss = e.timestampIso.length >= 19
                              ? e.timestampIso.substring(11, 19)
                              : e.timestampIso;
                          return Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 11,
                              vertical: 9,
                            ),
                            decoration: BoxDecoration(
                              color: BoxHomeFixedColors.slate800,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: BoxHomeFixedColors.slate700),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      e.operation,
                                      style: const TextStyle(
                                        fontFamily: BoxHomeTokens.fontMono,
                                        fontWeight: FontWeight.w700,
                                        fontSize: 11.5,
                                        color: BoxHomeFixedColors.amber400,
                                      ),
                                    ),
                                    Text(
                                      hhmmss,
                                      style: const TextStyle(
                                        fontFamily: BoxHomeTokens.fontMono,
                                        fontSize: 11,
                                        color: BoxHomeFixedColors.amber400,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  e.detail,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: BoxHomeFixedColors.slate100,
                                    height: 1.35,
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class BoxHomeToastOverlay extends StatefulWidget {
  const BoxHomeToastOverlay({
    super.key,
    required this.toast,
    required this.onDismiss,
  });

  final BoxHomeToastMessage toast;
  final void Function(int id) onDismiss;

  @override
  State<BoxHomeToastOverlay> createState() => _BoxHomeToastOverlayState();
}

class _BoxHomeToastOverlayState extends State<BoxHomeToastOverlay> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _armTimer();
  }

  @override
  void didUpdateWidget(covariant BoxHomeToastOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.toast.id != widget.toast.id) {
      _armTimer();
    }
  }

  void _armTimer() {
    _timer?.cancel();
    final duration = widget.toast.actionLabel != null
        ? const Duration(seconds: 8)
        : const Duration(milliseconds: 3600);
    _timer = Timer(duration, () {
      if (mounted) widget.onDismiss(widget.toast.id);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final borderColor = widget.toast.isError
        ? BoxHomeTokens.red500
        : BoxHomeTokens.emerald500;
    final screenW = MediaQuery.sizeOf(context).width;
    final isMobile = screenW <= BoxHomeTokens.mobileBreakpoint;
    final horizontalMargin = isMobile ? 12.0 : 20.0;
    final maxToastWidth = (screenW - horizontalMargin * 2).clamp(200.0, 420.0);

    return Positioned(
      left: isMobile ? horizontalMargin : null,
      right: horizontalMargin,
      bottom: isMobile ? 76 : 20,
      child: Align(
        alignment: isMobile ? Alignment.bottomCenter : Alignment.bottomRight,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxToastWidth),
          child: Material(
            color: Colors.transparent,
            child: Container(
              decoration: BoxDecoration(
                color: BoxHomeFixedColors.slate900,
                borderRadius: BorderRadius.circular(12),
                border: BoxHomeTokens.isDark
                    ? Border.all(color: BoxHomeFixedColors.slate700)
                    : null,
                boxShadow: BoxHomeTokens.floatShadow,
              ),
              clipBehavior: Clip.antiAlias,
              child: IntrinsicHeight(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(width: 4, color: borderColor),
                    Flexible(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 11,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Flexible(
                              child: Text(
                                widget.toast.message,
                                softWrap: true,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                            if (widget.toast.actionLabel != null &&
                                widget.toast.onAction != null) ...[
                              const SizedBox(width: 12),
                              _ToastActionButton(
                                label: widget.toast.actionLabel!,
                                onTap: () {
                                  final fn = widget.toast.onAction!;
                                  widget.onDismiss(widget.toast.id);
                                  fn();
                                },
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ToastActionButton extends StatefulWidget {
  const _ToastActionButton({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  State<_ToastActionButton> createState() => _ToastActionButtonState();
}

class _ToastActionButtonState extends State<_ToastActionButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
          decoration: BoxDecoration(
            color: _hovered
                ? BoxHomeFixedColors.amber500
                : const Color(0x29F59E0B),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: _hovered
                  ? BoxHomeFixedColors.amber500
                  : const Color(0x73F59E0B),
            ),
          ),
          child: Text(
            widget.label,
            style: TextStyle(
              color: _hovered
                  ? BoxHomeFixedColors.slate900
                  : BoxHomeFixedColors.amber500,
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }
}
