import 'dart:io';

import 'package:boxhome/core/connectivity/connectivity_monitor.dart';
import 'package:boxhome/core/qr/boxhome_qr.dart';
import 'package:boxhome/core/theme/boxhome_tokens.dart';
import 'package:boxhome/data/drive/drive_credentials_store.dart';
import 'package:boxhome/data/drive/drive_sync_engine.dart';
import 'package:boxhome/data/drive/google_oauth_service.dart';
import 'package:boxhome/data/local/demo_seed.dart';
import 'package:boxhome/main.dart';
import 'package:boxhome/state/boxhome_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'drive_lock_sync_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // La paleta activa es global: cada test arranca y termina en claro.
  setUp(() => BoxHomeTokens.applyBrightness(Brightness.light));
  tearDown(() => BoxHomeTokens.applyBrightness(Brightness.light));

  group('Modo oscuro — preferencias y paleta', () {
    test('BrowserUxPreferences persiste la apariencia y tolera valores desconocidos', () {
      const prefs = BrowserUxPreferences(appearance: BoxHomeAppearance.dark);
      final restored = BrowserUxPreferences.fromJson(prefs.toJson());
      expect(restored.appearance, BoxHomeAppearance.dark);

      // Preferencias guardadas antes del modo oscuro -> siguen al sistema.
      expect(
        BrowserUxPreferences.fromJson({'uiScale': 1.0}).appearance,
        BoxHomeAppearance.system,
      );
      expect(
        BrowserUxPreferences.fromJson({'appearance': 'sepia'}).appearance,
        BoxHomeAppearance.system,
      );
    });

    test('la paleta oscura usa las superficies de branding/tokens.json', () {
      expect(BoxHomeTokens.applyBrightness(Brightness.dark), isTrue);
      expect(BoxHomeTokens.isDark, isTrue);
      expect(BoxHomeTokens.slate50, const Color(0xFF0B1120)); // dark.canvas
      expect(BoxHomeTokens.surface, const Color(0xFF111827)); // dark.surface
      expect(BoxHomeTokens.slate100, const Color(0xFF1E293B)); // surfaceSubtle
      expect(BoxHomeTokens.slate200, const Color(0xFF334155)); // dark.border
      expect(BoxHomeTokens.slate900, const Color(0xFFF8FAFC)); // textPrimary
      expect(BoxHomeTokens.slate600, const Color(0xFFCBD5E1)); // textSecondary
      expect(BoxHomeTokens.slate500, const Color(0xFF94A3B8)); // textMuted
      // Volver a aplicar el mismo brillo no reporta cambios.
      expect(BoxHomeTokens.applyBrightness(Brightness.dark), isFalse);
    });

    test('QR conserva alto contraste sobre blanco en modo oscuro', () {
      BoxHomeTokens.applyBrightness(Brightness.dark);
      const qr = BoxHomeQrView(data: 'boxhome://caja/14');
      expect(qr.foregroundColor, const Color(0xFF0F172A));
      expect(qr.backgroundColor, const Color(0xFFFFFFFF));
    });
  });

  testWidgets(
    'Compartir y Ajustes alterna Sistema / Claro / Oscuro, aplica el tema y lo persiste',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final dir = Directory.systemTemp.createTempSync('boxhome_dark_mode_');
      addTearDown(() => dir.deleteSync(recursive: true));

      final connectivity = ControllableConnectivityService(initialOnline: true);
      final store = DriveCredentialsStore(InMemorySecureKeyValueStore());
      final syncEngine = DriveSyncEngine(
        remote: FakeGoogleDriveRemote(),
        credentialsStore: store,
        workspaceDirectoryPath: dir.path,
        isOnlineCheck: connectivity.checkNow,
      );

      late final BoxHomeController controller;
      await tester.runAsync(() async {
        await syncEngine.initializeNewInventoryFolder();
        await syncEngine.executeWriteTransaction<void>(
          operationCode: 'SEED_DARK_MODE',
          summary: 'Semilla modo oscuro',
          mutator: (wdb) => seedDemoInventory(wdb, includeSamplePhotos: false),
        );
        controller = BoxHomeController(
          connectivity: connectivity,
          credentialsStore: store,
          oauthService: GoogleOAuthService(credentialsStore: store),
          syncEngine: syncEngine,
        );
        await controller.initialize();
      });
      addTearDown(controller.dispose);

      await tester.pumpWidget(BoxHomeRoot(controller: controller));
      await tester.pumpAndSettle();

      // Por defecto sigue al sistema (claro en el entorno de test).
      expect(controller.appearance, BoxHomeAppearance.system);
      expect(BoxHomeTokens.isDark, isFalse);

      controller.navigate(BoxHomeView.settings);
      await tester.pumpAndSettle();
      expect(find.text('Tema de la interfaz'), findsOneWidget);

      final darkButton = find.text('Oscuro');
      await tester.ensureVisible(darkButton);
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        await tester.tap(darkButton);
        await Future<void>.delayed(const Duration(milliseconds: 20));
      });
      await tester.pumpAndSettle();

      expect(controller.appearance, BoxHomeAppearance.dark);
      expect(BoxHomeTokens.isDark, isTrue);
      final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
      expect(app.theme!.brightness, Brightness.dark);
      expect(app.theme!.scaffoldBackgroundColor, const Color(0xFF0B1120));
      // Sigue en la misma vista: cambiar el tema no navega ni resincroniza.
      expect(controller.view, BoxHomeView.settings);

      final saved = await tester.runAsync(store.readBrowserUxPreferences);
      expect(saved!.appearance, BoxHomeAppearance.dark);

      await tester.runAsync(
        () => controller.setAppearance(BoxHomeAppearance.light),
      );
      await tester.pumpAndSettle();
      expect(BoxHomeTokens.isDark, isFalse);
      expect(
        tester.widget<MaterialApp>(find.byType(MaterialApp)).theme!.brightness,
        Brightness.light,
      );
    },
  );
}
