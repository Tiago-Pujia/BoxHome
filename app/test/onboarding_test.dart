import 'dart:io';

import 'package:boxhome/core/connectivity/connectivity_monitor.dart';
import 'package:boxhome/data/drive/drive_credentials_store.dart';
import 'package:boxhome/data/drive/drive_sync_engine.dart';
import 'package:boxhome/data/drive/google_oauth_service.dart';
import 'package:boxhome/main.dart';
import 'package:boxhome/state/boxhome_controller.dart';
import 'package:boxhome/ui/widgets/boxhome_primitives.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'drive_lock_sync_test.dart';

Future<BoxHomeController> _controller(
  Directory dir,
  DriveCredentialsStore store, {
  bool withDemoData = false,
}) async {
  final connectivity = ControllableConnectivityService(initialOnline: true);
  final controller = BoxHomeController(
    connectivity: connectivity,
    credentialsStore: store,
    oauthService: GoogleOAuthService(credentialsStore: store),
    syncEngine: DriveSyncEngine(
      remote: FakeGoogleDriveRemote(),
      credentialsStore: store,
      workspaceDirectoryPath: dir.path,
      isOnlineCheck: connectivity.checkNow,
    ),
  );
  await controller.initialize();
  if (withDemoData) await controller.loadDemoDataIntoLocalSqlite();
  return controller;
}

void main() {
  late Directory dir;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('boxhome_onboarding_');
  });
  tearDown(() => dir.deleteSync(recursive: true));

  void useMobileView(WidgetTester tester) {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  testWidgets(
    'primera vez: muestra las 6 pantallas, se cierra con Explorar primero y no vuelve a aparecer',
    (tester) async {
      useMobileView(tester);
      final store = DriveCredentialsStore(InMemorySecureKeyValueStore());
      late final BoxHomeController controller;
      await tester.runAsync(() async {
        controller = await _controller(dir, store);
      });
      addTearDown(controller.dispose);

      await tester.pumpWidget(BoxHomeRoot(controller: controller));
      await tester.pumpAndSettle();
      expect(controller.shouldShowOnboarding, isTrue);
      expect(find.text('Tu casa, ordenada'), findsOneWidget);

      for (final title in const [
        'Lugares, cajas y cosas',
        'Buscá o escaneá',
        'Tus datos, en tu Google Drive',
        'Todos en la misma página',
        '¿Arrancamos?',
      ]) {
        await tester.tap(find.text('Siguiente'));
        await tester.pumpAndSettle();
        expect(find.text(title), findsOneWidget);
      }
      expect(find.text('Omitir'), findsNothing);
      expect(find.text('Iniciar sesión con Google'), findsOneWidget);
      expect(find.text('Me invitaron (escanear QR)'), findsOneWidget);

      await tester.tap(find.text('Explorar primero'));
      await tester.pumpAndSettle();
      // Sin sesión, avisa que los datos quedan solo en el dispositivo.
      expect(find.text('Todavía no iniciaste sesión'), findsOneWidget);
      await tester.tap(find.text('Explorar sin sesión'));
      await tester.pumpAndSettle();
      expect(find.text('¿Arrancamos?'), findsNothing);
      expect(controller.shouldShowOnboarding, isFalse);

      // Queda guardado en el dispositivo: al reabrir la app no aparece.
      late final BoxHomeController reopened;
      await tester.runAsync(() async {
        reopened = await _controller(dir, store);
      });
      addTearDown(reopened.dispose);
      expect(reopened.shouldShowOnboarding, isFalse);
    },
  );

  testWidgets('no hay botón Omitir y cerrar el aviso de Explorar no sale', (
    tester,
  ) async {
    useMobileView(tester);
    final store = DriveCredentialsStore(InMemorySecureKeyValueStore());
    late final BoxHomeController controller;
    await tester.runAsync(() async {
      controller = await _controller(dir, store);
    });
    addTearDown(controller.dispose);

    await tester.pumpWidget(BoxHomeRoot(controller: controller));
    await tester.pumpAndSettle();
    expect(find.text('Omitir'), findsNothing);
    for (var i = 0; i < 5; i++) {
      await tester.tap(find.text('Siguiente'));
      await tester.pumpAndSettle();
      expect(find.text('Omitir'), findsNothing);
    }
    await tester.tap(find.text('Explorar primero'));
    await tester.pumpAndSettle();
    expect(find.text('Todavía no iniciaste sesión'), findsOneWidget);
    // Tocar afuera cierra el aviso y deja la introducción abierta.
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(find.text('Todavía no iniciaste sesión'), findsNothing);
    expect(find.text('¿Arrancamos?'), findsOneWidget);
    expect(controller.shouldShowOnboarding, isTrue);
  });

  testWidgets(
    'con datos no aparece, y se puede volver a ver desde Ajustes',
    (tester) async {
      useMobileView(tester);
      final store = DriveCredentialsStore(InMemorySecureKeyValueStore());
      late final BoxHomeController controller;
      await tester.runAsync(() async {
        controller = await _controller(dir, store, withDemoData: true);
      });
      addTearDown(controller.dispose);

      await tester.pumpWidget(BoxHomeRoot(controller: controller));
      await tester.pumpAndSettle();
      expect(find.text('Tu casa, ordenada'), findsNothing);

      await tester.tap(find.text('Ajustes'));
      await tester.pumpAndSettle();
      final reopenButton = tester.widget<BoxHomeButton>(
        find.widgetWithText(BoxHomeButton, 'Ver introducción'),
      );
      reopenButton.onPressed!();
      await tester.pumpAndSettle();
      expect(find.text('Tu casa, ordenada'), findsOneWidget);

      for (var i = 0; i < 5; i++) {
        await tester.tap(find.text('Siguiente'));
        await tester.pumpAndSettle();
      }
      await tester.tap(find.text('Explorar primero'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Explorar sin sesión'));
      await tester.pumpAndSettle();
      expect(find.text('¿Arrancamos?'), findsNothing);
    },
  );

  test('una invitación por QR saltea la introducción', () async {
    final store = DriveCredentialsStore(InMemorySecureKeyValueStore());
    final controller = await _controller(dir, store);
    addTearDown(controller.dispose);
    expect(controller.shouldShowOnboarding, isTrue);

    await controller.handleDeepLinkUri(
      'boxhome://conectar?folder=CarpetaHogar1&db=Base1',
    );
    expect(controller.pendingInviteModalFolderId, 'CarpetaHogar1');
    expect(controller.shouldShowOnboarding, isFalse);

    // Aunque se cancele la invitación, no vuelve a aparecer.
    controller.dismissPendingInviteModal();
    await Future<void>.delayed(Duration.zero);
    expect(controller.shouldShowOnboarding, isFalse);
  });
}
