import 'dart:io';
import 'dart:typed_data';

import 'package:boxhome/core/connectivity/connectivity_monitor.dart';
import 'package:boxhome/data/drive/drive_credentials_store.dart';
import 'package:boxhome/data/drive/drive_sync_engine.dart';
import 'package:boxhome/data/drive/google_oauth_service.dart';
import 'package:boxhome/data/photos/photo_cache_and_sync_service.dart';
import 'package:boxhome/data/photos/photo_processor.dart';
import 'package:boxhome/main.dart';
import 'package:boxhome/state/boxhome_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';

import 'drive_lock_sync_test.dart';

void main() {
  group('Fase 3 — Compresión JPEG, /fotos/, caché bajo demanda y Papelera', () {
    test('redimensiona a máx. 1600 px sin deformar ni escalar imágenes chicas', () {
      // Imagen horizontal grande 2400x1800 -> debe quedar en 1600x1200 JPEG
      final bigLandscape = img.Image(width: 2400, height: 1800);
      img.fill(bigLandscape, color: img.ColorRgb8(217, 119, 6));
      final pngBytes = Uint8List.fromList(img.encodePng(bigLandscape));

      final resLandscape = PhotoProcessor.compressBytesSync(
        pngBytes,
        originalFilename: 'camara_hogar.png',
      );
      expect(resLandscape.width, equals(1600));
      expect(resLandscape.height, equals(1200));
      expect(resLandscape.originalFilename, equals('camara_hogar.jpg'));
      expect(img.decodeJpg(resLandscape.jpegBytes), isNotNull);

      // Imagen vertical 1500x3000 -> debe quedar en 800x1600
      final bigPortrait = img.Image(width: 1500, height: 3000);
      final resPortrait = PhotoProcessor.compressBytesSync(
        Uint8List.fromList(img.encodePng(bigPortrait)),
      );
      expect(resPortrait.width, equals(800));
      expect(resPortrait.height, equals(1600));

      // Imagen pequeña 640x480 -> conserva 640x480 sin agrandar
      final smallImg = img.Image(width: 640, height: 480);
      final resSmall = PhotoProcessor.compressBytesSync(
        Uint8List.fromList(img.encodePng(smallImg)),
      );
      expect(resSmall.width, equals(640));
      expect(resSmall.height, equals(480));
    });

    test(
      'sube fotos a /fotos/, descarga bajo demanda en otro dispositivo y protege referencias al mover y purgar',
      () async {
        final tmp = Directory.systemTemp.createTempSync('boxhome_p3_sync_');
        addTearDown(() => tmp.deleteSync(recursive: true));

        final remote = FakeGoogleDriveRemote();
        final connectivity = ControllableConnectivityService(initialOnline: true);

        // Dispositivo A: crea carpeta en Drive, almacén, 2 cajas y producto con 2 fotos
        final storeA = DriveCredentialsStore(InMemorySecureKeyValueStore());
        final oauthA = GoogleOAuthService(credentialsStore: storeA);
        final syncA = DriveSyncEngine(
          remote: remote,
          credentialsStore: storeA,
          workspaceDirectoryPath: '${tmp.path}/device_a',
          isOnlineCheck: connectivity.checkNow,
        );
        final ctrlA = BoxHomeController(
          connectivity: connectivity,
          credentialsStore: storeA,
          oauthService: oauthA,
          syncEngine: syncA,
        );
        await ctrlA.initialize();
        addTearDown(ctrlA.dispose);

        await ctrlA.createNewDriveInventoryFolder(folderName: 'Casa Fase 3');
        final binding = ctrlA.driveBinding!;

        await ctrlA.saveAlmacen(ubicacion: 'Galpón');
        final galponId = ctrlA.activeAlmacenes.single.idAlmacen;
        await ctrlA.saveCaja(idAlmacen: galponId, nombre: 'Navidad');
        await ctrlA.saveCaja(idAlmacen: galponId, nombre: 'Repuestos');
        final cajas = ctrlA.activeCajas;
        final cajaNavidad = cajas[0].idCaja;
        final cajaRepuestos = cajas[1].idCaja;

        final sample1 = PhotoProcessor.generateSamplePhotoSync(scene: 'lights');
        final sample2 = PhotoProcessor.generateSamplePhotoSync(scene: 'tools');

        await ctrlA.saveItem(
          idCaja: cajaNavidad,
          nombre: 'Guirnaldas LED',
          mostrarCantidad: true,
          cantidad: 3,
          draftPhotos: [
            DraftPhotoItem.pending(processed: sample1, caption: 'Portada'),
            DraftPhotoItem.pending(processed: sample2, caption: 'Enchufe'),
          ],
        );

        expect(remote.countFilesInParent(binding.fotosFolderId), equals(2));
        final savedItem = ctrlA.db!.getActiveItemsInCaja(cajaNavidad).single;
        expect(savedItem.fotos.length, equals(2));
        final fid1 = savedItem.fotos[0];
        final fid2 = savedItem.fotos[1];

        // Dispositivo B: vincula la misma carpeta con caché de fotos vacía
        final storeB = DriveCredentialsStore(InMemorySecureKeyValueStore());
        final oauthB = GoogleOAuthService(credentialsStore: storeB);
        final syncB = DriveSyncEngine(
          remote: remote,
          credentialsStore: storeB,
          workspaceDirectoryPath: '${tmp.path}/device_b',
          isOnlineCheck: connectivity.checkNow,
        );
        final ctrlB = BoxHomeController(
          connectivity: connectivity,
          credentialsStore: storeB,
          oauthService: oauthB,
          syncEngine: syncB,
        );
        await ctrlB.initialize();
        addTearDown(ctrlB.dispose);

        await ctrlB.linkExistingDriveFolder(binding.folderId);

        // Abrir y consultar la caja en B NO debe haber descargado fotos a caché
        expect(ctrlB.getCachedPhotoSync(fid1), isNull);
        expect(ctrlB.getCachedPhotoSync(fid2), isNull);

        final downloadsBefore = remote.downloadMediaCalls;
        final firstLoad = await ctrlB.loadPhotoOnDemand(fid1);
        expect(firstLoad, isNotNull);
        expect(firstLoad!.loadedFromCache, isFalse);
        expect(remote.downloadMediaCalls, equals(downloadsBefore + 1));

        // Segunda lectura de la misma foto usa caché local sin red adicional
        final secondLoad = await ctrlB.loadPhotoOnDemand(fid1);
        expect(secondLoad!.loadedFromCache, isTrue);
        expect(remote.downloadMediaCalls, equals(downloadsBefore + 1));

        // Movimiento parcial (1 de 3 unidades) a cajaRepuestos comparte fotos
        await ctrlA.refreshFromDrive(silentToast: true);
        await ctrlA.moveItem(
          idProductoXCaja: savedItem.idProductoXCaja,
          targetCajaId: cajaRepuestos,
          qty: 1,
        );

        final movedInRepuestos =
            ctrlA.db!.getActiveItemsInCaja(cajaRepuestos).single;
        expect(movedInRepuestos.cantidad, equals(1));
        expect(movedInRepuestos.fotos, equals([fid1, fid2]));

        // Archivar y purgar en cajaRepuestos NO borra los .jpg en Drive porque cajaNavidad sigue usándolos
        await ctrlA.archiveItem(movedInRepuestos.idProductoXCaja);
        await ctrlA.purgeEntity('producto', movedInRepuestos.idProductoXCaja);
        expect(remote.hasFile(fid1), isTrue);
        expect(remote.hasFile(fid2), isTrue);

        // Archivar y purgar también el último registro en cajaNavidad SÍ elimina los .jpg en Drive y caché
        await ctrlA.archiveItem(savedItem.idProductoXCaja);
        await ctrlA.purgeEntity('producto', savedItem.idProductoXCaja);
        expect(remote.hasFile(fid1), isFalse);
        expect(remote.hasFile(fid2), isFalse);
        expect(ctrlA.getCachedPhotoSync(fid1), isNull);
      },
    );

    testWidgets(
      'muestra miniatura portada +2, modal de galería multifoto y purga en Papelera',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1280, 860);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final dir = Directory.systemTemp.createTempSync('boxhome_p3_ui_');
        addTearDown(() => dir.deleteSync(recursive: true));

        final connectivity = ControllableConnectivityService(initialOnline: true);
        final store = DriveCredentialsStore(InMemorySecureKeyValueStore());
        final oauth = GoogleOAuthService(credentialsStore: store);
        final sync = DriveSyncEngine(
          remote: FakeGoogleDriveRemote(),
          credentialsStore: store,
          workspaceDirectoryPath: dir.path,
          isOnlineCheck: connectivity.checkNow,
        );
        late final BoxHomeController controller;
        await tester.runAsync(() async {
          controller = BoxHomeController(
            connectivity: connectivity,
            credentialsStore: store,
            oauthService: oauth,
            syncEngine: sync,
          );
          await controller.initialize();
          await controller.loadDemoDataIntoLocalSqlite(
            includeSamplePhotos: true,
          );
        });
        addTearDown(controller.dispose);

        await tester.pumpWidget(BoxHomeRoot(controller: controller));
        await tester.pump(const Duration(seconds: 4));

        // Navega directo a Caja #14 · Cosas de Navidad
        controller.navigate(BoxHomeView.cajaDetail, idCaja: 14);
        await tester.pumpAndSettle();

        expect(find.text('Luces LED cálidas'), findsOneWidget);
        expect(find.text('+2'), findsOneWidget);
        expect(find.text('Expandir fotos (3)'), findsOneWidget);

        // Abre la galería fotográfica y avanza a la foto 2 de 3
        await tester.tap(find.text('Expandir fotos (3)'));
        await tester.pump();
        await tester.runAsync(() async {
          await Future<void>.delayed(const Duration(milliseconds: 20));
        });
        await tester.pumpAndSettle();

        expect(find.text('Fotos (1 de 3)'), findsOneWidget);
        await tester.tap(find.text('Siguiente →'));
        await tester.pump();
        await tester.runAsync(() async {
          await Future<void>.delayed(const Duration(milliseconds: 20));
        });
        await tester.pumpAndSettle();
        expect(find.text('Fotos (2 de 3)'), findsOneWidget);

        await tester.tap(find.text('Cerrar'));
        await tester.pumpAndSettle();

        // Verifica Papelera con conteo de fotos asociadas
        await tester.tap(find.text('Papelera').first);
        await tester.pumpAndSettle();
        expect(find.text('Estrella luminosa rota'), findsOneWidget);
        expect(find.text('Incluye 1 foto(s)'), findsOneWidget);
      },
    );
  });
}
