import 'dart:io';
import 'dart:typed_data';

import 'package:boxhome/data/drive/drive_credentials_store.dart';
import 'package:boxhome/data/drive/drive_sync_engine.dart';
import 'package:boxhome/data/local/boxhome_database.dart';
import 'package:boxhome/data/local/schema_sql.dart';
import 'package:boxhome/data/photos/photo_cache_and_sync_service.dart';
import 'package:flutter_test/flutter_test.dart';

import 'drive_lock_sync_test.dart';

DriveSyncEngine _engine(
  FakeGoogleDriveRemote remote,
  DriveCredentialsStore store,
  Directory dir,
) {
  return DriveSyncEngine(
    remote: remote,
    credentialsStore: store,
    workspaceDirectoryPath: dir.path,
    isOnlineCheck: () async => true,
  );
}

Future<void> _addAlmacen(DriveSyncEngine engine, String ubicacion) {
  return engine.executeWriteTransaction<void>(
    operationCode: 'INSERT_ALMACEN',
    summary: ubicacion,
    mutator: (db) {
      db.createAlmacen(ubicacion: ubicacion);
    },
  );
}

List<String> _ubicaciones(DriveSyncEngine engine) {
  final db = BoxHomeDatabase.open(
    engine.workingDbPath,
    supportedVersion: engine.supportedDbVersion,
  );
  try {
    return db.getActiveAlmacenes().map((a) => a.ubicacion).toList();
  } finally {
    db.close();
  }
}

Directory _tmp(String prefix) {
  final dir = Directory.systemTemp.createTempSync(prefix);
  addTearDown(() => dir.deleteSync(recursive: true));
  return dir;
}

void main() {
  group('Instantánea local de inventario.db (md5Checksum)', () {
    test('escrituras seguidas del mismo dispositivo no vuelven a bajar el .db', () async {
      final remote = FakeGoogleDriveRemote();
      final store = DriveCredentialsStore(InMemorySecureKeyValueStore());
      final engine = _engine(remote, store, _tmp('boxhome_snap_'));
      await engine.initializeNewInventoryFolder();

      await _addAlmacen(engine, 'Galpón');
      await _addAlmacen(engine, 'Altillo');
      await engine.syncReadFromDrive();

      expect(remote.downloadsNamed('inventario.db'), equals(0));
      expect(_ubicaciones(engine), containsAll(['Galpón', 'Altillo']));
      expect(
        engine.syncLog.where((e) => e.operation == 'SNAPSHOT_HIT').length,
        equals(3),
      );
    });

    test('si otro dispositivo escribió, baja el .db y conserva sus cambios', () async {
      final remote = FakeGoogleDriveRemote();
      final storeA = DriveCredentialsStore(InMemorySecureKeyValueStore());
      final engineA = _engine(remote, storeA, _tmp('boxhome_snap_a_'));
      final binding = await engineA.initializeNewInventoryFolder();

      final storeB = DriveCredentialsStore(InMemorySecureKeyValueStore());
      final engineB = _engine(remote, storeB, _tmp('boxhome_snap_b_'));
      await engineB.bindExistingInventoryFolder(binding.folderId);
      await engineB.syncReadFromDrive();
      await _addAlmacen(engineB, 'Depósito de B');

      final before = remote.downloadsNamed('inventario.db');
      await _addAlmacen(engineA, 'Depósito de A');
      expect(remote.downloadsNamed('inventario.db'), equals(before + 1));

      await engineB.syncReadFromDrive();
      expect(
        _ubicaciones(engineB),
        containsAll(['Depósito de A', 'Depósito de B']),
      );
    });

    test('vincula con los archivos de Google Picker si la carpeta no es accesible', () async {
      final remote = FakeGoogleDriveRemote();
      final storeA = DriveCredentialsStore(InMemorySecureKeyValueStore());
      final engineA = _engine(remote, storeA, _tmp('boxhome_picker_a_'));
      final owner = await engineA.initializeNewInventoryFolder();
      await _addAlmacen(engineA, 'Galpón');
      // drive.file: el invitado no ve la carpeta del dueño, solo lo que eligió.
      remote.inaccessibleIds.add(owner.folderId);

      final storeB = DriveCredentialsStore(InMemorySecureKeyValueStore());
      final engineB = _engine(remote, storeB, _tmp('boxhome_picker_b_'));
      await expectLater(
        engineB.bindExistingInventoryFolder(owner.folderId),
        throwsA(isA<PickerAuthorizationRequiredException>()),
      );

      final binding = await engineB.bindExistingInventoryFolder(
        owner.folderId,
        authorizedFileIds: [
          owner.dbFileId,
          owner.lockFileId,
          owner.fotosFolderId,
        ],
      );
      expect(binding.dbFileId, equals(owner.dbFileId));
      expect(binding.lockFileId, equals(owner.lockFileId));
      expect(binding.fotosFolderId, equals(owner.fotosFolderId));
      expect(remote.countFilesNamed('fotos'), equals(1));
      expect(_ubicaciones(engineB), contains('Galpón'));
    });

    test('sin md5Checksum remoto siempre descarga el .db completo', () async {
      final remote = FakeGoogleDriveRemote()..reportMd5Checksum = false;
      final store = DriveCredentialsStore(InMemorySecureKeyValueStore());
      final engine = _engine(remote, store, _tmp('boxhome_snap_nomd5_'));
      await engine.initializeNewInventoryFolder();

      await _addAlmacen(engine, 'Galpón');
      await _addAlmacen(engine, 'Altillo');
      expect(remote.downloadsNamed('inventario.db'), equals(2));
    });

    test('un 412 tras reutilizar la instantánea reintenta con descarga completa', () async {
      final remote = FakeGoogleDriveRemote();
      final store = DriveCredentialsStore(InMemorySecureKeyValueStore());
      final engine = _engine(remote, store, _tmp('boxhome_snap_412_'));
      final binding = await engine.initializeNewInventoryFolder();

      remote.preconditionFailOnceForFileId = binding.dbFileId;
      await _addAlmacen(engine, 'Galpón');

      expect(remote.downloadsNamed('inventario.db'), equals(1));
      expect(
        engine.syncLog.map((e) => e.operation),
        contains('SNAPSHOT_412'),
      );
      await engine.syncReadFromDrive();
      expect(_ubicaciones(engine), contains('Galpón'));

      // Tras el 412, la sesión deja de reutilizar la instantánea al escribir.
      await _addAlmacen(engine, 'Altillo');
      expect(remote.downloadsNamed('inventario.db'), equals(2));
    });
  });

  group('Barrido de fotos huérfanas en /fotos/', () {
    test('borra solo los .jpg sin referencia y con más de 24 h', () async {
      final dir = _tmp('boxhome_orphans_');
      final remote = FakeGoogleDriveRemote();
      final store = DriveCredentialsStore(InMemorySecureKeyValueStore());
      final engine = _engine(remote, store, dir);
      final binding = await engine.initializeNewInventoryFolder();
      final photos = PhotoStorageService(
        remote: remote,
        credentialsStore: store,
        workspaceDirectoryPath: dir.path,
        isOnlineCheck: () async => true,
      );

      final now = DateTime.utc(2026, 12, 17, 12);
      Future<String> upload(String name, Duration age) async {
        final meta = await remote.createFileOnce(
          name: name,
          parentId: binding.fotosFolderId,
          mimeType: 'image/jpeg',
          bytes: Uint8List.fromList([0xFF, 0xD8, 0xFF]),
        );
        remote.nodeById(meta.id).modifiedAt = now.subtract(age);
        return meta.id;
      }

      final referenced = await upload('ref.jpg', const Duration(days: 30));
      final oldOrphan = await upload('vieja.jpg', const Duration(days: 2));
      final freshOrphan = await upload('nueva.jpg', const Duration(hours: 1));
      await photos.writeToLocalCache(oldOrphan, const [1, 2, 3]);

      expect(photos.isOrphanSweepDue(nowUtc: now), isTrue);
      final deleted = await photos.purgeOrphanPhotos(
        referencedFileIds: {referenced},
        nowUtc: now,
      );

      expect(deleted, equals(1));
      expect(remote.hasFile(oldOrphan), isFalse);
      expect(photos.getCachedFileIfPresentSync(oldOrphan), isNull);
      expect(remote.hasFile(referenced), isTrue);
      expect(remote.hasFile(freshOrphan), isTrue);

      expect(photos.isOrphanSweepDue(nowUtc: now), isFalse);
      expect(
        photos.isOrphanSweepDue(nowUtc: now.add(const Duration(days: 7))),
        isTrue,
      );
    });

    test('allReferencedPhotoIds incluye filas en papelera', () async {
      final dir = _tmp('boxhome_refs_');
      final db = BoxHomeDatabase.open(
        '${dir.path}/inv.db',
        supportedVersion: kSupportedDbUserVersion,
      );
      addTearDown(db.close);
      final activo = db.createAlmacen(ubicacion: 'Activo', fotos: ['f_activa']);
      final archivado = db.createAlmacen(
        ubicacion: 'Archivado',
        fotos: ['f_papelera'],
      );
      db.archiveAlmacen(archivado.idAlmacen);

      expect(
        db.allReferencedPhotoIds(),
        equals({'f_activa', 'f_papelera'}),
      );
      expect(activo.fotos, equals(['f_activa']));
    });
  });
}
