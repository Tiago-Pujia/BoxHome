import 'dart:io';

import 'package:boxhome/core/connectivity/connectivity_monitor.dart';
import 'package:boxhome/core/theme/boxhome_tokens.dart';
import 'package:boxhome/data/drive/drive_credentials_store.dart';
import 'package:boxhome/data/drive/drive_sync_engine.dart';
import 'package:boxhome/data/drive/google_oauth_service.dart';
import 'package:boxhome/main.dart';
import 'package:boxhome/state/boxhome_controller.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'drive_lock_sync_test.dart';

Future<BoxHomeController> _createTestController({
  required Directory dir,
  required ControllableConnectivityService connectivity,
}) async {
  final store = DriveCredentialsStore(InMemorySecureKeyValueStore());
  final oauth = GoogleOAuthService(credentialsStore: store);
  final syncEngine = DriveSyncEngine(
    remote: FakeGoogleDriveRemote(),
    credentialsStore: store,
    workspaceDirectoryPath: dir.path,
    isOnlineCheck: connectivity.checkNow,
  );
  final controller = BoxHomeController(
    connectivity: connectivity,
    credentialsStore: store,
    oauthService: oauth,
    syncEngine: syncEngine,
  );
  await controller.initialize();
  await controller.loadDemoDataIntoLocalSqlite();
  return controller;
}

void main() {
  testWidgets(
    'renderiza jerarquía fiel al prototipo y bloquea UI ante caída de red (RNF-04)',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 840);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final dir = Directory.systemTemp.createTempSync('boxhome_widget_test_');
      addTearDown(() => dir.deleteSync(recursive: true));

      final connectivity = ControllableConnectivityService(initialOnline: true);
      late final BoxHomeController controller;
      await tester.runAsync(() async {
        controller = await _createTestController(
          dir: dir,
          connectivity: connectivity,
        );
      });
      addTearDown(controller.dispose);

      await tester.pumpWidget(BoxHomeRoot(controller: controller));
      await tester.pumpAndSettle();

      // Verifica encabezado, contadores y espacios activos
      expect(find.text('Almacenes del Hogar'), findsOneWidget);
      expect(find.text('Galpón - Piso de arriba'), findsOneWidget);

      // Prueba buscador instantáneo FTS5 integrado en inicio
      await tester.enterText(
        find.byType(TextField).first,
        'luces',
      );
      await tester.pumpAndSettle();
      expect(find.text('Luces LED cálidas'), findsOneWidget);

      // Limpia búsqueda y abre Compartir y Ajustes + Tutorial OAuth
      await tester.tap(find.text('Limpiar'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Compartir y Ajustes'));
      await tester.pumpAndSettle();
      // Sin inventario vinculado no se muestra Compartir: solo el botón de
      // conexión en un paso.
      expect(find.text('Compartir inventario'), findsNothing);
      expect(find.text('Conectar con Google Drive'), findsOneWidget);

      await tester.ensureVisible(find.text('Tutorial: Configurar OAuth Google Drive'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tutorial: Configurar OAuth Google Drive'));
      await tester.pumpAndSettle();
      expect(find.text('Configurar OAuth en Google Drive'), findsOneWidget);
      await tester.tap(find.text('Siguiente →'));
      await tester.pumpAndSettle();
      expect(find.text('Configurar Información de la marca'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pumpAndSettle();

      // Simula pérdida de red -> activa guarda RNF-04 (#offline-blocker)
      connectivity.setOnline(false);
      await tester.pump();
      expect(find.text('Sin conexión a Internet'), findsOneWidget);
      expect(find.text('Reintentar conexión'), findsOneWidget);

      // Restaura red y reintenta
      connectivity.setOnline(true);
      await tester.tap(find.text('Reintentar conexión'));
      await tester.pumpAndSettle();
      expect(find.text('Sin conexión a Internet'), findsNothing);
    },
  );

  testWidgets(
    'en móvil las tarjetas de almacén se dibujan sin errores de layout',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final dir = Directory.systemTemp.createTempSync('boxhome_cards_mob_');
      addTearDown(() => dir.deleteSync(recursive: true));

      final connectivity = ControllableConnectivityService(initialOnline: true);
      late final BoxHomeController controller;
      await tester.runAsync(() async {
        controller = await _createTestController(
          dir: dir,
          connectivity: connectivity,
        );
      });
      addTearDown(controller.dispose);

      await tester.pumpWidget(BoxHomeRoot(controller: controller));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Galpón - Piso de arriba'), findsOneWidget);
      expect(find.text('Ver cajas →'), findsWidgets);
    },
  );

  testWidgets(
    'adapta barra inferior en móvil (<= 860px) y muestra bloqueo PRAGMA user_version superior',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final dir = Directory.systemTemp.createTempSync('boxhome_mob_test_');
      addTearDown(() => dir.deleteSync(recursive: true));

      final connectivity = ControllableConnectivityService(initialOnline: true);
      final remote = FakeGoogleDriveRemote();
      final clientStore = DriveCredentialsStore(InMemorySecureKeyValueStore());
      final oauth = GoogleOAuthService(credentialsStore: clientStore);
      final syncV1 = DriveSyncEngine(
        remote: remote,
        credentialsStore: clientStore,
        workspaceDirectoryPath: '${dir.path}/client_v1',
        isOnlineCheck: connectivity.checkNow,
      );

      late final DriveInventoryBinding createdBinding;
      late final BoxHomeController controller;
      await tester.runAsync(() async {
        createdBinding = await syncV1.initializeNewInventoryFolder();
        controller = BoxHomeController(
          connectivity: connectivity,
          credentialsStore: clientStore,
          oauthService: oauth,
          syncEngine: syncV1,
        );
        await controller.initialize();
      });
      addTearDown(controller.dispose);

      await tester.pumpWidget(BoxHomeRoot(controller: controller));
      await tester.pumpAndSettle();

      // Verifica navegación móvil inferior ('Inicio', 'QR', 'Etiquetas', 'Papelera', 'Ajustes')
      expect(find.text('Inicio'), findsOneWidget);
      expect(find.text('Etiquetas'), findsOneWidget);

      // Subimos DB con user_version = 5 a Drive y refrescamos
      await tester.runAsync(() async {
        controller.db!.rawDb.execute('PRAGMA user_version = 5;');
        final v5Bytes = await File(syncV1.workingDbPath).readAsBytes();
        await remote.updateFileConditional(
          fileId: createdBinding.dbFileId,
          bytes: v5Bytes,
          mimeType: 'application/x-sqlite3',
        );
        await controller.refreshFromDrive();
      });
      await tester.pump();
      await tester.pump(const Duration(seconds: 4));

      expect(find.text('Actualizá BoxHome para continuar'), findsOneWidget);
    },
  );

  testWidgets(
    'en móvil deslizar hacia abajo recarga la vista; en escritorio no hay gesto',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final dir = Directory.systemTemp.createTempSync('boxhome_pull_test_');
      addTearDown(() => dir.deleteSync(recursive: true));

      final connectivity = ControllableConnectivityService(initialOnline: true);
      late final BoxHomeController controller;
      await tester.runAsync(() async {
        controller = await _createTestController(
          dir: dir,
          connectivity: connectivity,
        );
      });
      addTearDown(controller.dispose);

      await tester.pumpWidget(BoxHomeRoot(controller: controller));
      await tester.pumpAndSettle();
      expect(find.byType(RefreshIndicator), findsOneWidget);

      await tester.fling(
        find.text('Galpón - Piso de arriba'),
        const Offset(0, 400),
        1000,
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Vista recargada desde SQLite local.'), findsOneWidget);
      await tester.pumpAndSettle(const Duration(seconds: 5));

      tester.view.physicalSize = const Size(1280, 840);
      await tester.pumpAndSettle();
      expect(find.byType(RefreshIndicator), findsNothing);
    },
  );

  testWidgets(
    'hover de barra lateral usa colores exactos del prototipo sin grises intermedios ni resaltado múltiple',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 840);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final dir = Directory.systemTemp.createTempSync('boxhome_hover_test_');
      addTearDown(() => dir.deleteSync(recursive: true));

      final connectivity = ControllableConnectivityService(initialOnline: true);
      late final BoxHomeController controller;
      await tester.runAsync(() async {
        controller = await _createTestController(
          dir: dir,
          connectivity: connectivity,
        );
      });
      addTearDown(controller.dispose);

      await tester.pumpWidget(BoxHomeRoot(controller: controller));
      await tester.pumpAndSettle();

      Color navBgOf(String label) {
        final textFinder = find.text(label).first;
        final decorated = tester.widgetList<Container>(
          find.ancestor(of: textFinder, matching: find.byType(Container)),
        ).firstWhere((c) {
          final dec = c.decoration;
          return dec is BoxDecoration && dec.borderRadius == BorderRadius.circular(10);
        });
        return (decorated.decoration! as BoxDecoration).color!;
      }

      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: const Offset(600, 400));
      addTearDown(mouse.removePointer);
      await tester.pump();

      const inactiveLabels = [
        'Escáner QR / #ID',
        'Etiquetas PDF',
        'Papelera',
        'Compartir y Ajustes',
      ];

      expect(navBgOf('Almacenes'), equals(BoxHomeTokens.amber50));
      for (final l in inactiveLabels) {
        expect(navBgOf(l), equals(BoxHomeTokens.surface));
      }

      // Barrer el cursor rápidamente por cada pestaña verificando en el primer frame (16 ms)
      for (final target in inactiveLabels) {
        await mouse.moveTo(tester.getCenter(find.text(target).first));
        await tester.pump(const Duration(milliseconds: 16));

        expect(navBgOf('Almacenes'), equals(BoxHomeTokens.amber50));
        for (final candidate in inactiveLabels) {
          expect(
            navBgOf(candidate),
            equals(
              candidate == target
                  ? BoxHomeTokens.slate100
                  : BoxHomeTokens.surface,
            ),
            reason: 'Al pasar por "$target", "$candidate" tuvo un color inesperado',
          );
        }
      }

      // Salir de la barra lateral limpia cualquier hover residual
      await mouse.moveTo(const Offset(600, 400));
      await tester.pump(const Duration(milliseconds: 16));
      for (final l in inactiveLabels) {
        expect(navBgOf(l), equals(BoxHomeTokens.surface));
      }
    },
  );
}
