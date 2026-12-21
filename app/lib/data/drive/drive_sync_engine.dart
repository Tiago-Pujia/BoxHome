import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

import '../local/boxhome_database.dart';
import '../local/schema_sql.dart';
import '../models/inventory_models.dart';
import 'drive_api_client.dart';
import 'drive_credentials_store.dart';

const Duration kInventoryLockTtl = Duration(seconds: 60);

class OfflineOperationBlockedException implements Exception {
  const OfflineOperationBlockedException([
    this.message =
        'Sin conexión a Internet. BoxHome necesita conexión activa para consultar o editar.',
  ]);

  final String message;

  @override
  String toString() => message;
}

class LockBusyException implements Exception {
  const LockBusyException({
    required this.holderDeviceId,
    required this.expiresAtUtc,
  });

  final String holderDeviceId;
  final DateTime expiresAtUtc;

  @override
  String toString() =>
      'Otra persona de la casa está guardando cambios en este momento '
      '(dispositivo $holderDeviceId, expira ${formatUtcIso8601(expiresAtUtc)}).';
}

class LockConflictException implements Exception {
  const LockConflictException([
    this.message =
        'Otro dispositivo tomó el bloqueo simultáneamente (HTTP 412). Probá de nuevo en unos segundos.',
  ]);

  final String message;

  @override
  String toString() => message;
}

class PickerAuthorizationRequiredException implements Exception {
  const PickerAuthorizationRequiredException(this.folderId);

  final String folderId;

  @override
  String toString() =>
      'La carpeta $folderId aún no está autorizada bajo drive.file para esta '
      'cuenta. Autorizála con Google Picker para continuar.';
}

class AnonymousReadOnlyNotEnabledException implements Exception {
  const AnonymousReadOnlyNotEnabledException(this.folderId, {this.details});

  final String folderId;

  /// Respuesta de Google Drive que causó el rechazo, para diagnóstico.
  final String? details;

  @override
  String toString() {
    const base =
        'Todavía no se puede ver este inventario sin cuenta. Iniciá sesión con Google o pedile al dueño que abra BoxHome con conexión para habilitar el acceso.';
    final d = details?.trim() ?? '';
    return d.isEmpty ? base : '$base (Google: $d)';
  }
}

class LockPayload {
  const LockPayload({
    required this.status,
    this.deviceId,
    this.expiresAtUtc,
  });

  final String status; // 'free' | 'locked'
  final String? deviceId;
  final DateTime? expiresAtUtc;

  static const LockPayload free = LockPayload(status: 'free');

  bool isAvailableFor({
    required String requestingDeviceId,
    required DateTime nowUtc,
  }) {
    if (status == 'free') return true;
    if (deviceId == requestingDeviceId) return true;
    if (expiresAtUtc == null) return true;
    return !nowUtc.isBefore(expiresAtUtc!);
  }

  Map<String, dynamic> toJson() => {
    'status': status,
    'device_id': deviceId,
    'expires_at': expiresAtUtc != null ? formatUtcIso8601(expiresAtUtc) : null,
  };

  List<int> toUtf8Bytes() => utf8.encode(jsonEncode(toJson()));

  factory LockPayload.fromUtf8Bytes(List<int> bytes) {
    if (bytes.isEmpty) return LockPayload.free;
    final raw = utf8.decode(bytes).trim();
    if (raw.isEmpty) return LockPayload.free;
    final json = jsonDecode(raw) as Map<String, dynamic>;
    final status = (json['status'] as String?)?.trim() ?? 'free';
    final deviceId = json['device_id'] as String?;
    final expiresRaw = json['expires_at'] as String?;
    return LockPayload(
      status: status == 'locked' ? 'locked' : 'free',
      deviceId: deviceId,
      expiresAtUtc: expiresRaw != null && expiresRaw.trim().isNotEmpty
          ? DateTime.parse(expiresRaw).toUtc()
          : null,
    );
  }
}

class AcquiredInventoryLock {
  const AcquiredInventoryLock({
    required this.lockFileId,
    required this.etag,
    required this.deviceId,
    required this.expiresAtUtc,
  });

  final String lockFileId;
  final String? etag;
  final String deviceId;
  final DateTime expiresAtUtc;
}

class SyncLogEntry {
  const SyncLogEntry({
    required this.timestampIso,
    required this.operation,
    required this.detail,
  });

  final String timestampIso;
  final String operation;
  final String detail;
}

/// Motor central de sincronización y bloqueo exclusivo de BoxHome sobre
/// Google Drive REST API v3 siguiendo estrictamente `docs/arquitectura.md`.
class DriveSyncEngine {
  DriveSyncEngine({
    required this.remote,
    required this.credentialsStore,
    required this.workspaceDirectoryPath,
    required this.isOnlineCheck,
    this.supportedDbVersion = kSupportedDbUserVersion,
    this.migrations = const [],
    this.lockTtl = kInventoryLockTtl,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final DriveRemoteDataSource remote;
  final DriveCredentialsStore credentialsStore;
  final String workspaceDirectoryPath;
  final Future<bool> Function() isOnlineCheck;
  final int supportedDbVersion;
  final List<SqliteMigrationStep> migrations;
  final Duration lockTtl;
  final DateTime Function() _clock;

  final List<SyncLogEntry> _syncLog = [];

  List<SyncLogEntry> get syncLog => List.unmodifiable(_syncLog);

  String get workingDbPath => p.join(workspaceDirectoryPath, 'inventario.db');
  String get _stagingDbPath =>
      p.join(workspaceDirectoryPath, 'inventario.staging.db');
  String get _fallbackBakPath =>
      p.join(workspaceDirectoryPath, 'inventario.bak.db');

  /// Copia byte a byte del último `inventario.db` remoto conocido (bajado o
  /// subido por este dispositivo). A diferencia de [workingDbPath], nunca
  /// contiene cambios locales optimistas pendientes de subir.
  String get _remoteSnapshotPath =>
      p.join(workspaceDirectoryPath, 'inventario.remote.db');

  /// Se activa si reutilizar la instantánea en una escritura terminó en `412`:
  /// desde ese momento las escrituras de la sesión vuelven a descargar siempre.
  bool _snapshotReuseOnWriteDisabled = false;

  void recordLog(String operation, String detail) {
    _syncLog.insert(
      0,
      SyncLogEntry(
        timestampIso: formatUtcIso8601(_clock()),
        operation: operation,
        detail: detail,
      ),
    );
    if (_syncLog.length > 32) {
      _syncLog.removeRange(32, _syncLog.length);
    }
    if (Platform.environment['BOXHOME_LOG_STDOUT'] == '1') {
      stdout.writeln('[SYNC] $operation · $detail');
    }
  }

  Future<void> _assertOnline() async {
    if (!await isOnlineCheck()) {
      throw const OfflineOperationBlockedException();
    }
  }

  /// Bytes de la instantánea local si coinciden con el `md5Checksum` remoto.
  Future<Uint8List?> _snapshotBytesMatching(DriveFileMetadata meta) async {
    final remoteMd5 = meta.md5Checksum?.trim().toLowerCase() ?? '';
    if (remoteMd5.isEmpty) return null;
    final file = File(_remoteSnapshotPath);
    if (!file.existsSync()) return null;
    final bytes = await file.readAsBytes();
    if (md5.convert(bytes).toString() != remoteMd5) return null;
    return bytes;
  }

  Future<void> _saveRemoteSnapshot(List<int> bytes) async {
    final target = File(_remoteSnapshotPath);
    final tmp = File('$_remoteSnapshotPath.tmp');
    await tmp.writeAsBytes(bytes, flush: true);
    if (target.existsSync()) target.deleteSync();
    await tmp.rename(target.path);
  }

  /// Borra la copia local del inventario (base de trabajo, staging, respaldo
  /// e instantánea remota). Se usa al cerrar sesión para que el dispositivo
  /// no siga mostrando datos de la cuenta anterior. La conexión de lectura
  /// tiene que estar cerrada antes de llamarlo.
  Future<void> clearLocalWorkspace() async {
    final paths = [
      workingDbPath,
      '$workingDbPath-wal',
      '$workingDbPath-shm',
      '$workingDbPath-journal',
      _stagingDbPath,
      _fallbackBakPath,
      _remoteSnapshotPath,
      '$_remoteSnapshotPath.tmp',
      p.join(workspaceDirectoryPath, 'inventario.init.db'),
    ];
    for (final path in paths) {
      final file = File(path);
      if (file.existsSync()) await file.delete();
    }
    _snapshotReuseOnWriteDisabled = false;
    recordLog('LOCAL_WORKSPACE_CLEARED', 'Copia local del inventario borrada');
  }

  void _discardRemoteSnapshot() {
    final file = File(_remoteSnapshotPath);
    if (file.existsSync()) file.deleteSync();
  }

  /// Lee `inventario.db` remoto: primero sus metadatos y, si el `md5Checksum`
  /// coincide con la instantánea local, se ahorra la descarga del contenido.
  ///
  /// Con `publicRead` (lectura sin cuenta) no hay metadatos: se baja el
  /// contenido por la URL pública de Drive, sin sesión ni Clave de API.
  Future<({DriveDownloadedFile file, bool fromSnapshot})> _fetchRemoteDb(
    String dbFileId, {
    required bool allowSnapshot,
    bool publicRead = false,
  }) async {
    if (publicRead) {
      final bytes = await remote.downloadPublicFileContent(dbFileId);
      return (
        file: DriveDownloadedFile(
          metadata: DriveFileMetadata(
            id: dbFileId,
            name: 'inventario.db',
            mimeType: 'application/x-sqlite3',
            md5Checksum: md5.convert(bytes).toString(),
          ),
          bytes: bytes,
        ),
        fromSnapshot: false,
      );
    }
    final meta = await remote.getMetadata(dbFileId);
    if (allowSnapshot) {
      final cached = await _snapshotBytesMatching(meta);
      if (cached != null) {
        recordLog(
          'SNAPSHOT_HIT',
          'inventario.db sin cambios remotos (md5 ${meta.md5Checksum}); se omite la descarga',
        );
        return (
          file: DriveDownloadedFile(metadata: meta, bytes: cached),
          fromSnapshot: true,
        );
      }
    }
    final downloaded = await remote.downloadFile(dbFileId, knownMetadata: meta);
    return (file: downloaded, fromSnapshot: false);
  }

  /// Inicializa por primera vez una carpeta raíz en Google Drive creando una
  /// única instancia de `inventario.db`, `inventario.db.lock` (`"free"`),
  /// `inventario.db.bak` y la subcarpeta `/fotos/`.
  /// `true` si hay datos cargados en el SQLite local sin carpeta de Drive
  /// vinculada (se usó la app sin iniciar sesión).
  Future<bool> hasLocalDataWithoutBinding() async {
    if (await credentialsStore.readDriveBinding() != null) return false;
    if (!File(workingDbPath).existsSync()) return false;
    final db = BoxHomeDatabase.open(
      workingDbPath,
      supportedVersion: supportedDbVersion,
      migrations: migrations,
      clock: _clock,
    );
    try {
      final row = db.rawDb.select(
        'SELECT (SELECT COUNT(*) FROM tbl_almacen) + '
        '(SELECT COUNT(*) FROM tbl_caja) + '
        '(SELECT COUNT(*) FROM tbl_producto_x_caja) + '
        '(SELECT COUNT(*) FROM tbl_catalogo) AS total;',
      ).first;
      return ((row['total'] as int?) ?? 0) > 0;
    } finally {
      db.close();
    }
  }

  /// Crea la carpeta del inventario en Drive. Si había datos cargados sin
  /// sesión ([hasLocalDataWithoutBinding]), se suben en lugar de arrancar de
  /// cero: las fotos locales se suben a `/fotos/` con [readLocalPhoto] y sus
  /// `fileId` se reescriben en SQLite ([onLocalPhotoUploaded] permite
  /// conservarlas en caché con el id nuevo).
  Future<DriveInventoryBinding> initializeNewInventoryFolder({
    String folderName = 'BoxHome — Inventario Familiar',
    Future<List<int>?> Function(String photoId)? readLocalPhoto,
    Future<void> Function(String newFileId, List<int> bytes)?
    onLocalPhotoUploaded,
  }) async {
    await _assertOnline();
    Directory(workspaceDirectoryPath).createSync(recursive: true);
    final migrateLocal = await hasLocalDataWithoutBinding();

    final folder = await remote.createFolder(name: folderName);
    final fotosFolder = await remote.createFolder(
      name: 'fotos',
      parentId: folder.id,
    );

    // Preparar el SQLite inicial con user_version = supportedDbVersion: una
    // copia de los datos locales o uno limpio.
    final initPath = p.join(workspaceDirectoryPath, 'inventario.init.db');
    final initFile = File(initPath);
    if (initFile.existsSync()) initFile.deleteSync();
    if (migrateLocal) {
      await File(workingDbPath).copy(initPath);
    }

    final tempDb = BoxHomeDatabase.open(
      initPath,
      supportedVersion: supportedDbVersion,
      migrations: migrations,
      clock: _clock,
    );
    try {
      if (migrateLocal) {
        final uploaded = await _uploadLocalPhotos(
          db: tempDb,
          fotosFolderId: fotosFolder.id,
          readLocalPhoto: readLocalPhoto,
          onLocalPhotoUploaded: onLocalPhotoUploaded,
        );
        recordLog(
          'INIT_FOLDER_LOCAL_DATA',
          'Datos cargados sin sesión subidos a Drive ($uploaded foto(s))',
        );
      }
      tempDb.verifyIntegrity();
    } finally {
      tempDb.close();
    }

    final initialDbBytes = await initFile.readAsBytes();
    final dbMeta = await remote.createFileOnce(
      name: 'inventario.db',
      parentId: folder.id,
      mimeType: 'application/x-sqlite3',
      bytes: initialDbBytes,
      keepRevisionForever: true,
    );

    // Regla crítica de agents.md: inicializar inventario.db.lock UNA SOLA VEZ
    final lockMeta = await remote.createFileOnce(
      name: 'inventario.db.lock',
      parentId: folder.id,
      mimeType: 'application/json',
      bytes: LockPayload.free.toUtf8Bytes(),
    );

    final bakMeta = await remote.createFileOnce(
      name: 'inventario.db.bak',
      parentId: folder.id,
      mimeType: 'application/x-sqlite3',
      bytes: initialDbBytes,
    );

    await initFile.copy(workingDbPath);
    initFile.deleteSync();
    await _saveRemoteSnapshot(initialDbBytes);

    final nowIso = formatUtcIso8601(_clock());
    final binding = DriveInventoryBinding(
      folderId: folder.id,
      folderName: folder.name,
      dbFileId: dbMeta.id,
      lockFileId: lockMeta.id,
      fotosFolderId: fotosFolder.id,
      backupFileId: bakMeta.id,
      lastKnownDbEtag: dbMeta.versionTag,
      lastKnownLockEtag: lockMeta.versionTag,
      lastSyncAtIso: nowIso,
    );

    await credentialsStore.saveDriveBinding(binding);
    recordLog(
      'INIT_FOLDER',
      'Carpeta "${folder.name}" inicializada (db=${dbMeta.id}, lock=${lockMeta.id})',
    );
    return binding;
  }

  /// Sube a `/fotos/` las fotos referenciadas en [db] que están solo en la
  /// caché local y reemplaza sus ids por los `fileId` de Drive.
  Future<int> _uploadLocalPhotos({
    required BoxHomeDatabase db,
    required String fotosFolderId,
    Future<List<int>?> Function(String photoId)? readLocalPhoto,
    Future<void> Function(String newFileId, List<int> bytes)?
    onLocalPhotoUploaded,
  }) async {
    if (readLocalPhoto == null) return 0;
    final mapping = <String, String>{};
    for (final oldId in db.allReferencedPhotoIds()) {
      final bytes = await readLocalPhoto(oldId);
      if (bytes == null || bytes.isEmpty) continue;
      final meta = await remote.createFileOnce(
        name: 'bh_${_clock().millisecondsSinceEpoch}_$oldId.jpg',
        parentId: fotosFolderId,
        mimeType: 'image/jpeg',
        bytes: bytes,
      );
      mapping[oldId] = meta.id;
      await onLocalPhotoUploaded?.call(meta.id, bytes);
    }
    if (mapping.isEmpty) return 0;
    db.runInTransaction(() {
      for (final table in const [
        'tbl_almacen',
        'tbl_caja',
        'tbl_producto_x_caja',
      ]) {
        final rows = db.rawDb.select(
          'SELECT rowid AS rid, fotos FROM $table WHERE fotos IS NOT NULL;',
        );
        for (final r in rows) {
          final ids = decodeFotosJson(r['fotos']);
          if (!ids.any(mapping.containsKey)) continue;
          final next = [for (final id in ids) mapping[id] ?? id];
          db.rawDb.execute('UPDATE $table SET fotos = ? WHERE rowid = ?;', [
            jsonEncode(next),
            r['rid'],
          ]);
        }
      }
    });
    return mapping.length;
  }

  /// Lista las carpetas de inventario BoxHome ya existentes y accesibles en
  /// la cuenta de Google Drive del usuario bajo `drive.file`.
  Future<List<DriveFileMetadata>> discoverExistingInventoryFolders() async {
    await _assertOnline();
    return remote.findInventoryFolders();
  }

  /// Lista las personas/permisos con acceso a la carpeta compartida en Drive.
  Future<List<DrivePermissionRecord>> listFolderPermissions(
    String folderId,
  ) async {
    await _assertOnline();
    return remote.listPermissions(folderId);
  }

  /// Otorga permiso de edición (`writer`) en la carpeta del inventario a un correo.
  Future<DrivePermissionRecord> shareFolderWithEmail({
    required String folderId,
    required String emailAddress,
    String role = 'writer',
    String? emailMessage,
  }) async {
    await _assertOnline();
    final created = await remote.shareWithEmail(
      fileId: folderId,
      emailAddress: emailAddress,
      role: role,
      emailMessage: emailMessage,
    );
    recordLog(
      'SHARE_FOLDER',
      'Acceso ($role) otorgado a ${created.emailAddress ?? emailAddress.trim()}',
    );
    return created;
  }

  /// Revoca un permiso existente sobre la carpeta del inventario.
  Future<void> revokeFolderPermission({
    required String folderId,
    required String permissionId,
  }) async {
    await _assertOnline();
    await remote.revokePermission(
      fileId: folderId,
      permissionId: permissionId,
    );
    recordLog('REVOKE_SHARE', 'Permiso $permissionId revocado en carpeta $folderId');
  }

  /// Habilita lectura pública por enlace (`anyone: reader`) sobre la carpeta
  /// para que cualquier persona que escanee el QR pueda ver sin iniciar sesión.
  Future<DrivePermissionRecord> enablePublicReadOnlyAccess(
    String folderId,
  ) async {
    await _assertOnline();
    final created = await remote.shareWithAnyoneReadOnly(folderId);
    recordLog(
      'SHARE_PUBLIC_READONLY',
      'Lectura sin cuenta habilitada en carpeta $folderId',
    );
    return created;
  }

  /// Vincula una carpeta existente de Google Drive localizando sus `fileId`
  /// únicos sin duplicar jamás `inventario.db.lock`.
  Future<DriveInventoryBinding> bindExistingInventoryFolder(
    String folderId, {
    String? fallbackFolderName,
    bool readOnly = false,
    List<String> authorizedFileIds = const [],
    String? publicDbFileId,
  }) async {
    await _assertOnline();
    final publicDbId = publicDbFileId?.trim() ?? '';
    if (readOnly && publicDbId.isNotEmpty) {
      return _bindPublicReadOnlyFolder(
        folderId,
        dbFileId: publicDbId,
        folderName: fallbackFolderName,
      );
    }
    DriveFileMetadata? folderMeta;
    final children = <DriveFileMetadata>[];
    try {
      folderMeta = await remote.getMetadata(folderId);
      children.addAll(await remote.listChildrenInFolder(folderId));
    } on DriveResourceNotAccessibleException catch (e) {
      final details = 'HTTP ${e.statusCode}: ${e.details ?? 'sin detalle'}';
      if (readOnly) {
        recordLog('LINK_FOLDER_READONLY_DENIED', details);
        throw AnonymousReadOnlyNotEnabledException(folderId, details: details);
      }
      // Con drive.file la carpeta del dueño no queda autorizada al elegir
      // sus archivos en Google Picker: se sigue con los archivos elegidos.
      recordLog('LINK_FOLDER_LIST_DENIED', details);
      if (authorizedFileIds.isEmpty) {
        throw PickerAuthorizationRequiredException(folderId);
      }
    }
    for (final id in authorizedFileIds) {
      if (id.isEmpty || children.any((f) => f.id == id)) continue;
      try {
        children.add(await remote.getMetadata(id));
      } on DriveResourceNotAccessibleException catch (e) {
        recordLog(
          'LINK_FOLDER_PICKED_DENIED',
          '$id → HTTP ${e.statusCode}: ${e.details ?? 'sin detalle'}',
        );
      }
    }

    DriveFileMetadata? findByName(String name, {bool folder = false}) {
      for (final f in children) {
        final isFolder = f.mimeType == 'application/vnd.google-apps.folder';
        if (f.name == name && isFolder == folder && !f.trashed) {
          return f;
        }
      }
      return null;
    }

    final dbFile = findByName('inventario.db');
    final lockFile = findByName('inventario.db.lock');
    if (readOnly) {
      if (dbFile == null) {
        const details = 'la carpeta no muestra inventario.db sin cuenta';
        recordLog('LINK_FOLDER_READONLY_DENIED', details);
        throw AnonymousReadOnlyNotEnabledException(folderId, details: details);
      }
    } else if (dbFile == null || lockFile == null) {
      recordLog(
        'LINK_FOLDER_MISSING_FILES',
        'Faltan: ${[if (dbFile == null) 'inventario.db', if (lockFile == null) 'inventario.db.lock'].join(', ')} '
            '(visibles: ${children.map((f) => f.name).join(', ')})',
      );
      throw PickerAuthorizationRequiredException(folderId);
    }

    var fotosFolder = findByName('fotos', folder: true);
    // Un invitado que no eligió `fotos` en Google Picker no la ve: crear una
    // propia duplica la carpeta y deja un archivo ajeno que impide al dueño
    // quitarle el acceso. Sus fotos van a la raíz del inventario.
    final folderIsMine = folderMeta?.ownedByMe ?? true;
    if (!readOnly && folderIsMine) {
      fotosFolder ??= await remote.createFolder(
        name: 'fotos',
        parentId: folderId,
      );
    }
    final bakFile = findByName('inventario.db.bak');

    final binding = DriveInventoryBinding(
      folderId: folderId,
      folderName: (folderMeta?.name.isNotEmpty ?? false)
          ? folderMeta!.name
          : (fallbackFolderName ?? 'Inventario Compartido'),
      dbFileId: dbFile.id,
      lockFileId: lockFile?.id ?? '',
      fotosFolderId: fotosFolder?.id ?? '',
      backupFileId: bakFile?.id,
      lastKnownDbEtag: dbFile.versionTag,
      lastKnownLockEtag: lockFile?.versionTag,
      readOnly: readOnly,
    );

    await credentialsStore.saveDriveBinding(binding);
    await syncReadFromDrive(overrideBinding: binding);
    final updated = (await credentialsStore.readDriveBinding()) ?? binding;
    recordLog(
      readOnly ? 'LINK_FOLDER_READONLY' : 'LINK_FOLDER',
      readOnly
          ? 'Carpeta vinculada en modo solo lectura (${updated.folderName})'
          : 'Carpeta vinculada (${updated.folderName}, lock=${updated.lockFileId})',
    );
    return updated;
  }

  /// Lectura sin cuenta con el `fileId` de `inventario.db` que trae el QR: no
  /// lista la carpeta ni lee metadatos (eso exige sesión o Clave de API), solo
  /// baja la base por la URL pública de Drive (`anyone: reader`).
  Future<DriveInventoryBinding> _bindPublicReadOnlyFolder(
    String folderId, {
    required String dbFileId,
    String? folderName,
  }) async {
    final binding = DriveInventoryBinding(
      folderId: folderId,
      folderName: (folderName?.trim().isNotEmpty ?? false)
          ? folderName!.trim()
          : 'Inventario Compartido',
      dbFileId: dbFileId,
      lockFileId: '',
      fotosFolderId: '',
      readOnly: true,
    );
    try {
      await syncReadFromDrive(overrideBinding: binding);
    } on DriveResourceNotAccessibleException catch (e) {
      final details = 'HTTP ${e.statusCode}: ${e.details ?? 'sin detalle'}';
      recordLog('LINK_FOLDER_READONLY_DENIED', details);
      throw AnonymousReadOnlyNotEnabledException(folderId, details: details);
    }
    final updated = (await credentialsStore.readDriveBinding()) ?? binding;
    recordLog(
      'LINK_FOLDER_READONLY',
      'Carpeta vinculada en modo solo lectura (${updated.folderName}, descarga pública)',
    );
    return updated;
  }

  /// Adquiere de manera atómica `inventario.db.lock` mediante `If-Match: <etag>`.
  Future<AcquiredInventoryLock> acquireLock({
    DriveInventoryBinding? overrideBinding,
  }) async {
    await _assertOnline();
    final binding = overrideBinding ?? await credentialsStore.readDriveBinding();
    if (binding == null) {
      throw StateError('No hay carpeta de Google Drive vinculada.');
    }

    final deviceId = await credentialsStore.getOrCreateDeviceId();
    final currentLockFile = await remote.downloadFile(binding.lockFileId);
    final currentPayload = LockPayload.fromUtf8Bytes(currentLockFile.bytes);
    final nowUtc = _clock().toUtc();

    if (!currentPayload.isAvailableFor(
      requestingDeviceId: deviceId,
      nowUtc: nowUtc,
    )) {
      recordLog(
        'LOCK_BUSY',
        '.lock retenido por ${currentPayload.deviceId} hasta ${formatUtcIso8601(currentPayload.expiresAtUtc)}',
      );
      throw LockBusyException(
        holderDeviceId: currentPayload.deviceId ?? 'otro-dispositivo',
        expiresAtUtc: currentPayload.expiresAtUtc ?? nowUtc.add(lockTtl),
      );
    }

    final expiresAtUtc = nowUtc.add(lockTtl);
    final nextPayload = LockPayload(
      status: 'locked',
      deviceId: deviceId,
      expiresAtUtc: expiresAtUtc,
    );

    final attemptedEtag = currentLockFile.metadata.versionTag;
    try {
      final updatedMeta = await remote.updateFileConditional(
        fileId: binding.lockFileId,
        bytes: nextPayload.toUtf8Bytes(),
        mimeType: 'application/json',
        ifMatchEtag: attemptedEtag,
      );
      final nextBinding = binding.copyWith(
        lastKnownLockEtag: updatedMeta.versionTag,
      );
      await credentialsStore.saveDriveBinding(nextBinding);
      recordLog(
        'LOCK_ACQUIRE',
        'If-Match $attemptedEtag → ${updatedMeta.versionTag} (TTL ${lockTtl.inSeconds}s)',
      );
      return AcquiredInventoryLock(
        lockFileId: binding.lockFileId,
        etag: updatedMeta.versionTag,
        deviceId: deviceId,
        expiresAtUtc: expiresAtUtc,
      );
    } on DrivePreconditionFailedException {
      recordLog(
        '412_PRECONDITION',
        'If-Match $attemptedEtag rechazado al adquirir .lock',
      );
      throw const LockConflictException();
    }
  }

  /// Libera `inventario.db.lock` a `"free"` usando su `ETag` para jamás
  /// sobrescribir el bloqueo de otro dispositivo si el TTL expiró.
  Future<void> releaseLock(AcquiredInventoryLock lock) async {
    try {
      final updatedMeta = await remote.updateFileConditional(
        fileId: lock.lockFileId,
        bytes: LockPayload.free.toUtf8Bytes(),
        mimeType: 'application/json',
        ifMatchEtag: lock.etag,
      );
      final binding = await credentialsStore.readDriveBinding();
      if (binding != null && binding.lockFileId == lock.lockFileId) {
        await credentialsStore.saveDriveBinding(
          binding.copyWith(lastKnownLockEtag: updatedMeta.versionTag),
        );
      }
      recordLog('LOCK_RELEASE', '.lock liberado a "free" (${updatedMeta.versionTag})');
    } on DrivePreconditionFailedException {
      recordLog(
        'LOCK_RELEASE_SKIP',
        'No se liberó .lock porque el ETag cambió tras expirar TTL.',
      );
    }
  }

  /// Lectura sincronizada sin tomar `.lock` (salvo migración incremental de esquema).
  Future<void> syncReadFromDrive({
    DriveInventoryBinding? overrideBinding,
  }) async {
    await _assertOnline();
    final binding = overrideBinding ?? await credentialsStore.readDriveBinding();
    if (binding == null) return;

    Directory(workspaceDirectoryPath).createSync(recursive: true);
    final downloaded = (await _fetchRemoteDb(
      binding.dbFileId,
      allowSnapshot: true,
      publicRead: binding.readOnly,
    )).file;
    final stagingFile = File(_stagingDbPath);
    await stagingFile.writeAsBytes(downloaded.bytes, flush: true);

    DatabaseInspection inspection;
    try {
      inspection = BoxHomeDatabase.inspectFile(_stagingDbPath);
    } on CorruptDatabaseException {
      if (stagingFile.existsSync()) stagingFile.deleteSync();
      _discardRemoteSnapshot();
      if (binding.backupFileId != null) {
        final bak = await remote.downloadFile(binding.backupFileId!);
        final bakFile = File(_fallbackBakPath);
        await bakFile.writeAsBytes(bak.bytes, flush: true);
        final bakInspection = BoxHomeDatabase.inspectFile(_fallbackBakPath);
        if (bakInspection.requiresForwardUpgrade(supportedDbVersion)) {
          bakFile.deleteSync();
          throw UnsupportedSchemaVersionException(
            foundVersion: bakInspection.userVersion,
            supportedVersion: supportedDbVersion,
          );
        }
        await bakFile.copy(workingDbPath);
        bakFile.deleteSync();
        recordLog(
          'RECOVER_BAK',
          'inventario.db remoto corrupto; restaurada copia local desde inventario.db.bak',
        );
        return;
      }
      rethrow;
    }

    if (inspection.requiresForwardUpgrade(supportedDbVersion)) {
      stagingFile.deleteSync();
      recordLog(
        'VERSION_BLOCK',
        'user_version=${inspection.userVersion} superior al soportado ($supportedDbVersion)',
      );
      throw UnsupportedSchemaVersionException(
        foundVersion: inspection.userVersion,
        supportedVersion: supportedDbVersion,
      );
    }

    // En solo lectura no se toma el lock: la copia local se migra al abrirla.
    if (inspection.requiresMigration(supportedDbVersion) && !binding.readOnly) {
      stagingFile.deleteSync();
      await _migrateRemoteDatabaseUnderLock(binding);
      return;
    }

    await stagingFile.copy(workingDbPath);
    stagingFile.deleteSync();
    await _saveRemoteSnapshot(downloaded.bytes);

    final nowIso = formatUtcIso8601(_clock());
    await credentialsStore.saveDriveBinding(
      binding.copyWith(
        lastKnownDbEtag: downloaded.metadata.versionTag,
        lastSyncAtIso: nowIso,
      ),
    );
    recordLog(
      'SYNC_READ',
      'inventario.db sincronizado (user_version=${inspection.userVersion}, ETag ${downloaded.metadata.versionTag})',
    );
  }

  Future<void> _migrateRemoteDatabaseUnderLock(
    DriveInventoryBinding binding,
  ) async {
    final lock = await acquireLock(overrideBinding: binding);
    try {
      final latest = await remote.downloadFile(binding.dbFileId);
      final stagingFile = File(_stagingDbPath);
      await stagingFile.writeAsBytes(latest.bytes, flush: true);

      final preInspect = BoxHomeDatabase.inspectFile(_stagingDbPath);
      if (preInspect.requiresForwardUpgrade(supportedDbVersion)) {
        stagingFile.deleteSync();
        throw UnsupportedSchemaVersionException(
          foundVersion: preInspect.userVersion,
          supportedVersion: supportedDbVersion,
        );
      }

      var updatedBinding = await _rotateBackupBytes(binding, latest.bytes);

      final db = BoxHomeDatabase.open(
        _stagingDbPath,
        supportedVersion: supportedDbVersion,
        migrations: migrations,
        clock: _clock,
      );
      db.verifyIntegrity();
      db.close();

      _assertLockStillValid(lock);
      final migratedBytes = await stagingFile.readAsBytes();
      final uploadedMeta = await remote.updateFileConditional(
        fileId: updatedBinding.dbFileId,
        bytes: migratedBytes,
        mimeType: 'application/x-sqlite3',
        ifMatchEtag: latest.metadata.versionTag,
        keepRevisionForever: true,
      );

      await stagingFile.copy(workingDbPath);
      stagingFile.deleteSync();
      await _saveRemoteSnapshot(migratedBytes);

      updatedBinding = updatedBinding.copyWith(
        lastKnownDbEtag: uploadedMeta.versionTag,
        lastSyncAtIso: formatUtcIso8601(_clock()),
      );
      await credentialsStore.saveDriveBinding(updatedBinding);
      recordLog(
        'MIGRATE_SCHEMA',
        'Migrado esquema SQLite ${preInspect.userVersion} → $supportedDbVersion bajo .lock',
      );
    } on DrivePreconditionFailedException {
      _discardRemoteSnapshot();
      throw const LockConflictException(
        'El archivo inventario.db cambió durante la migración (HTTP 412).',
      );
    } finally {
      await releaseLock(lock);
    }
  }

  /// Ejecuta una transacción exclusiva de escritura siguiendo los pasos:
  /// 1. Verificar conectividad (`RNF-04`).
  /// 2. Adquirir `inventario.db.lock` (`If-Match: <etag>`, TTL `60s`).
  /// 3. Descargar último `inventario.db`, validar `PRAGMA integrity_check` y `user_version`.
  /// 4. Rotar respaldo `inventario.db.bak`.
  /// 5. Ejecutar mutación SQLite con `PRAGMA foreign_keys = ON` + triggers `FTS5`.
  /// 6. Subir `inventario.db` validando `If-Match` y liberar `.lock` a `"free"`.
  Future<T> executeWriteTransaction<T>({
    required String operationCode,
    required String summary,
    required T Function(BoxHomeDatabase db) mutator,
    List<String> Function(T result)? photoIdsToDeleteOnDrive,
    Future<void> Function(T result)? onAfterCommit,
    void Function(double progress, String stage)? onProgress,
    Future<void> Function(File stagingFile)? onSyncWorkingDb,
  }) async {
    await _assertOnline();
    final binding = await credentialsStore.readDriveBinding();

    // Si aún no se vinculó una carpeta remota, opera sobre SQLite local verificado
    if (binding == null) {
      Directory(workspaceDirectoryPath).createSync(recursive: true);
      final localDb = BoxHomeDatabase.open(
        workingDbPath,
        supportedVersion: supportedDbVersion,
        migrations: migrations,
        clock: _clock,
      );
      late final T localRes;
      try {
        localRes = mutator(localDb);
        localDb.verifyIntegrity();
      } finally {
        localDb.close();
      }
      if (onAfterCommit != null) {
        await onAfterCommit(localRes);
      }
      recordLog(operationCode, '$summary · SQLite local (sin carpeta Drive)');
      return localRes;
    }

    onProgress?.call(0.12, 'Adquiriendo bloqueo en Drive...');
    final lock = await acquireLock(overrideBinding: binding);
    final stagingFile = File(_stagingDbPath);
    try {
      var nextBinding = binding;
      late T mutationResult;
      late DriveFileMetadata latestMeta;
      late DriveFileMetadata uploadedDb;
      late List<int> updatedBytes;

      // Hasta 2 intentos bajo el mismo .lock: el primero puede reutilizar la
      // instantánea local; si esa subida recibe 412, se repite con descarga
      // completa (el remoto no cambió de contenido, así que es seguro).
      for (var attempt = 0; ; attempt++) {
        final allowSnapshot = attempt == 0 && !_snapshotReuseOnWriteDisabled;
        onProgress?.call(0.28, 'Descargando última copia de Drive...');
        final fetched = await _fetchRemoteDb(
          binding.dbFileId,
          allowSnapshot: allowSnapshot,
        );
        final latest = fetched.file;
        latestMeta = latest.metadata;
        await stagingFile.writeAsBytes(latest.bytes, flush: true);

        final inspection = BoxHomeDatabase.inspectFile(_stagingDbPath);
        if (inspection.requiresForwardUpgrade(supportedDbVersion)) {
          throw UnsupportedSchemaVersionException(
            foundVersion: inspection.userVersion,
            supportedVersion: supportedDbVersion,
          );
        }

        onProgress?.call(0.46, 'Actualizando respaldo .bak...');
        nextBinding = await _rotateBackupBytes(nextBinding, latest.bytes);

        onProgress?.call(0.60, 'Aplicando cambios en SQLite...');
        final stagingDb = BoxHomeDatabase.open(
          _stagingDbPath,
          supportedVersion: supportedDbVersion,
          migrations: migrations,
          clock: _clock,
        );
        try {
          mutationResult = mutator(stagingDb);
          stagingDb.verifyIntegrity();
        } finally {
          stagingDb.close();
        }

        _assertLockStillValid(lock);
        onProgress?.call(0.76, 'Subiendo inventario.db a Drive...');
        updatedBytes = await stagingFile.readAsBytes();
        try {
          uploadedDb = await remote.updateFileConditional(
            fileId: nextBinding.dbFileId,
            bytes: updatedBytes,
            mimeType: 'application/x-sqlite3',
            ifMatchEtag: latestMeta.versionTag,
            keepRevisionForever: true,
          );
          break;
        } on DrivePreconditionFailedException {
          _discardRemoteSnapshot();
          if (!fetched.fromSnapshot) rethrow;
          _snapshotReuseOnWriteDisabled = true;
          recordLog(
            'SNAPSHOT_412',
            'If-Match rechazado tras reutilizar la instantánea; se reintenta con descarga completa',
          );
        }
      }
      await _saveRemoteSnapshot(updatedBytes);

      onProgress?.call(0.90, 'Confirmando cambios...');
      if (photoIdsToDeleteOnDrive != null) {
        final photoIds = photoIdsToDeleteOnDrive(mutationResult);
        for (final fid in photoIds) {
          if (fid.trim().isNotEmpty) {
            await remote.deleteFile(fid.trim());
          }
        }
      }
      if (onAfterCommit != null) {
        await onAfterCommit(mutationResult);
      }

      if (onSyncWorkingDb != null) {
        await onSyncWorkingDb(stagingFile);
      } else {
        await stagingFile.copy(workingDbPath);
      }

      final nowIso = formatUtcIso8601(_clock());
      nextBinding = nextBinding.copyWith(
        lastKnownDbEtag: uploadedDb.versionTag,
        lastSyncAtIso: nowIso,
      );
      await credentialsStore.saveDriveBinding(nextBinding);

      recordLog(
        operationCode,
        '$summary · If-Match ${latestMeta.versionTag} → ${uploadedDb.versionTag}',
      );
      onProgress?.call(0.96, 'Liberando bloqueo...');
      return mutationResult;
    } on DrivePreconditionFailedException {
      recordLog(
        '412_DB_UPLOAD',
        'Rechazada subida de inventario.db por cambio externo de ETag.',
      );
      throw const LockConflictException(
        'El archivo inventario.db fue modificado externamente (HTTP 412). Reintentá la operación.',
      );
    } finally {
      if (stagingFile.existsSync()) {
        stagingFile.deleteSync();
      }
      await releaseLock(lock);
    }
  }

  void _assertLockStillValid(AcquiredInventoryLock lock) {
    final nowUtc = _clock().toUtc();
    if (!nowUtc.isBefore(lock.expiresAtUtc)) {
      throw const LockConflictException(
        'El tiempo máximo del bloqueo (60s) venció antes de subir los cambios. Operación cancelada de forma segura.',
      );
    }
  }

  final Map<String, bool> _backupCreationAllowedByFolder = {};

  Future<bool> _canCreateBackupIn(String folderId) async {
    final cached = _backupCreationAllowedByFolder[folderId];
    if (cached != null) return cached;
    var allowed = true;
    try {
      final folder = await remote.getMetadata(folderId);
      allowed = folder.ownedByMe ?? true;
    } catch (_) {
      // Sin metadatos no se arriesga a dejar un `.bak` ajeno: se reintenta
      // en la próxima sincronización.
      return false;
    }
    _backupCreationAllowedByFolder[folderId] = allowed;
    if (!allowed) {
      recordLog(
        'BACKUP_SKIPPED_GUEST',
        'La carpeta es de otra cuenta: no se crea inventario.db.bak propio.',
      );
    }
    return allowed;
  }

  Future<DriveInventoryBinding> _rotateBackupBytes(
    DriveInventoryBinding binding,
    List<int> verifiedPreviousBytes,
  ) async {
    if (verifiedPreviousBytes.isEmpty) return binding;
    if (binding.backupFileId != null && binding.backupFileId!.isNotEmpty) {
      await remote.updateFileConditional(
        fileId: binding.backupFileId!,
        bytes: verifiedPreviousBytes,
        mimeType: 'application/x-sqlite3',
      );
      return binding;
    }
    // Un invitado no ve el `.bak` del dueño si no lo eligió en Google Picker.
    // Crear uno propio en la carpeta ajena deja un archivo que la app del
    // dueño no puede tocar con `drive.file`, y Google le bloquea quitar el
    // acceso a personas de la carpeta. El respaldo queda a cargo del dueño.
    if (!await _canCreateBackupIn(binding.folderId)) return binding;
    final createdBak = await remote.createFileOnce(
      name: 'inventario.db.bak',
      parentId: binding.folderId,
      mimeType: 'application/x-sqlite3',
      bytes: verifiedPreviousBytes,
    );
    final next = binding.copyWith(backupFileId: createdBak.id);
    await credentialsStore.saveDriveBinding(next);
    return next;
  }
}
