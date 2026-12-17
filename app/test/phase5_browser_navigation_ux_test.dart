import 'dart:io';

import 'package:boxhome/core/connectivity/connectivity_monitor.dart';
import 'package:boxhome/core/navigation/navigation_history_controller.dart';
import 'package:boxhome/data/drive/drive_api_client.dart';
import 'package:boxhome/data/drive/drive_credentials_store.dart';
import 'package:boxhome/data/drive/drive_sync_engine.dart';
import 'package:boxhome/data/drive/google_oauth_service.dart';
import 'package:boxhome/data/local/demo_seed.dart';
import 'package:boxhome/main.dart';
import 'package:boxhome/state/boxhome_controller.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'drive_lock_sync_test.dart';

class CountingDriveRemote extends FakeGoogleDriveRemote {
  int downloadCalls = 0;
  int conditionalWriteCalls = 0;

  void resetCounters() {
    downloadCalls = 0;
    conditionalWriteCalls = 0;
  }

  @override
  Future<DriveDownloadedFile> downloadFile(
    String fileId, {
    DriveFileMetadata? knownMetadata,
  }) {
    downloadCalls += 1;
    return super.downloadFile(fileId, knownMetadata: knownMetadata);
  }

  @override
  Future<Uint8List> downloadFileContent(String fileId) {
    downloadCalls += 1;
    return super.downloadFileContent(fileId);
  }

  @override
  Future<DriveFileMetadata> updateFileConditional({
    required String fileId,
    required List<int> bytes,
    required String mimeType,
    String? ifMatchEtag,
    bool keepRevisionForever = false,
  }) {
    conditionalWriteCalls += 1;
    return super.updateFileConditional(
      fileId: fileId,
      bytes: bytes,
      mimeType: mimeType,
      ifMatchEtag: ifMatchEtag,
      keepRevisionForever: keepRevisionForever,
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Fase 5 — NavigationHistoryController y DraftDirtyRegistry', () {
    test('deduplica ubicaciones consecutivas, poda rama forward, respeta tope de 80 y limpia en reset', () {
      final nav = NavigationHistoryController(maxEntries: 80);
      expect(nav.length, equals(1));
      expect(nav.canGoBack, isFalse);

      // Misma ubicación raíz -> deduplicada en el lugar conservando el nuevo scroll
      nav.push(
        const NavigationSnapshot(view: BoxHomeView.almacenes),
        outgoingScrollOffset: 120.0,
      );
      expect(nav.length, equals(1));

      // Navega a detalle almacén 1 y luego caja 14
      nav.push(
        const NavigationSnapshot(
          view: BoxHomeView.almacenDetail,
          selectedAlmacenId: 1,
        ),
        outgoingScrollOffset: 245.0,
      );
      nav.push(
        const NavigationSnapshot(
          view: BoxHomeView.cajaDetail,
          selectedCajaId: 14,
        ),
        outgoingScrollOffset: 90.0,
      );
      expect(nav.length, equals(3));
      expect(nav.canGoBack, isTrue);

      final backToAlm = nav.goBack(outgoingScrollOffset: 310.0);
      expect(backToAlm?.view, equals(BoxHomeView.almacenDetail));
      expect(backToAlm?.scrollOffset, equals(90.0));
      expect(nav.canGoForward, isTrue);

      final backToHome = nav.goBack();
      expect(backToHome?.view, equals(BoxHomeView.almacenes));
      expect(backToHome?.scrollOffset, equals(245.0));

      // Nueva navegación desde atrás poda la rama forward
      nav.push(const NavigationSnapshot(view: BoxHomeView.trash));
      expect(nav.canGoForward, isFalse);
      expect(nav.length, equals(2));

      // Verifica límite acotado de 80 entradas
      for (var i = 1; i <= 95; i++) {
        nav.push(
          NavigationSnapshot(
            view: BoxHomeView.cajaDetail,
            selectedCajaId: i,
          ),
        );
      }
      expect(nav.length, equals(80));
      expect(nav.current.selectedCajaId, equals(95));

      // Limpieza total al desvincular carpeta
      nav.resetWithRoot();
      expect(nav.length, equals(1));
      expect(nav.canGoBack, isFalse);
      expect(nav.canGoForward, isFalse);
    });
  });

  group('Fase 5 — Ergonomía tipo Navegador Web en Ventana Única (RNF-06)', () {
    testWidgets(
      'retrocede/avanza sin tráfico de red ni .lock, soporta Mouse 4/5 con anti-rebote, Ctrl+F inline, zoom persistente, menú contextual y guarda de formulario sucio',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1280, 860);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final dir = Directory.systemTemp.createTempSync('boxhome_phase5_ux_');
        addTearDown(() => dir.deleteSync(recursive: true));

        final connectivity = ControllableConnectivityService(initialOnline: true);
        final remote = CountingDriveRemote();
        final kvStore = InMemorySecureKeyValueStore();
        final store = DriveCredentialsStore(kvStore);
        final oauth = GoogleOAuthService(credentialsStore: store);
        final syncEngine = DriveSyncEngine(
          remote: remote,
          credentialsStore: store,
          workspaceDirectoryPath: dir.path,
          isOnlineCheck: connectivity.checkNow,
        );

        late final BoxHomeController controller;
        await tester.runAsync(() async {
          await syncEngine.initializeNewInventoryFolder();
          await syncEngine.executeWriteTransaction<void>(
            operationCode: 'SEED_PHASE5',
            summary: 'Semilla inicial Fase 5',
            mutator: (wdb) => seedDemoInventory(wdb, includeSamplePhotos: false),
          );
          controller = BoxHomeController(
            connectivity: connectivity,
            credentialsStore: store,
            oauthService: oauth,
            syncEngine: syncEngine,
          );
          await controller.initialize();
        });
        addTearDown(controller.dispose);

        await tester.pumpWidget(BoxHomeRoot(controller: controller));
        await tester.pumpAndSettle();

        // Por defecto, los botones ← → ↻ están ocultos para mantener limpia la barra
        expect(find.byIcon(Icons.arrow_back_rounded), findsNothing);

        // Reinicia contadores de red para verificar cero tráfico en Back/Forward
        remote.resetCounters();

        // Navega Almacenes -> Almacén #1 -> Caja #14
        await tester.tap(find.text('Ver cajas →').first);
        await tester.pumpAndSettle();
        expect(controller.view, equals(BoxHomeView.almacenDetail));

        // Prueba menú contextual (clic derecho) sobre Caja #14
        final cajaCardTitle = find.text('Cosas de Navidad');
        expect(cajaCardTitle, findsOneWidget);
        await tester.tap(cajaCardTitle, buttons: kSecondaryMouseButton);
        await tester.pumpAndSettle();
        expect(find.text('Copiar enlace boxhome://caja/14'), findsOneWidget);
        expect(find.text('Generar etiqueta PDF'), findsOneWidget);
        await tester.tap(find.text('Abrir caja'));
        await tester.pumpAndSettle();
        expect(controller.view, equals(BoxHomeView.cajaDetail));
        expect(controller.selectedCajaId, equals(14));

        // Dispara dos clics rápidos en Mouse 4 (anti-rebote < 180 ms -> solo 1 salto atrás)
        final g1 = await tester.createGesture(
          kind: PointerDeviceKind.mouse,
          buttons: kBackMouseButton,
        );
        await g1.down(const Offset(400, 300));
        await g1.up();
        final g2 = await tester.createGesture(
          kind: PointerDeviceKind.mouse,
          buttons: kBackMouseButton,
        );
        await g2.down(const Offset(400, 300));
        await g2.up();
        await tester.pumpAndSettle();

        // Debe haber retrocedido exactamente 1 paso (a almacenDetail, no a almacenes)
        expect(controller.view, equals(BoxHomeView.almacenDetail));

        // Espera el umbral anti-rebote y avanza con Mouse 5
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 210)),
        );
        final gFwd = await tester.createGesture(
          kind: PointerDeviceKind.mouse,
          buttons: kForwardMouseButton,
        );
        await gFwd.down(const Offset(400, 300));
        await gFwd.up();
        await tester.pumpAndSettle();
        expect(controller.view, equals(BoxHomeView.cajaDetail));

        // Invariante crítica: cero descargas y cero .lock durante navegación Back/Forward
        expect(remote.downloadCalls, equals(0));
        expect(remote.conditionalWriteCalls, equals(0));

        // Ctrl + F en CajaDetailView -> abre BrowserFindBar y filtra en tiempo real
        await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        await tester.sendKeyDownEvent(LogicalKeyboardKey.keyF);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.keyF);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        await tester.pumpAndSettle();

        expect(controller.inlineFindOpen, isTrue);
        expect(
          find.widgetWithText(
            TextField,
            'Filtrar artículos dentro de esta caja...',
          ),
          findsOneWidget,
        );
        await tester.enterText(
          find.widgetWithText(
            TextField,
            'Filtrar artículos dentro de esta caja...',
          ),
          'luces',
        );
        await tester.pumpAndSettle();
        expect(find.text('Luces LED cálidas'), findsOneWidget);
        expect(find.text('Árbol de Navidad'), findsNothing);

        // Esc cierra BrowserFindBar sin abandonar la vista actual
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(controller.inlineFindOpen, isFalse);
        expect(controller.view, equals(BoxHomeView.cajaDetail));
        expect(find.text('Árbol de Navidad'), findsOneWidget);

        // Zoom persistido (Ctrl + + y restablecimiento Ctrl + 0)
        await tester.runAsync(() => controller.zoomIn());
        await tester.pumpAndSettle();
        expect(controller.uiScalePercent, equals(110));
        final savedPrefs = await store.readBrowserUxPreferences();
        expect((savedPrefs.uiScale * 100).round(), equals(110));

        await tester.runAsync(() => controller.resetZoom());
        await tester.pumpAndSettle();
        expect(controller.uiScalePercent, equals(100));

        // Habilita controles discretos ← → ↻ desde Compartir y Ajustes
        controller.navigate(BoxHomeView.settings);
        await tester.pumpAndSettle();
        await tester.runAsync(() => controller.setShowBrowserToolbar(true));
        await tester.pumpAndSettle();
        expect(find.byIcon(Icons.arrow_back_rounded), findsOneWidget);
        expect(find.byIcon(Icons.arrow_forward_rounded), findsOneWidget);
        expect(find.byIcon(Icons.refresh_rounded), findsOneWidget);

        // Guarda de cambios sin guardar en formulario modal
        controller.navigate(BoxHomeView.almacenes);
        await tester.pumpAndSettle();
        await tester.tap(find.text('+ Nuevo Almacén'));
        await tester.pumpAndSettle();
        expect(find.text('Nuevo Almacén'), findsOneWidget);

        await tester.enterText(
          find.widgetWithText(TextField, 'Ej: Galpón - Piso de arriba'),
          'Altillo Temporal Modificado',
        );
        await tester.pump();
        expect(controller.dirtyRegistry.hasUnsavedChanges, isTrue);

        // Presiona Esc con formulario sucio -> pide confirmación explícita
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(find.text('¿Descartar cambios sin guardar?'), findsOneWidget);

        await tester.tap(find.text('Seguir editando'));
        await tester.pumpAndSettle();
        expect(find.text('Nuevo Almacén'), findsOneWidget);

        await tester.tap(find.text('Cancelar'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Descartar cambios'));
        await tester.pumpAndSettle();
        expect(find.text('Nuevo Almacén'), findsNothing);
        expect(controller.dirtyRegistry.hasUnsavedChanges, isFalse);

        // Desvincular Google Drive limpia inmediatamente la pila Back/Forward
        expect(controller.canGoBack, isTrue);
        expect(controller.activeAlmacenes, isNotEmpty);
        await tester.runAsync(() => controller.disconnectGoogleDrive());
        await tester.pumpAndSettle();
        expect(controller.canGoBack, isFalse);
        expect(controller.canGoForward, isFalse);
        // Cerrar sesión borra la copia local: no quedan almacenes de la cuenta.
        expect(controller.activeAlmacenes, isEmpty);
        expect(controller.activeCajas, isEmpty);
        expect(controller.pdfSelectedBoxIds, isEmpty);
      },
    );
  });
}
