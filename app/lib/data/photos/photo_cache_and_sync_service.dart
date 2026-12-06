import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../drive/drive_api_client.dart';
import '../drive/drive_credentials_store.dart';
import '../drive/drive_sync_engine.dart';
import 'photo_processor.dart';

class CachedPhotoAsset {
  const CachedPhotoAsset({
    required this.fileId,
    required this.file,
    required this.bytes,
    required this.loadedFromCache,
  });

  final String fileId;
  final File file;
  final Uint8List bytes;
  final bool loadedFromCache;

  int get sizeKb => (bytes.lengthInBytes / 1024).round().clamp(1, 999999);
}

/// Representa una entrada del selector de fotos en un formulario modal:
/// puede ser un `fileId` ya persistido en SQLite/Drive o una nueva imagen
/// recién comprimida lista para subirse al guardar.
class DraftPhotoItem {
  const DraftPhotoItem.existing({required String this.fileId})
    : processed = null,
      caption = null;

  const DraftPhotoItem.pending({
    required ProcessedPhotoResult this.processed,
    this.caption,
  }) : fileId = null;

  final String? fileId;
  final ProcessedPhotoResult? processed;
  final String? caption;

  bool get isExisting => fileId != null;

  String get displayLabel {
    if (caption != null && caption!.trim().isNotEmpty) return caption!.trim();
    if (processed != null) return processed!.originalFilename;
    return 'Foto (${fileId ?? ''})';
  }

  String get subtitleLabel {
    if (processed != null) {
      return '${processed!.sizeKb} KB · ${processed!.dimensionsSummary}';
    }
    return 'Guardada en inventario';
  }
}

/// Servicio encargado de:
/// 1. Subir fotografías JPEG optimizadas a `/fotos/` en Google Drive por `fileId`.
/// 2. Descargar fotografías únicamente bajo demanda (`loadPhotoOnDemand`).
/// 3. Conservar caché local en `<workspace>/photo_cache/<fileId>.jpg`.
/// 4. Eliminar archivos `.jpg` en Google Drive y caché local al purgar registros.
class PhotoStorageService {
  PhotoStorageService({
    required this.remote,
    required this.credentialsStore,
    required this.workspaceDirectoryPath,
    required this.isOnlineCheck,
    this.onLog,
  });

  final DriveRemoteDataSource remote;
  final DriveCredentialsStore credentialsStore;
  final String workspaceDirectoryPath;
  final Future<bool> Function() isOnlineCheck;
  final void Function(String op, String detail)? onLog;

  String get cacheDirectoryPath =>
      p.join(workspaceDirectoryPath, 'photo_cache');

  static String _safeCacheFileName(String fileId) {
    final sanitized = fileId.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    return '$sanitized.jpg';
  }

  File cacheFileFor(String fileId) {
    return File(p.join(cacheDirectoryPath, _safeCacheFileName(fileId)));
  }

  /// Consulta sincrónicamente si una foto ya está en la caché local del
  /// dispositivo (jamás dispara tráfico de red).
  File? getCachedFileIfPresentSync(String fileId) {
    final file = cacheFileFor(fileId);
    if (file.existsSync() && file.lengthSync() > 0) {
      return file;
    }
    return null;
  }

  Future<void> _ensureOnline() async {
    if (!await isOnlineCheck()) {
      throw const OfflineOperationBlockedException(
        'Necesitás conexión activa a Internet para gestionar o ver fotos.',
      );
    }
  }

  /// Guarda una foto directamente en la caché local asociada a un `fileId`
  /// (útil al subir desde este dispositivo o inicializar muestras locales).
  Future<File> writeToLocalCache(String fileId, List<int> jpegBytes) async {
    final dir = Directory(cacheDirectoryPath);
    if (!dir.existsSync()) {
      dir.createSync(recursive: true);
    }
    final target = cacheFileFor(fileId);
    final tmp = File('${target.path}.tmp');
    await tmp.writeAsBytes(jpegBytes, flush: true);
    if (target.existsSync()) {
      await target.delete();
    }
    return tmp.rename(target.path);
  }

  /// Sube una foto ya comprimida (`máx. 1600 px`, JPEG `80%`) a `/fotos/` en
  /// Google Drive (o genera un `fileId` local si aún no hay carpeta vinculada)
  /// y la deja disponible en la caché local.
  Future<String> uploadCompressedPhoto(ProcessedPhotoResult photo) async {
    await _ensureOnline();
    final binding = await credentialsStore.readDriveBinding();

    if (binding == null) {
      final localId = 'local_${const Uuid().v4().replaceAll('-', '')}';
      await writeToLocalCache(localId, photo.jpegBytes);
      onLog?.call(
        'PHOTO_STAGE_LOCAL',
        'Foto ${photo.originalFilename} (${photo.sizeKb} KB) en caché local ($localId)',
      );
      return localId;
    }

    final uniqueName =
        'bh_${DateTime.now().toUtc().millisecondsSinceEpoch}_${photo.originalFilename}';
    final uploaded = await remote.createFileOnce(
      name: uniqueName,
      parentId: binding.fotosFolderId,
      mimeType: 'image/jpeg',
      bytes: photo.jpegBytes,
    );
    await writeToLocalCache(uploaded.id, photo.jpegBytes);
    onLog?.call(
      'PHOTO_UPLOAD',
      'Subida a /fotos/ fileId=${uploaded.id} (${photo.sizeKb} KB · ${photo.dimensionsSummary})',
    );
    return uploaded.id;
  }

  /// Materializa una lista de `DraftPhotoItem` subiendo las fotos nuevas y
  /// devolviendo la lista ordenada final de `fileId`s (con índice `0` = portada)
  /// junto con los `fileId`s previos que fueron descartados por el usuario.
  Future<({List<String> finalFileIds, List<String> removedCandidateIds})>
  resolveDraftPhotos({
    required List<String> previousFileIds,
    required List<DraftPhotoItem> draftItems,
  }) async {
    final finalIds = <String>[];
    final keptExisting = <String>{};

    for (final entry in draftItems) {
      if (entry.isExisting) {
        final fid = entry.fileId!.trim();
        if (fid.isNotEmpty && !finalIds.contains(fid)) {
          finalIds.add(fid);
          keptExisting.add(fid);
        }
      } else if (entry.processed != null) {
        final uploadedId = await uploadCompressedPhoto(entry.processed!);
        finalIds.add(uploadedId);
      }
    }

    final removed = previousFileIds
        .where((oldId) => !keptExisting.contains(oldId))
        .toSet()
        .toList(growable: false);

    return (finalFileIds: finalIds, removedCandidateIds: removed);
  }

  /// Descarga una fotografía de `/fotos/` únicamente cuando el usuario lo
  /// solicita (al abrir "Ver foto" / "Expandir foto"), sirviéndola desde la
  /// caché local en lecturas subsiguientes para ahorrar ancho de banda.
  Future<CachedPhotoAsset> loadPhotoOnDemand(String fileId) async {
    await _ensureOnline();
    final cached = getCachedFileIfPresentSync(fileId);
    if (cached != null) {
      final bytes = cached.readAsBytesSync();
      onLog?.call(
        'PHOTO_CACHE_HIT',
        'Foto fileId=$fileId servida desde caché local (${(bytes.lengthInBytes / 1024).round()} KB)',
      );
      return CachedPhotoAsset(
        fileId: fileId,
        file: cached,
        bytes: bytes,
        loadedFromCache: true,
      );
    }

    if (fileId.startsWith('local_')) {
      throw const DriveFileNotFoundOnCacheException();
    }

    final downloaded = await remote.downloadFile(fileId);
    final savedFile = await writeToLocalCache(fileId, downloaded.bytes);
    onLog?.call(
      'PHOTO_GET',
      'Descarga bajo demanda fileId=$fileId (${(downloaded.bytes.lengthInBytes / 1024).round()} KB) → caché local',
    );
    return CachedPhotoAsset(
      fileId: fileId,
      file: savedFile,
      bytes: downloaded.bytes,
      loadedFromCache: false,
    );
  }

  /// Elimina físicamente de Google Drive (`/fotos/`) y de la caché local los
  /// archivos `.jpg` asociados que ya no tengan referencias en SQLite.
  Future<int> deletePhysicalPhotos(Iterable<String> unreferencedFileIds) async {
    var deletedCount = 0;
    final binding = await credentialsStore.readDriveBinding();

    for (final rawId in unreferencedFileIds.toSet()) {
      final fid = rawId.trim();
      if (fid.isEmpty) continue;

      final localFile = cacheFileFor(fid);
      if (localFile.existsSync()) {
        await localFile.delete();
      }

      if (binding != null && !fid.startsWith('local_')) {
        await remote.deleteFile(fid);
      }
      deletedCount++;
    }

    if (deletedCount > 0) {
      onLog?.call(
        'PHOTO_PURGE',
        'Eliminados $deletedCount archivo(s) .jpg de /fotos/ y caché local',
      );
    }
    return deletedCount;
  }

  Future<void> clearLocalCache() async {
    final dir = Directory(cacheDirectoryPath);
    if (dir.existsSync()) {
      await dir.delete(recursive: true);
    }
  }
}

class DriveFileNotFoundOnCacheException implements Exception {
  const DriveFileNotFoundOnCacheException();

  @override
  String toString() => 'La fotografía local ya no se encuentra en la caché.';
}
