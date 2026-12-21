import 'dart:io';

import 'package:boxhome/core/connectivity/connectivity_monitor.dart';
import 'package:boxhome/data/drive/drive_api_client.dart';
import 'package:boxhome/data/drive/drive_credentials_store.dart';
import 'package:boxhome/data/drive/drive_sync_engine.dart';
import 'package:boxhome/data/drive/google_oauth_service.dart';
import 'package:boxhome/data/local/boxhome_database.dart';
import 'package:boxhome/state/boxhome_controller.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class FakeDriveNode {
  FakeDriveNode({
    required this.id,
    required this.name,
    required this.mimeType,
    this.parentId,
    required this.bytes,
    required this.etag,
    DateTime? modifiedAt,
  }) : modifiedAt = modifiedAt ?? DateTime.now().toUtc();

  final String id;
  final String name;
  final String mimeType;
  final String? parentId;
  Uint8List bytes;
  String etag;
  DateTime modifiedAt;
  bool trashed = false;
}

/// Servidor Google Drive v3 simulado en memoria con validación estricta `If-Match`.
class FakeGoogleDriveRemote implements DriveRemoteDataSource {
  final Map<String, FakeDriveNode> _nodes = {};
  final Map<String, List<DrivePermissionRecord>> _permissions = {};
  int _seq = 1;
  int _rev = 100;
  int _permSeq = 1;
  int downloadMediaCalls = 0;

  /// Último `emailMessage` recibido por `shareWithEmail`.
  String? lastShareEmailMessage;

  /// Descargas completas de `inventario.db` (para medir la instantánea local).
  int downloadsNamed(String name) => _downloadsByName[name] ?? 0;
  final Map<String, int> _downloadsByName = {};

  /// Si es `false`, el fake no informa `md5Checksum` (como un Drive que no lo da).
  bool reportMd5Checksum = true;
  bool simulatePreconditionRaceOnNextPatch = false;

  /// Responde `412` una sola vez al próximo PATCH de ese `fileId` (cambiando
  /// solo su ETag, no su contenido).
  String? preconditionFailOnceForFileId;

  String _nextEtag() => '"etag-rev-${++_rev}"';

  /// Recursos que la cuenta no ve (como la carpeta del dueño bajo
  /// `drive.file`): `getMetadata` responde 404.
  final Set<String> inaccessibleIds = {};

  /// Recursos de otra cuenta (`ownedByMe: false`), como la carpeta del dueño
  /// vista desde un invitado.
  final Set<String> notOwnedByMeIds = {};

  bool hasFile(String id) => _nodes.containsKey(id) && !_nodes[id]!.trashed;

  int countFilesInParent(String parentId) => _nodes.values
      .where((n) => n.parentId == parentId && !n.trashed)
      .length;

  int countFilesNamed(String name) =>
      _nodes.values.where((n) => n.name == name && !n.trashed).length;

  FakeDriveNode nodeById(String id) => _nodes[id]!;

  @override
  Future<DriveFileMetadata> createFolder({
    required String name,
    String? parentId,
  }) async {
    final id = 'folder_${_seq++}';
    final node = FakeDriveNode(
      id: id,
      name: name,
      mimeType: 'application/vnd.google-apps.folder',
      parentId: parentId,
      bytes: Uint8List(0),
      etag: _nextEtag(),
    );
    _nodes[id] = node;
    return _toMeta(node);
  }

  @override
  Future<DriveFileMetadata> createFileOnce({
    required String name,
    required String parentId,
    required String mimeType,
    required List<int> bytes,
    bool keepRevisionForever = false,
  }) async {
    final id = 'file_${_seq++}';
    final node = FakeDriveNode(
      id: id,
      name: name,
      mimeType: mimeType,
      parentId: parentId,
      bytes: Uint8List.fromList(bytes),
      etag: _nextEtag(),
    );
    _nodes[id] = node;
    return _toMeta(node);
  }

  @override
  Future<DriveFileMetadata> getMetadata(String fileId) async {
    final node = _nodes[fileId];
    if (node == null || node.trashed || inaccessibleIds.contains(fileId)) {
      throw DriveResourceNotAccessibleException(
        resourceId: fileId,
        statusCode: 404,
      );
    }
    return _toMeta(node);
  }

  @override
  Future<List<DriveFileMetadata>> listChildrenInFolder(String folderId) async {
    await getMetadata(folderId);
    return _nodes.values
        .where(
          (n) =>
              n.parentId == folderId &&
              !n.trashed &&
              !inaccessibleIds.contains(n.id),
        )
        .map(_toMeta)
        .toList(growable: false);
  }

  @override
  Future<List<DriveFileMetadata>> findInventoryFolders() async {
    final seen = <String>{};
    final out = <DriveFileMetadata>[];
    for (final node in _nodes.values) {
      if (!node.trashed &&
          node.name == 'inventario.db' &&
          node.parentId != null &&
          seen.add(node.parentId!)) {
        final parent = _nodes[node.parentId!];
        if (parent != null && !parent.trashed) {
          out.add(_toMeta(parent));
        }
      }
    }
    return out;
  }

  FakeDriveNode _readableNode(String fileId) {
    final node = _nodes[fileId];
    if (node == null || node.trashed) {
      throw DriveResourceNotAccessibleException(
        resourceId: fileId,
        statusCode: 404,
      );
    }
    downloadMediaCalls++;
    _downloadsByName[node.name] = (_downloadsByName[node.name] ?? 0) + 1;
    return node;
  }

  @override
  Future<DriveDownloadedFile> downloadFile(
    String fileId, {
    DriveFileMetadata? knownMetadata,
  }) async {
    final node = _readableNode(fileId);
    return DriveDownloadedFile(
      metadata: knownMetadata ?? _toMeta(node),
      bytes: Uint8List.fromList(node.bytes),
    );
  }

  @override
  Future<Uint8List> downloadFileContent(String fileId) async {
    return Uint8List.fromList(_readableNode(fileId).bytes);
  }

  /// Descargas hechas por la URL pública (sin sesión ni Clave de API).
  int publicDownloadCalls = 0;

  bool _isPublic(String fileId) {
    String? id = fileId;
    while (id != null) {
      if (_permissions[id]?.any((p) => p.type == 'anyone') ?? false) {
        return true;
      }
      id = _nodes[id]?.parentId;
    }
    return false;
  }

  @override
  Future<Uint8List> downloadPublicFileContent(String fileId) async {
    final node = _nodes[fileId];
    if (node == null || node.trashed || !_isPublic(fileId)) {
      throw DriveResourceNotAccessibleException(
        resourceId: fileId,
        statusCode: 200,
        details: 'el archivo no es de lectura pública',
      );
    }
    publicDownloadCalls++;
    return Uint8List.fromList(_readableNode(fileId).bytes);
  }

  @override
  Future<DriveFileMetadata> updateFileConditional({
    required String fileId,
    required List<int> bytes,
    required String mimeType,
    String? ifMatchEtag,
    bool keepRevisionForever = false,
  }) async {
    final node = _nodes[fileId]!;
    if (preconditionFailOnceForFileId == fileId) {
      preconditionFailOnceForFileId = null;
      node.etag = _nextEtag();
      throw DrivePreconditionFailedException(
        fileId: fileId,
        attemptedEtag: ifMatchEtag,
      );
    }
    if (simulatePreconditionRaceOnNextPatch) {
      simulatePreconditionRaceOnNextPatch = false;
      node.etag = _nextEtag();
      throw DrivePreconditionFailedException(
        fileId: fileId,
        attemptedEtag: ifMatchEtag,
      );
    }
    if (ifMatchEtag != null && ifMatchEtag != node.etag) {
      throw DrivePreconditionFailedException(
        fileId: fileId,
        attemptedEtag: ifMatchEtag,
      );
    }
    node
      ..bytes = Uint8List.fromList(bytes)
      ..etag = _nextEtag()
      ..modifiedAt = DateTime.now().toUtc();
    return _toMeta(node);
  }

  @override
  Future<void> deleteFile(String fileId) async {
    _nodes.remove(fileId);
    _permissions.remove(fileId);
  }

  @override
  Future<List<DrivePermissionRecord>> listPermissions(String fileId) async {
    final list = _permissions[fileId];
    if (list == null) {
      return const [
        DrivePermissionRecord(
          id: 'perm_owner',
          type: 'user',
          role: 'owner',
          emailAddress: 'propietario@example.com',
          displayName: 'Propietario',
        ),
      ];
    }
    return List.unmodifiable(list);
  }

  @override
  Future<DrivePermissionRecord> shareWithEmail({
    required String fileId,
    required String emailAddress,
    String role = 'writer',
    bool sendNotificationEmail = true,
    String? emailMessage,
  }) async {
    lastShareEmailMessage = emailMessage;
    final normalized = emailAddress.trim().toLowerCase();
    final list = _permissions.putIfAbsent(
      fileId,
      () => [
        const DrivePermissionRecord(
          id: 'perm_owner',
          type: 'user',
          role: 'owner',
          emailAddress: 'propietario@example.com',
          displayName: 'Propietario',
        ),
      ],
    );
    list.removeWhere((p) => (p.emailAddress ?? '').toLowerCase() == normalized);
    final rec = DrivePermissionRecord(
      id: 'perm_${_permSeq++}',
      type: 'user',
      role: role,
      emailAddress: normalized,
    );
    list.add(rec);
    return rec;
  }

  @override
  Future<DrivePermissionRecord> shareWithAnyoneReadOnly(String fileId) async {
    final list = _permissions.putIfAbsent(
      fileId,
      () => [
        const DrivePermissionRecord(
          id: 'perm_owner',
          type: 'user',
          role: 'owner',
          emailAddress: 'propietario@example.com',
          displayName: 'Propietario',
        ),
      ],
    );
    list.removeWhere((p) => p.type == 'anyone');
    final rec = DrivePermissionRecord(
      id: 'perm_anyone_${_permSeq++}',
      type: 'anyone',
      role: 'reader',
    );
    list.add(rec);
    return rec;
  }

  @override
  Future<void> revokePermission({
    required String fileId,
    required String permissionId,
  }) async {
    _permissions[fileId]?.removeWhere((p) => p.id == permissionId);
  }

  DriveFileMetadata _toMeta(FakeDriveNode node) => DriveFileMetadata(
    id: node.id,
    name: node.name,
    mimeType: node.mimeType,
    etag: node.etag,
    md5Checksum: reportMd5Checksum ? md5.convert(node.bytes).toString() : null,
    modifiedTimeIso: node.modifiedAt.toIso8601String(),
    ownedByMe: notOwnedByMeIds.contains(node.id) ? false : null,
  );
}

void main() {
  group('Protocolo de bloqueo Google Drive (.lock + If-Match + TTL + .bak)', () {
    test('valida alcances no sensibles drive.file y desafío PKCE S256', () {
      expect(
        () => GoogleOAuthService.assertNonSensitiveScopes([
          'https://www.googleapis.com/auth/drive',
        ]),
        throwsArgumentError,
      );
      expect(
        () => GoogleOAuthService.assertNonSensitiveScopes(kAllowedBoxHomeScopes),
        returnsNormally,
      );

      // Vector oficial RFC 7636 Appendix B
      const verifier = 'dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk';
      expect(
        GoogleOAuthService.computePkceChallengeS256(verifier),
        equals('E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM'),
      );
    });

    test('un invitado no crea su propio inventario.db.bak en la carpeta del dueño', () async {
      final tmpDir = Directory.systemTemp.createTempSync('boxhome_guest_bak_');
      addTearDown(() => tmpDir.deleteSync(recursive: true));

      final remote = FakeGoogleDriveRemote();
      DriveSyncEngine buildEngine(String sub) => DriveSyncEngine(
        remote: remote,
        credentialsStore: DriveCredentialsStore(InMemorySecureKeyValueStore()),
        workspaceDirectoryPath:
            (Directory('${tmpDir.path}/$sub')..createSync()).path,
        isOnlineCheck: () async => true,
      );

      final owner = buildEngine('owner');
      final binding = await owner.initializeNewInventoryFolder();
      // El invitado no eligió el `.bak` ni `fotos` en Google Picker: no los ve.
      await remote.deleteFile(binding.backupFileId!);
      remote.inaccessibleIds.add(binding.fotosFolderId);
      remote.notOwnedByMeIds.add(binding.folderId);

      final guest = buildEngine('guest');
      await guest.bindExistingInventoryFolder(binding.folderId);
      await guest.executeWriteTransaction(
        operationCode: 'TX_GUEST',
        summary: 'Alta almacén invitado',
        mutator: (db) => db.createAlmacen(ubicacion: 'Baulera'),
      );
      expect(remote.countFilesNamed('inventario.db.bak'), equals(0));
      // Tampoco duplica `/fotos/` si no la ve.
      expect(remote.countFilesNamed('fotos'), equals(1));

      // El dueño sí recrea el respaldo si falta.
      remote.notOwnedByMeIds.clear();
      remote.inaccessibleIds.clear();
      final ownerAgain = buildEngine('owner2');
      await ownerAgain.bindExistingInventoryFolder(binding.folderId);
      await ownerAgain.executeWriteTransaction(
        operationCode: 'TX_OWNER',
        summary: 'Alta almacén dueño',
        mutator: (db) => db.createAlmacen(ubicacion: 'Galpón'),
      );
      expect(remote.countFilesNamed('inventario.db.bak'), equals(1));
    });

    test('revokePermission informa el archivo hijo que bloquea quitar el acceso', () async {
      final api = GoogleDriveRestApiClient(
        accessTokenProvider: () async => 'test-token',
        httpClient: MockClient((req) async {
          expect(req.method, equals('DELETE'));
          return http.Response(
            '{"error":{"code":403,"message":"The user has not granted the app 757875529688 write access to the child file 114iDzgUHu_a6y-HQMplG80uIRMBmrxt0, which would be affected by the operation on the parent.","errors":[{"reason":"appNotAuthorizedToChild","message":"x"}]}}',
            403,
          );
        }),
      );
      await expectLater(
        api.revokePermission(fileId: 'folder_1', permissionId: 'perm_1'),
        throwsA(
          isA<DriveChildFileNotAuthorizedException>().having(
            (e) => e.childFileId,
            'childFileId',
            equals('114iDzgUHu_a6y-HQMplG80uIRMBmrxt0'),
          ),
        ),
      );
    });

    test('revokePermission reconoce el id del archivo hijo entre comillas', () {
      expect(
        DriveChildFileNotAuthorizedException.tryParseChildFileId(
          "No write access to the child file '114iDzgUHu_a6y-HQMplG80uIRMBmrxt0'.",
        ),
        equals('114iDzgUHu_a6y-HQMplG80uIRMBmrxt0'),
      );
    });

    test('al crear el inventario sube lo cargado sin sesión, con sus fotos', () async {
      final tmpDir = Directory.systemTemp.createTempSync('boxhome_local_up_');
      addTearDown(() => tmpDir.deleteSync(recursive: true));
      final remote = FakeGoogleDriveRemote();
      final engine = DriveSyncEngine(
        remote: remote,
        credentialsStore: DriveCredentialsStore(InMemorySecureKeyValueStore()),
        workspaceDirectoryPath: tmpDir.path,
        isOnlineCheck: () async => true,
      );
      expect(await engine.hasLocalDataWithoutBinding(), isFalse);

      await engine.executeWriteTransaction<void>(
        operationCode: 'CREATE_ALMACEN',
        summary: 'sin sesión',
        mutator: (db) {
          db.createAlmacen(ubicacion: 'Altillo', fotos: const ['local_abc']);
        },
      );
      expect(await engine.hasLocalDataWithoutBinding(), isTrue);

      final cached = <String, List<int>>{};
      final binding = await engine.initializeNewInventoryFolder(
        readLocalPhoto: (id) async => id == 'local_abc' ? [1, 2, 3] : null,
        onLocalPhotoUploaded: (newId, bytes) async => cached[newId] = bytes,
      );
      expect(await engine.hasLocalDataWithoutBinding(), isFalse);
      expect(cached, hasLength(1));
      final newPhotoId = cached.keys.single;
      expect(remote.nodeById(newPhotoId).parentId, binding.fotosFolderId);

      final dbCopy = File('${tmpDir.path}/remote_copy.db')
        ..writeAsBytesSync(remote.nodeById(binding.dbFileId).bytes);
      final db = BoxHomeDatabase.open(dbCopy.path);
      addTearDown(db.close);
      final rows = db.rawDb.select('SELECT ubicacion, fotos FROM tbl_almacen;');
      expect(rows.single['ubicacion'], 'Altillo');
      expect(rows.single['fotos'], '["$newPhotoId"]');
    });

    test('opera sobre un único lock_file_id sin recrearlo y libera a "free"', () async {
      final tmpDir = Directory.systemTemp.createTempSync('boxhome_drive_sync_');
      addTearDown(() => tmpDir.deleteSync(recursive: true));

      var now = DateTime.utc(2026, 12, 5, 21, 0, 0);
      var online = true;
      final remote = FakeGoogleDriveRemote();
      final store = DriveCredentialsStore(InMemorySecureKeyValueStore());
      final engine = DriveSyncEngine(
        remote: remote,
        credentialsStore: store,
        workspaceDirectoryPath: tmpDir.path,
        isOnlineCheck: () async => online,
        clock: () => now,
      );

      final binding = await engine.initializeNewInventoryFolder();
      expect(remote.countFilesNamed('inventario.db.lock'), equals(1));
      expect(remote.countFilesNamed('inventario.db'), equals(1));
      expect(remote.countFilesNamed('inventario.db.bak'), equals(1));

      // Dos transacciones sucesivas mantienen el mismo lock_file_id sin duplicados
      await engine.executeWriteTransaction(
        operationCode: 'TX_1',
        summary: 'Alta almacén 1',
        mutator: (db) => db.createAlmacen(ubicacion: 'Galpón'),
      );
      await engine.executeWriteTransaction(
        operationCode: 'TX_2',
        summary: 'Alta almacén 2',
        mutator: (db) => db.createAlmacen(ubicacion: 'Cochera'),
      );

      expect(remote.countFilesNamed('inventario.db.lock'), equals(1));
      final finalLock = LockPayload.fromUtf8Bytes(
        remote.nodeById(binding.lockFileId).bytes,
      );
      expect(finalLock.status, equals('free'));

      // Rechaza interacción sin red (RNF-04)
      online = false;
      await expectLater(
        engine.syncReadFromDrive(),
        throwsA(isA<OfflineOperationBlockedException>()),
      );
      online = true;

      // Bloqueo retenido por otro dispositivo antes de vencer TTL (60s)
      final foreignLock = LockPayload(
        status: 'locked',
        deviceId: 'otro-celular-hogar',
        expiresAtUtc: now.add(const Duration(seconds: 45)),
      );
      await remote.updateFileConditional(
        fileId: binding.lockFileId,
        bytes: foreignLock.toUtf8Bytes(),
        mimeType: 'application/json',
      );

      await expectLater(
        engine.acquireLock(),
        throwsA(isA<LockBusyException>()),
      );

      // Tras superar el TTL de 60 segundos, recupera el bloqueo legítimamente
      now = now.add(const Duration(seconds: 61));
      final recovered = await engine.acquireLock();
      expect(recovered.lockFileId, equals(binding.lockFileId));
      await engine.releaseLock(recovered);

      // Detecta colisión concurrente HTTP 412 Precondition Failed
      remote.simulatePreconditionRaceOnNextPatch = true;
      await expectLater(
        engine.acquireLock(),
        throwsA(isA<LockConflictException>()),
      );

      // Verifica que inventario.db válido contiene los 2 almacenes antes del fallo
      await engine.syncReadFromDrive();
      final preCorruptDb = BoxHomeDatabase.open(engine.workingDbPath);
      expect(preCorruptDb.getActiveAlmacenes().length, equals(2));
      preCorruptDb.close();

      // Recupera el respaldo previo (N-1: 'Galpón') desde inventario.db.bak si inventario.db se corrompe
      await remote.updateFileConditional(
        fileId: binding.dbFileId,
        bytes: Uint8List.fromList('archivo-corrupto-no-sqlite'.codeUnits),
        mimeType: 'application/x-sqlite3',
      );
      await engine.syncReadFromDrive();
      final checkDb = BoxHomeDatabase.open(engine.workingDbPath);
      expect(checkDb.getActiveAlmacenes().single.ubicacion, equals('Galpón'));
      checkDb.close();
    });

    test(
      'FlutterSecureKeyValueStore degrada a memoria de sesión ante Libsecret error',
      () async {
        TestWidgetsFlutterBinding.ensureInitialized();
        const channel = MethodChannel(
          'plugins.it_nomads.com/flutter_secure_storage',
        );
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, (call) async {
          throw PlatformException(
            code: 'Libsecret error',
            message: 'secret_service_get_sync: The name is not activatable',
          );
        });
        addTearDown(() {
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(channel, null);
        });

        final backend = FlutterSecureKeyValueStore();
        final store = DriveCredentialsStore(backend);

        expect(await store.readOAuthClientConfig(), isA<OAuthClientConfig>());
        expect(store.isUsingEphemeralFallback, isTrue);

        await store.saveOAuthClientConfig(
          const OAuthClientConfig(desktopClientId: 'demo-client-id'),
        );
        final saved = await store.readOAuthClientConfig();
        expect(saved.desktopClientId, equals('demo-client-id'));
      },
    );

    test(
      'OAuthClientConfig.importFromGoogleJson importa bloques installed (Desktop/Android) y web sin perder campos previos',
      () {
        const desktopJson = '''
{
  "installed": {
    "client_id": "123456789012-abcde.apps.googleusercontent.com",
    "project_id": "boxhome-demo",
    "auth_uri": "https://accounts.google.com/o/oauth2/auth",
    "token_uri": "https://oauth2.googleapis.com/token",
    "client_secret": "GOCSPX-test-secret",
    "redirect_uris": ["http://localhost"]
  }
}
''';
        final desktopImported = OAuthClientConfig.importFromGoogleJson(
          desktopJson,
        );
        expect(desktopImported.detectedType, equals('desktop'));
        expect(desktopImported.projectId, equals('boxhome-demo'));
        expect(
          desktopImported.config.desktopClientId,
          equals('123456789012-abcde.apps.googleusercontent.com'),
        );
        expect(
          desktopImported.config.desktopClientSecret,
          equals('GOCSPX-test-secret'),
        );
        expect(desktopImported.config.pickerAppId, equals('123456789012'));

        // Importar luego un cliente web preserva los campos de escritorio ya cargados
        const webJson = '''
{
  "web": {
    "client_id": "123456789012-webclient.apps.googleusercontent.com",
    "project_id": "boxhome-demo"
  }
}
''';
        final webImported = OAuthClientConfig.importFromGoogleJson(
          webJson,
          base: desktopImported.config,
        );
        expect(webImported.detectedType, equals('web'));
        expect(
          webImported.config.desktopClientId,
          equals('123456789012-abcde.apps.googleusercontent.com'),
        );
        expect(
          webImported.config.webClientId,
          equals('123456789012-webclient.apps.googleusercontent.com'),
        );

        // JSON inválido o sin client_id lanza FormatException legible
        expect(
          () => OAuthClientConfig.importFromGoogleJson('no es json'),
          throwsA(isA<FormatException>()),
        );
        expect(
          () => OAuthClientConfig.importFromGoogleJson('{"installed": {}}'),
          throwsA(isA<FormatException>()),
        );
      },
    );

    test(
      'GoogleDriveRestApiClient usa campos v3 sin etag, envía If-Match solo con ETag HTTP y formatea SERVICE_DISABLED',
      () async {
        final capturedRequests = <http.Request>[];
        final mockClient = MockClient((req) async {
          capturedRequests.add(req);
          if (req.method == 'POST' && req.url.path == '/drive/v3/files') {
            return http.Response(
              '{"id":"folder_1","name":"BoxHome","mimeType":"application/vnd.google-apps.folder"}',
              200,
              headers: {'etag': '"real-etag-1"'},
            );
          }
          if (req.method == 'PATCH') {
            return http.Response(
              '{"id":"file_1","name":"inventario.db.lock","mimeType":"application/json"}',
              200,
              headers: {'etag': '"real-etag-2"'},
            );
          }
          return http.Response(
            '''
{
  "error": {
    "code": 403,
    "message": "Google Drive API has not been used in project 123 before or it is disabled.",
    "errors": [{"reason": "accessNotConfigured"}],
    "details": [
      {
        "reason": "SERVICE_DISABLED",
        "metadata": {
          "activationUrl": "https://console.developers.google.com/apis/api/drive.googleapis.com/overview?project=123"
        }
      }
    ]
  }
}
''',
            403,
          );
        });

        final api = GoogleDriveRestApiClient(
          accessTokenProvider: () async => 'test-token',
          httpClient: mockClient,
        );

        final folder = await api.createFolder(name: 'BoxHome');
        expect(folder.etag, equals('"real-etag-1"'));
        final fields = capturedRequests.first.url.queryParameters['fields']!;
        expect(fields.split(','), isNot(contains('etag')));

        // ETag HTTP entrecomillado -> incluye cabecera If-Match
        await api.updateFileConditional(
          fileId: 'file_1',
          bytes: const [1, 2],
          mimeType: 'application/json',
          ifMatchEtag: '"real-etag-1"',
        );
        expect(capturedRequests[1].headers['If-Match'], equals('"real-etag-1"'));

        // headRevisionId sin comillas -> no envía If-Match inválido
        await api.updateFileConditional(
          fileId: 'file_1',
          bytes: const [1, 2],
          mimeType: 'application/json',
          ifMatchEtag: '0B_headRevisionIdSinComillas',
        );
        expect(capturedRequests[2].headers.containsKey('If-Match'), isFalse);

        // Error SERVICE_DISABLED -> DriveApiException con mensaje claro y activationUrl
        await expectLater(
          api.getMetadata('folder_disabled'),
          throwsA(
            isA<DriveApiException>()
                .having((e) => e.activationUrl, 'activationUrl', contains('drive.googleapis.com'))
                .having((e) => e.message, 'message', contains('habilitada')),
          ),
        );
      },
    );

    test(
      'descarga publica usa la Drive API con clave (sin cache) y si falla la URL publica',
      () async {
        final hosts = <String>[];
        var apiOk = true;
        final api = GoogleDriveRestApiClient(
          accessTokenProvider: () async => 'no-usar',
          hasUserSessionProvider: () async => false,
          readOnlyApiKeyProvider: () async => 'AIza-test',
          httpClient: MockClient((req) async {
            hosts.add(req.url.host);
            if (req.url.host == 'www.googleapis.com') {
              expect(req.url.queryParameters['alt'], equals('media'));
              expect(req.url.queryParameters['key'], equals('AIza-test'));
              return apiOk
                  ? http.Response.bytes([1, 2, 3], 200)
                  : http.Response('{}', 403);
            }
            expect(req.url.queryParameters['nocache'], isNotNull);
            return http.Response.bytes(
              [9],
              200,
              headers: {'content-type': 'application/octet-stream'},
            );
          }),
        );

        expect(await api.downloadPublicFileContent('db1'), equals([1, 2, 3]));
        expect(hosts, equals(['www.googleapis.com']));

        apiOk = false;
        hosts.clear();
        expect(await api.downloadPublicFileContent('db1'), equals([9]));
        expect(
          hosts,
          equals(['www.googleapis.com', 'drive.usercontent.google.com']),
        );
      },
    );

    test(
      'lectura sin cuenta envia Referer local con la clave y explica restricciones de la Clave de API',
      () async {
        final captured = <http.Request>[];
        final api = GoogleDriveRestApiClient(
          accessTokenProvider: () async => 'no-usar',
          hasUserSessionProvider: () async => false,
          readOnlyApiKeyProvider: () async => 'AIza-test',
          httpClient: MockClient((req) async {
            captured.add(req);
            return http.Response(
              '''{
  "error": {
    "code": 403,
    "message": "Requests from referer <empty> are blocked.",
    "errors": [{"reason": "forbidden"}],
    "details": [{
      "@type": "type.googleapis.com/google.rpc.ErrorInfo",
      "reason": "API_KEY_HTTP_REFERRER_BLOCKED"
    }]
  }
}''',
              403,
            );
          }),
        );

        await expectLater(
          api.getMetadata('folder_publica'),
          throwsA(
            isA<DriveApiException>().having(
              (e) => e.message,
              'message',
              contains('Restricciones de aplicación'),
            ),
          ),
        );
        final req = captured.single;
        expect(req.url.queryParameters['key'], equals('AIza-test'));
        expect(req.headers['Referer'], equals('http://127.0.0.1/'));
        expect(req.headers.containsKey('Authorization'), isFalse);
      },
    );

    test(
      'con sesion, un archivo del dueno que drive.file no deja ver se lee con la Clave de API',
      () async {
        final captured = <http.Request>[];
        final api = GoogleDriveRestApiClient(
          accessTokenProvider: () async => 'token',
          hasUserSessionProvider: () async => true,
          readOnlyApiKeyProvider: () async => 'AIza-test',
          httpClient: MockClient((req) async {
            captured.add(req);
            if (req.headers.containsKey('Authorization')) {
              return http.Response(
                '{"error":{"code":404,"message":"File not found: foto1."}}',
                404,
              );
            }
            return http.Response.bytes([1, 2, 3], 200);
          }),
        );

        final bytes = await api.downloadFileContent('foto1');
        expect(bytes, equals([1, 2, 3]));
        expect(captured, hasLength(2));
        expect(captured.last.url.queryParameters['key'], equals('AIza-test'));
        expect(captured.last.url.queryParameters['alt'], equals('media'));
        expect(captured.last.headers.containsKey('Authorization'), isFalse);
      },
    );

    test(
      'sin sesion las fotos se bajan por la URL publica sin Clave de API',
      () async {
        final captured = <http.Request>[];
        final api = GoogleDriveRestApiClient(
          accessTokenProvider: () async => 'no-usar',
          hasUserSessionProvider: () async => false,
          readOnlyApiKeyProvider: () async => '',
          httpClient: MockClient((req) async {
            captured.add(req);
            if (req.url.queryParameters['id'] == 'privada') {
              return http.Response(
                '<html>Iniciá sesión</html>',
                200,
                headers: {'content-type': 'text/html; charset=utf-8'},
              );
            }
            return http.Response.bytes(
              [7, 8, 9],
              200,
              headers: {'content-type': 'application/octet-stream'},
            );
          }),
        );

        expect(await api.downloadFileContent('foto1'), equals([7, 8, 9]));
        final req = captured.single;
        expect(req.url.host, equals('drive.usercontent.google.com'));
        expect(req.url.queryParameters['id'], equals('foto1'));
        expect(req.url.queryParameters.containsKey('key'), isFalse);
        expect(req.headers.containsKey('Authorization'), isFalse);

        await expectLater(
          api.downloadPublicFileContent('privada'),
          throwsA(isA<DriveResourceNotAccessibleException>()),
        );
      },
    );

    test(
      'un 403 al escribir sin ser editor avisa que el dueno no dio permiso',
      () async {
        final api = GoogleDriveRestApiClient(
          accessTokenProvider: () async => 'token',
          httpClient: MockClient((req) async {
            return http.Response(
              '{"error":{"code":403,"message":"The user does not have sufficient permissions for file lock1.","errors":[{"reason":"insufficientFilePermissions"}]}}',
              403,
            );
          }),
        );

        await expectLater(
          api.updateFileConditional(
            fileId: 'lock1',
            bytes: const [1],
            mimeType: 'application/json',
          ),
          throwsA(
            isA<DriveWritePermissionDeniedException>().having(
              (e) => e.toString(),
              'mensaje',
              contains('todavía no te dio permiso para editar'),
            ),
          ),
        );
        // Un 403 por cuota no se confunde con falta de permiso.
        final quota = GoogleDriveRestApiClient(
          accessTokenProvider: () async => 'token',
          httpClient: MockClient((req) async {
            return http.Response(
              '{"error":{"code":403,"message":"Rate limit","errors":[{"reason":"userRateLimitExceeded"}]}}',
              403,
            );
          }),
        );
        await expectLater(
          quota.updateFileConditional(
            fileId: 'lock1',
            bytes: const [1],
            mimeType: 'application/json',
          ),
          throwsA(isNot(isA<DriveWritePermissionDeniedException>())),
        );
      },
    );

    test(
      'un 401 con sesion renueva el token una vez y reenvia el pedido',
      () async {
        final captured = <http.Request>[];
        var refreshes = 0;
        final api = GoogleDriveRestApiClient(
          accessTokenProvider: () async => 'token-viejo',
          forceRefreshAccessToken: () async {
            refreshes++;
            return 'token-nuevo';
          },
          httpClient: MockClient((req) async {
            captured.add(req);
            if (req.headers['Authorization'] == 'Bearer token-viejo') {
              return http.Response(
                '{"error":{"code":401,"message":"Request had invalid authentication credentials."}}',
                401,
              );
            }
            return http.Response(
              '{"id":"p1","type":"user","role":"writer","emailAddress":"a@b.com"}',
              200,
            );
          }),
        );

        final perm = await api.shareWithEmail(
          fileId: 'carpeta',
          emailAddress: 'a@b.com',
        );
        expect(perm.id, equals('p1'));
        expect(refreshes, equals(1));
        expect(captured, hasLength(2));
        expect(captured.last.headers['Authorization'], 'Bearer token-nuevo');
        expect(captured.last.body, equals(captured.first.body));
      },
    );

    test(
      'un 401 que persiste tras renovar pide volver a iniciar sesion',
      () async {
        final api = GoogleDriveRestApiClient(
          accessTokenProvider: () async => 'token-viejo',
          forceRefreshAccessToken: () async => 'token-tambien-malo',
          httpClient: MockClient(
            (req) async => http.Response(
              '{"error":{"code":401,"message":"Request had invalid authentication credentials."}}',
              401,
            ),
          ),
        );

        await expectLater(
          api.listPermissions('carpeta'),
          throwsA(
            isA<DriveApiException>().having(
              (e) => e.message,
              'message',
              contains('Volvé a iniciar sesión'),
            ),
          ),
        );
      },
    );

    test(
      'EncryptedLocalVaultStore cifra en disco sin texto plano, persiste tras reinicio y detecta manipulación HMAC',
      () async {
        final dir = Directory.systemTemp.createTempSync('boxhome_vault_test_');
        addTearDown(() => dir.deleteSync(recursive: true));

        final vault1 = EncryptedLocalVaultStore(
          directoryPath: dir.path,
          machineSaltOverride: 'test-machine-salt-01',
        );
        await vault1.write('secret_token', 'GOCSPX-super-secreto-123');

        final rawDisk = File(vault1.vaultFilePath).readAsStringSync();
        expect(rawDisk, startsWith('bhvault1:'));
        expect(rawDisk.contains('GOCSPX-super-secreto-123'), isFalse);

        // Segunda instancia (simula reinicio de la app) recupera el secreto
        final vault2 = EncryptedLocalVaultStore(
          directoryPath: dir.path,
          machineSaltOverride: 'test-machine-salt-01',
        );
        expect(
          await vault2.read('secret_token'),
          equals('GOCSPX-super-secreto-123'),
        );

        // Manipular el archivo corrompe el MAC y devuelve null en lugar de datos corruptos
        File(vault1.vaultFilePath).writeAsStringSync('${rawDisk.substring(0, rawDisk.length - 4)}AAAA');
        final vault3 = EncryptedLocalVaultStore(
          directoryPath: dir.path,
          machineSaltOverride: 'test-machine-salt-01',
        );
        expect(await vault3.read('secret_token'), isNull);
      },
    );

    test(
      'FlutterSecureKeyValueStore persiste en bóveda local cifrada cuando libsecret no está activo',
      () async {
        TestWidgetsFlutterBinding.ensureInitialized();
        const channel = MethodChannel(
          'plugins.it_nomads.com/flutter_secure_storage',
        );
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, (call) async {
          throw PlatformException(
            code: 'Libsecret error',
            message: 'secret_service_get_sync: The name is not activatable',
          );
        });
        addTearDown(() {
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(channel, null);
        });

        final dir = Directory.systemTemp.createTempSync('boxhome_vault_fb_');
        addTearDown(() => dir.deleteSync(recursive: true));

        final backend1 = FlutterSecureKeyValueStore(
          const FlutterSecureStorage(),
          EncryptedLocalVaultStore(
            directoryPath: dir.path,
            machineSaltOverride: 'test-machine-salt-02',
          ),
        );
        final store1 = DriveCredentialsStore(backend1);
        await store1.saveOAuthClientConfig(
          const OAuthClientConfig(desktopClientId: 'persist-id-99'),
        );
        expect(store1.isUsingEncryptedVaultFallback, isTrue);
        expect(store1.isUsingEphemeralFallback, isFalse);

        // Nueva instancia tras reinicio conserva el Client ID sin KWallet
        final backend2 = FlutterSecureKeyValueStore(
          const FlutterSecureStorage(),
          EncryptedLocalVaultStore(
            directoryPath: dir.path,
            machineSaltOverride: 'test-machine-salt-02',
          ),
        );
        final store2 = DriveCredentialsStore(backend2);
        final loaded = await store2.readOAuthClientConfig();
        expect(loaded.desktopClientId, equals('persist-id-99'));
      },
    );

    test(
      'extractDriveFolderId soporta URLs de Google Drive, deep links boxhome:// e IDs directos',
      () {
        expect(
          BoxHomeController.extractDriveFolderId(
            'https://drive.google.com/drive/folders/1AbCdEfGhIjKlMnOpQr?usp=sharing',
          ),
          equals('1AbCdEfGhIjKlMnOpQr'),
        );
        expect(
          BoxHomeController.extractDriveFolderId(
            'https://drive.google.com/drive/u/0/folders/1XyZ987654321',
          ),
          equals('1XyZ987654321'),
        );
        expect(
          BoxHomeController.extractDriveFolderId(
            'boxhome://conectar?folder=CarpetaHogar42',
          ),
          equals('CarpetaHogar42'),
        );
        expect(
          BoxHomeController.extractDriveFolderId('  1RawFolderIdOnly  '),
          equals('1RawFolderIdOnly'),
        );
      },
    );

    test(
      'escritura optimista actualiza SQLite local al instante, reporta progreso % y sincroniza lote en segundo plano',
      () async {
        final dir = Directory.systemTemp.createTempSync('boxhome_opt_sync_');
        addTearDown(() => dir.deleteSync(recursive: true));

        final remote = FakeGoogleDriveRemote();
        final store = DriveCredentialsStore(InMemorySecureKeyValueStore());
        final oauth = GoogleOAuthService(credentialsStore: store);
        final connectivity = ControllableConnectivityService(
          initialOnline: true,
        );
        final syncEngine = DriveSyncEngine(
          remote: remote,
          credentialsStore: store,
          workspaceDirectoryPath: dir.path,
          isOnlineCheck: connectivity.checkNow,
        );

        await syncEngine.initializeNewInventoryFolder();

        final controller = BoxHomeController(
          connectivity: connectivity,
          credentialsStore: store,
          oauthService: oauth,
          syncEngine: syncEngine,
          optimisticCloudSync: true,
        );
        addTearDown(controller.dispose);
        await controller.initialize();

        final observedPercents = <int>[];
        controller.addListener(() {
          if (controller.syncUploadProgress != null) {
            observedPercents.add(controller.syncUploadPercent);
          }
        });

        // 2 inserciones rápidas consecutivas se reflejan al instante en local
        final ok1 = await controller.saveAlmacen(ubicacion: 'Garaje Rápido');
        final ok2 = await controller.saveAlmacen(ubicacion: 'Altillo Rápido');
        expect(ok1, isTrue);
        expect(ok2, isTrue);
        expect(
          controller.activeAlmacenes.map((a) => a.ubicacion),
          containsAll(['Garaje Rápido', 'Altillo Rápido']),
        );
        expect(controller.isUploadingChanges, isTrue);

        // Esperar a que termine la subida en segundo plano
        await controller.waitForPendingSync();

        expect(controller.isUploadingChanges, isFalse);
        expect(controller.syncUploadProgress, isNull);
        expect(observedPercents, isNotEmpty);
        expect(observedPercents, contains(100));

        // Verificar que ambos almacenes quedaron realmente guardados en Drive
        final binding = await store.readDriveBinding();
        final remoteDb = await remote.downloadFile(binding!.dbFileId);
        final verifyPath = '${dir.path}/verify_remote.db';
        File(verifyPath).writeAsBytesSync(remoteDb.bytes);
        final checkDb = BoxHomeDatabase.open(verifyPath);
        addTearDown(checkDb.close);
        expect(
          checkDb.getActiveAlmacenes().map((a) => a.ubicacion),
          containsAll(['Garaje Rápido', 'Altillo Rápido']),
        );
      },
    );

    test(
      'permite agregar personas por correo como editor, listarlas y revocar acceso',
      () async {
        final dir = Directory.systemTemp.createTempSync('boxhome_share_');
        addTearDown(() => dir.deleteSync(recursive: true));

        final remote = FakeGoogleDriveRemote();
        final store = DriveCredentialsStore(InMemorySecureKeyValueStore());
        await store.saveSessionTokens(
          OAuthSessionTokens(
            accessToken: 'fake-token',
            expiresAtUtc: DateTime.utc(2099, 1, 1),
            accountEmail: 'propietario@example.com',
            scope: kGoogleDriveFileScope,
          ),
        );
        final engine = DriveSyncEngine(
          remote: remote,
          credentialsStore: store,
          workspaceDirectoryPath: dir.path,
          isOnlineCheck: () async => true,
        );
        await engine.initializeNewInventoryFolder(folderName: 'Casa Compartida');

        final controller = BoxHomeController(
          connectivity: ControllableConnectivityService(initialOnline: true),
          credentialsStore: store,
          oauthService: GoogleOAuthService(credentialsStore: store),
          syncEngine: engine,
        );
        addTearDown(controller.dispose);
        await controller.initialize();

        // Rechaza correo inválido
        expect(await controller.shareInventoryWithEmail('correo-invalido'), isFalse);

        // Comparte con familiar por correo
        expect(
          await controller.shareInventoryWithEmail('familiar@gmail.com'),
          isTrue,
        );
        expect(
          controller.sharedMembers.map((m) => m.emailAddress),
          containsAll(['propietario@example.com', 'familiar@gmail.com']),
        );

        expect(
          remote.lastShareEmailMessage,
          contains('boxhome://conectar?folder='),
        );

        final invited = controller.sharedMembers.firstWhere(
          (m) => m.emailAddress == 'familiar@gmail.com',
        );
        expect(invited.role, equals('writer'));
        expect(invited.isOwner, isFalse);

        // Revoca acceso al familiar
        expect(await controller.revokeSharedMember(invited), isTrue);
        expect(
          controller.sharedMembers.map((m) => m.emailAddress),
          isNot(contains('familiar@gmail.com')),
        );
      },
    );

    test(
      'tras iniciar sesion crea el inventario solo si no hay y reutiliza el existente en otro dispositivo',
      () async {
        final dirA = Directory.systemTemp.createTempSync('boxhome_auto_a_');
        final dirB = Directory.systemTemp.createTempSync('boxhome_auto_b_');
        addTearDown(() {
          dirA.deleteSync(recursive: true);
          dirB.deleteSync(recursive: true);
        });

        final remote = FakeGoogleDriveRemote();

        Future<BoxHomeController> buildController(
          Directory dir, {
          FakeGoogleDriveRemote? remoteOverride,
        }) async {
          final store = DriveCredentialsStore(InMemorySecureKeyValueStore());
          await store.saveSessionTokens(
            OAuthSessionTokens(
              accessToken: 'fake-token',
              expiresAtUtc: DateTime.utc(2099, 1, 1),
              accountEmail: 'propietario@example.com',
              scope: kGoogleDriveFileScope,
            ),
          );
          final controller = BoxHomeController(
            connectivity: ControllableConnectivityService(initialOnline: true),
            credentialsStore: store,
            oauthService: GoogleOAuthService(credentialsStore: store),
            syncEngine: DriveSyncEngine(
              remote: remoteOverride ?? remote,
              credentialsStore: store,
              workspaceDirectoryPath: dir.path,
              isOnlineCheck: () async => true,
            ),
          );
          addTearDown(controller.dispose);
          await controller.initialize();
          return controller;
        }

        // Primer dispositivo: no hay inventario en Drive -> antes de crear
        // se pregunta si la persona fue invitada.
        final first = await buildController(dirA);
        expect(first.driveBinding, isNull);
        await first.setUpInventoryAfterSignIn();
        expect(first.needsFirstInventoryChoice, isTrue);
        expect(first.driveBinding, isNull);
        await first.createFirstInventory();
        expect(first.needsFirstInventoryChoice, isFalse);
        final created = first.driveBinding;
        expect(created, isNotNull);
        expect(created!.readOnly, isFalse);

        // Segundo dispositivo, misma cuenta: se vincula al existente sin
        // crear otro.
        final second = await buildController(dirB);
        await second.setUpInventoryAfterSignIn();
        expect(second.needsFirstInventoryChoice, isFalse);
        expect(second.driveBinding?.folderId, equals(created.folderId));
        expect(
          await second.syncEngine.discoverExistingInventoryFolders(),
          hasLength(1),
        );

        // Cuenta invitada sin inventario propio que elige "Me invitaron": no
        // se crea nada y se la lleva al escáner (QR o enlace boxhome://).
        final dirC = Directory.systemTemp.createTempSync('boxhome_auto_c_');
        addTearDown(() => dirC.deleteSync(recursive: true));
        final guestRemote = FakeGoogleDriveRemote();
        final guest = await buildController(dirC, remoteOverride: guestRemote);
        await guest.setUpInventoryAfterSignIn();
        expect(guest.needsFirstInventoryChoice, isTrue);
        guest.chooseInvitedInventory();
        expect(guest.needsFirstInventoryChoice, isFalse);
        expect(guest.view, equals(BoxHomeView.qrScanner));
        expect(guest.driveBinding, isNull);
        expect(
          await guest.syncEngine.discoverExistingInventoryFolders(),
          isEmpty,
        );
      },
    );

    test(
      'habilita lectura sin cuenta (anyone: reader), conecta invitado solo lectura y bloquea escrituras',
      () async {
        final ownerDir = Directory.systemTemp.createTempSync('boxhome_ro_own_');
        final guestDir = Directory.systemTemp.createTempSync('boxhome_ro_gst_');
        addTearDown(() {
          ownerDir.deleteSync(recursive: true);
          guestDir.deleteSync(recursive: true);
        });

        final remote = FakeGoogleDriveRemote();

        // 1. Propietario inicializa carpeta, crea un almacén y activa lectura sin cuenta
        final ownerStore = DriveCredentialsStore(InMemorySecureKeyValueStore());
        await ownerStore.saveSessionTokens(
          OAuthSessionTokens(
            accessToken: 'owner-token',
            expiresAtUtc: DateTime.utc(2099, 1, 1),
            accountEmail: 'dueno@example.com',
            scope: kGoogleDriveFileScope,
          ),
        );
        final ownerEngine = DriveSyncEngine(
          remote: remote,
          credentialsStore: ownerStore,
          workspaceDirectoryPath: ownerDir.path,
          isOnlineCheck: () async => true,
        );
        final binding = await ownerEngine.initializeNewInventoryFolder(
          folderName: 'Casa Pública',
        );
        final ownerController = BoxHomeController(
          connectivity: ControllableConnectivityService(initialOnline: true),
          credentialsStore: ownerStore,
          oauthService: GoogleOAuthService(credentialsStore: ownerStore),
          syncEngine: ownerEngine,
        );
        addTearDown(ownerController.dispose);
        await ownerController.initialize();
        expect(
          await ownerController.saveAlmacen(ubicacion: 'Depósito Familiar'),
          isTrue,
        );
        // La lectura sin cuenta se habilita sola al refrescar los permisos
        await ownerController.refreshSharedMembers(silent: true);
        expect(ownerController.isPublicReadOnlyEnabled, isTrue);

        // 2. Invitado sin sesión conecta por QR en modo solo lectura
        final guestStore = DriveCredentialsStore(InMemorySecureKeyValueStore());
        final guestEngine = DriveSyncEngine(
          remote: remote,
          credentialsStore: guestStore,
          workspaceDirectoryPath: guestDir.path,
          isOnlineCheck: () async => true,
        );
        final guestController = BoxHomeController(
          connectivity: ControllableConnectivityService(initialOnline: true),
          credentialsStore: guestStore,
          oauthService: GoogleOAuthService(credentialsStore: guestStore),
          syncEngine: guestEngine,
        );
        addTearDown(guestController.dispose);
        await guestController.initialize();

        expect(guestController.isSignedIn, isFalse);
        expect(
          await guestController.connectAnonymousReadOnlyFolder(binding.folderId),
          isTrue,
        );
        expect(guestController.isReadOnlyGuest, isTrue);
        expect(
          guestController.activeAlmacenes.map((a) => a.ubicacion),
          contains('Depósito Familiar'),
        );

        // 3. Escrituras bloqueadas en modo solo lectura
        expect(
          await guestController.saveAlmacen(ubicacion: 'Intento Bloqueado'),
          isFalse,
        );
        expect(
          guestController.activeAlmacenes.map((a) => a.ubicacion),
          isNot(contains('Intento Bloqueado')),
        );
      },
    );

    test(
      'invitado sin cuenta lee por la URL pública con el db del QR, sin Clave de API',
      () async {
        final ownerDir = Directory.systemTemp.createTempSync('boxhome_pub_own_');
        final guestDir = Directory.systemTemp.createTempSync('boxhome_pub_gst_');
        addTearDown(() {
          ownerDir.deleteSync(recursive: true);
          guestDir.deleteSync(recursive: true);
        });

        final remote = FakeGoogleDriveRemote();
        final ownerStore = DriveCredentialsStore(InMemorySecureKeyValueStore());
        await ownerStore.saveSessionTokens(
          OAuthSessionTokens(
            accessToken: 'owner-token',
            expiresAtUtc: DateTime.utc(2099, 1, 1),
            accountEmail: 'dueno@example.com',
            scope: kGoogleDriveFileScope,
          ),
        );
        final ownerEngine = DriveSyncEngine(
          remote: remote,
          credentialsStore: ownerStore,
          workspaceDirectoryPath: ownerDir.path,
          isOnlineCheck: () async => true,
        );
        final binding = await ownerEngine.initializeNewInventoryFolder(
          folderName: 'Casa QR',
        );
        final ownerController = BoxHomeController(
          connectivity: ControllableConnectivityService(initialOnline: true),
          credentialsStore: ownerStore,
          oauthService: GoogleOAuthService(credentialsStore: ownerStore),
          syncEngine: ownerEngine,
        );
        addTearDown(ownerController.dispose);
        await ownerController.initialize();
        expect(
          await ownerController.saveAlmacen(ubicacion: 'Altillo'),
          isTrue,
        );
        final inviteUri = ownerController.shareInviteUri;
        expect(
          inviteUri,
          'boxhome://conectar?folder=${binding.folderId}&db=${binding.dbFileId}',
        );

        final guestStore = DriveCredentialsStore(InMemorySecureKeyValueStore());
        final guestController = BoxHomeController(
          connectivity: ControllableConnectivityService(initialOnline: true),
          credentialsStore: guestStore,
          oauthService: GoogleOAuthService(credentialsStore: guestStore),
          syncEngine: DriveSyncEngine(
            remote: remote,
            credentialsStore: guestStore,
            workspaceDirectoryPath: guestDir.path,
            isOnlineCheck: () async => true,
          ),
        );
        addTearDown(guestController.dispose);
        await guestController.initialize();

        // Sin `anyone: reader` la URL pública no sirve.
        for (final perm in await remote.listPermissions(binding.folderId)) {
          if (perm.type == 'anyone') {
            await remote.revokePermission(
              fileId: binding.folderId,
              permissionId: perm.id,
            );
          }
        }
        expect(
          await guestController.connectAnonymousReadOnlyFolder(inviteUri),
          isFalse,
        );
        expect(guestController.isReadOnlyGuest, isFalse);

        await ownerController.refreshSharedMembers(silent: true);
        expect(ownerController.isPublicReadOnlyEnabled, isTrue);

        // La carpeta no se puede listar sin cuenta: igual entra con el db.
        remote.inaccessibleIds.add(binding.folderId);
        expect(
          await guestController.connectAnonymousReadOnlyFolder(inviteUri),
          isTrue,
        );
        expect(remote.publicDownloadCalls, greaterThan(0));
        expect(guestController.isReadOnlyGuest, isTrue);
        expect(
          guestController.activeAlmacenes.map((a) => a.ubicacion),
          contains('Altillo'),
        );
        expect(
          await guestController.saveAlmacen(ubicacion: 'Bloqueado'),
          isFalse,
        );
      },
    );
  });
}
