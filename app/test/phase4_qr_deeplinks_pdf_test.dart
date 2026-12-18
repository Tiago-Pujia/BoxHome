import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:boxhome/core/connectivity/connectivity_monitor.dart';
import 'package:boxhome/core/deeplinks/deep_link_service.dart';
import 'package:boxhome/core/pdf/pdf_labels_generator.dart';
import 'package:boxhome/core/qr/boxhome_qr.dart';
import 'package:boxhome/core/qr/qr_image_decoder.dart';
import 'package:boxhome/data/drive/drive_credentials_store.dart';
import 'package:boxhome/data/drive/drive_sync_engine.dart';
import 'package:boxhome/data/drive/google_oauth_service.dart';
import 'package:boxhome/data/local/demo_seed.dart';
import 'package:boxhome/main.dart';
import 'package:boxhome/state/boxhome_controller.dart';
import 'package:boxhome/ui/widgets/boxhome_primitives.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';

import 'drive_lock_sync_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Fase 4 — QR PNG y Decodificador desde Imagen (RF-06 / RF-08)', () {
    test('codifica y decodifica enlaces de caja e invitación familiar sin pérdida', () {
      const cajaUri = 'boxhome://caja/14';
      const inviteUri = 'boxhome://conectar?folder=1AbCdEfGhIjKlMnOpQr_2026';

      final cajaPng = BoxHomeQr.renderPngBytes(cajaUri, targetSizePx: 480);
      final invitePng = BoxHomeQr.renderPngBytes(inviteUri, targetSizePx: 560);

      expect(cajaPng.length, greaterThan(500));
      expect(invitePng.length, greaterThan(500));

      expect(QrImageDecoder.decodeFromImageBytes(cajaPng), equals(cajaUri));
      expect(QrImageDecoder.decodeFromImageBytes(invitePng), equals(inviteUri));
    });

    test('el enlace de invitación lleva el db para leer sin cuenta y sigue aceptando QR viejos', () {
      const withDb = 'boxhome://conectar?folder=Carpeta_1-x&db=Base_2-y';
      final parsed = BoxHomeDeepLinkTarget.tryParse(withDb);
      expect(parsed, isA<ConnectFolderDeepLink>());
      expect((parsed as ConnectFolderDeepLink).folderId, 'Carpeta_1-x');
      expect(parsed.dbFileId, 'Base_2-y');
      expect(ParsedBoxHomeDeepLink.tryParse(withDb)?.dbFileId, 'Base_2-y');
      expect(BoxHomeController.extractDriveFolderId(withDb), 'Carpeta_1-x');

      const legacy = 'boxhome://conectar?folder=Carpeta_1-x';
      expect(
        (BoxHomeDeepLinkTarget.tryParse(legacy) as ConnectFolderDeepLink)
            .dbFileId,
        isNull,
      );
      expect(ParsedBoxHomeDeepLink.tryParse(legacy)?.folderId, 'Carpeta_1-x');

      final png = BoxHomeQr.renderPngBytes(withDb, targetSizePx: 560);
      expect(QrImageDecoder.decodeFromImageBytes(png), equals(withDb));
    });

    test('el enlace de caja de las etiquetas lleva el inventario y acepta etiquetas viejas', () {
      const full = 'boxhome://caja/7?folder=Carpeta_1-x&db=Base_2-y';
      final parsed = BoxHomeDeepLinkTarget.tryParse(full);
      expect(parsed, isA<OpenCajaDeepLink>());
      expect((parsed as OpenCajaDeepLink).idCaja, 7);
      expect(parsed.folderId, 'Carpeta_1-x');
      expect(parsed.dbFileId, 'Base_2-y');

      final legacy =
          BoxHomeDeepLinkTarget.tryParse('boxhome://caja/7') as OpenCajaDeepLink;
      expect(legacy.idCaja, 7);
      expect(legacy.folderId, isNull);
      expect(legacy.dbFileId, isNull);

      const entry = PdfLabelBoxEntry(idCaja: 7, nombre: 'Cables', qrUri: full);
      expect(entry.qrData, full);
      expect(entry.deepLinkUri, 'boxhome://caja/7');
      expect(
        PdfLabelsGenerator.expandEntries(const [
          PdfLabelBoxEntry(idCaja: 7, nombre: 'Cables', qrUri: full, copies: 2),
        ]).map((e) => e.qrData),
        everyElement(full),
      );

      final png = BoxHomeQr.renderPngBytes(full, targetSizePx: 560);
      expect(QrImageDecoder.decodeFromImageBytes(png), equals(full));
    });

    test('una etiqueta de otro inventario no abre la caja con el mismo número', () async {
      final dir = Directory.systemTemp.createTempSync('boxhome_phase4_label_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final connectivity = ControllableConnectivityService(initialOnline: true);
      final store = DriveCredentialsStore(InMemorySecureKeyValueStore());
      final syncEngine = DriveSyncEngine(
        remote: FakeGoogleDriveRemote(),
        credentialsStore: store,
        workspaceDirectoryPath: dir.path,
        isOnlineCheck: connectivity.checkNow,
      );
      await syncEngine.initializeNewInventoryFolder();
      await syncEngine.executeWriteTransaction<void>(
        operationCode: 'SEED_TEST',
        summary: 'Semilla etiquetas',
        mutator: (wdb) => seedDemoInventory(wdb, includeSamplePhotos: false),
      );
      final controller = BoxHomeController(
        connectivity: connectivity,
        credentialsStore: store,
        oauthService: GoogleOAuthService(credentialsStore: store),
        syncEngine: syncEngine,
      );
      addTearDown(controller.dispose);
      await controller.initialize();

      final binding = controller.driveBinding!;
      final own = controller.cajaDeepLinkUri(14);
      expect(own, 'boxhome://caja/14?folder=${binding.folderId}&db=${binding.dbFileId}');

      await controller.handleDeepLinkUri(own);
      expect(controller.view, BoxHomeView.cajaDetail);
      expect(controller.selectedCajaId, 14);

      await controller.handleDeepLinkUri('boxhome://caja/9?folder=OtraCarpeta&db=OtraBase');
      expect(controller.selectedCajaId, 14);
      expect(controller.activeToast?.message, contains('otro inventario'));
      expect(controller.activeToast?.actionLabel, 'Abrir ese inventario');
    });

    test('lanza QrDecodeException ante una imagen en blanco sin código QR', () {
      final blank = img.Image(width: 240, height: 240);
      img.fill(blank, color: img.ColorRgb8(255, 255, 255));
      final blankPng = Uint8List.fromList(img.encodePng(blank));

      expect(
        () => QrImageDecoder.decodeFromImageBytes(blankPng),
        throwsA(isA<QrDecodeException>()),
      );
    });
  });

  group('Fase 4 — Generador Vectorial de Etiquetas PDF (RF-05)', () {
    void expectValidPdfBinary(Uint8List bytes) {
      expect(bytes.length, greaterThan(1500));
      final head = ascii.decode(bytes.sublist(0, 5), allowInvalid: true);
      expect(head, equals('%PDF-'));
      final tailSlice = bytes.sublist(bytes.length - 64);
      final tail = ascii.decode(tailSlice, allowInvalid: true);
      expect(tail, contains('%%EOF'));
    }

    test('genera PDFs válidos para A4 (2x4 multipágina, 1x1), Carta (3x7) y Térmica 57 mm', () async {
      final sampleEntries = [
        const PdfLabelBoxEntry(
          idCaja: 14,
          nombre: 'Cosas de Navidad',
          ubicacion: 'Galpón - Piso de arriba',
          copies: 6,
        ),
        const PdfLabelBoxEntry(
          idCaja: 15,
          nombre: 'Ropa de invierno',
          ubicacion: 'Placard pasillo',
          copies: 4,
        ),
      ];

      // 10 etiquetas en grilla 2x4 -> 2 páginas A4
      final a4GridBytes = await PdfLabelsGenerator.generatePdfBytes(
        PdfLabelsJob(
          paper: 'a4',
          template: '2x4',
          entries: sampleEntries,
          includeLocation: true,
        ),
      );
      expectValidPdfBinary(a4GridBytes);

      // Carta 3x7 sin ubicación
      final letterCompactBytes = await PdfLabelsGenerator.generatePdfBytes(
        PdfLabelsJob(
          paper: 'letter',
          template: '3x7',
          entries: sampleEntries,
          includeLocation: false,
        ),
      );
      expectValidPdfBinary(letterCompactBytes);

      // A4 1x1 individual grande
      final a4LargeBytes = await PdfLabelsGenerator.generatePdfBytes(
        const PdfLabelsJob(
          paper: 'a4',
          template: '1x1',
          entries: [
            PdfLabelBoxEntry(
              idCaja: 7,
              nombre: 'Herramientas eléctricas',
              ubicacion: 'Baulera garage',
              copies: 1,
            ),
          ],
        ),
      );
      expectValidPdfBinary(a4LargeBytes);

      // Mini impresora térmica portátil 57 mm (1 etiqueta por corte)
      final thermalBytes = await PdfLabelsGenerator.generatePdfBytes(
        const PdfLabelsJob(
          paper: 'thermal57',
          template: '1x1',
          entries: [
            PdfLabelBoxEntry(
              idCaja: 14,
              nombre: 'Cosas de Navidad',
              ubicacion: 'Galpón - Piso de arriba',
              copies: 3,
            ),
          ],
        ),
      );
      expectValidPdfBinary(thermalBytes);
    });
  });

  group('Fase 4 — Deep Links Nativos, Papelera y UI (RF-06 / RF-08)', () {
    testWidgets(
      'procesa arranque en frío boxhome://caja/14 sin predescargar fotos, abre caja en papelera y modal de invitación compartida',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1280, 860);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final dir = Directory.systemTemp.createTempSync('boxhome_phase4_dl_');
        addTearDown(() => dir.deleteSync(recursive: true));

        final connectivity = ControllableConnectivityService(initialOnline: true);
        final remote = FakeGoogleDriveRemote();
        final store = DriveCredentialsStore(InMemorySecureKeyValueStore());
        final oauth = GoogleOAuthService(credentialsStore: store);
        final syncEngine = DriveSyncEngine(
          remote: remote,
          credentialsStore: store,
          workspaceDirectoryPath: dir.path,
          isOnlineCheck: connectivity.checkNow,
        );
        final deepLinkSource = ControllableDeepLinkSource(
          initialUri: Uri.parse('boxhome://caja/14'),
        );
        addTearDown(deepLinkSource.close);

        late final BoxHomeController controller;
        await tester.runAsync(() async {
          await syncEngine.initializeNewInventoryFolder();
          await syncEngine.executeWriteTransaction<void>(
            operationCode: 'SEED_TEST',
            summary: 'Semilla inicial de prueba Fase 4',
            mutator: (wdb) => seedDemoInventory(wdb, includeSamplePhotos: false),
          );
          controller = BoxHomeController(
            connectivity: connectivity,
            credentialsStore: store,
            oauthService: oauth,
            syncEngine: syncEngine,
            deepLinkSource: deepLinkSource,
          );
          await controller.initialize();
        });
        addTearDown(controller.dispose);

        await tester.pumpWidget(BoxHomeRoot(controller: controller));
        await tester.pumpAndSettle();

        // 1. Arranque en frío: abrió directamente Caja #14
        expect(controller.view, equals(BoxHomeView.cajaDetail));
        expect(controller.selectedCajaId, equals(14));
        expect(find.textContaining('Caja #14 · Cosas de Navidad'), findsWidgets);

        // 2. Enlace en caliente hacia Caja #9 archivada en papelera -> banner de restauración
        await tester.runAsync(() async {
          deepLinkSource.emitLink('boxhome://caja/9');
          // En CI el enlace puede tardar más de unos ms en procesarse.
          for (var i = 0; i < 100 && controller.selectedCajaId != 9; i++) {
            await Future<void>.delayed(const Duration(milliseconds: 50));
          }
        });
        await tester.pumpAndSettle();

        expect(controller.view, equals(BoxHomeView.cajaDetail));
        expect(controller.selectedCajaId, equals(9));
        expect(find.text('Esta caja está en la Papelera'), findsOneWidget);
        expect(find.text('Restaurar caja ahora'), findsOneWidget);

        // 3. Enlace en caliente boxhome://conectar?folder=... -> modal de vinculación compartida
        await tester.runAsync(() async {
          deepLinkSource.emitLink('boxhome://conectar?folder=CarpetaHogarShared99');
          for (var i = 0;
              i < 100 && controller.pendingInviteModalFolderId == null;
              i++) {
            await Future<void>.delayed(const Duration(milliseconds: 50));
          }
        });
        await tester.pumpAndSettle();

        expect(find.text('Vincular inventario compartido'), findsOneWidget);
        expect(
          find.text('boxhome://conectar?folder=CarpetaHogarShared99'),
          findsOneWidget,
        );
        expect(find.text('Conectar dispositivo'), findsOneWidget);

        await tester.tap(find.text('Cancelar'));
        await tester.pumpAndSettle();
        expect(controller.pendingInviteModalFolderId, isNull);

        // 4. Acceso manual desde Escáner QR / #ID y controles reales en Etiquetas PDF
        await tester.tap(find.text('Escáner QR / #ID'));
        await tester.pumpAndSettle();
        expect(find.text('Escanear imagen QR'), findsOneWidget);

        await tester.enterText(find.byType(TextField).first, '#15');
        await tester.runAsync(() async {
          final openBtn = tester.widget<BoxHomeButton>(
            find.widgetWithText(BoxHomeButton, 'Abrir directamente →'),
          );
          openBtn.onPressed!();
          for (var i = 0; i < 100 && controller.selectedCajaId != 15; i++) {
            await Future<void>.delayed(const Duration(milliseconds: 50));
          }
        });
        await tester.pumpAndSettle();
        expect(controller.view, equals(BoxHomeView.cajaDetail));
        expect(controller.selectedCajaId, equals(15));

        await tester.tap(find.text('Etiquetas PDF'));
        await tester.pumpAndSettle();
        expect(find.text('Guardar / Exportar PDF'), findsOneWidget);
        expect(find.text('Imprimir / Abrir en visor PDF'), findsOneWidget);
        expect(
          find.text('Incluir ubicación del almacén en cada etiqueta'),
          findsNothing,
        );
        expect(find.text('Probar enlace Caja #14'), findsNothing);
        expect(find.text('Probar enlace Caja #9 (Papelera)'), findsNothing);

        // Tocar directamente el nombre de la caja selecciona/deselecciona la fila
        final box15Name = controller.db!.getCajaById(15)!.nombre;
        final wasSelected = controller.pdfSelectedBoxIds.contains(15);
        await tester.tap(find.text(box15Name).first);
        await tester.pumpAndSettle();
        expect(controller.pdfSelectedBoxIds.contains(15), equals(!wasSelected));
      },
    );
  });
}
