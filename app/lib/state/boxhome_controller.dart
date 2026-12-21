import 'dart:async';
import 'dart:ffi' show Abi;
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/connectivity/connectivity_monitor.dart';
import '../core/deeplinks/deep_link_service.dart';
import '../core/navigation/navigation_history_controller.dart';
import '../core/updates/app_version.dart';
import '../core/updates/update_checker.dart';
import '../data/drive/drive_api_client.dart';
import '../data/drive/drive_credentials_store.dart';
import '../data/drive/drive_sync_engine.dart';
import '../data/drive/google_oauth_service.dart';
import '../data/local/boxhome_database.dart';
import '../data/local/demo_seed.dart';
import '../data/local/schema_sql.dart';
import '../data/models/inventory_models.dart';
import '../data/photos/photo_cache_and_sync_service.dart';

export '../core/navigation/navigation_history_controller.dart'
    show BoxHomeView, HomeModeTab;

class BoxHomeToastMessage {
  const BoxHomeToastMessage({
    required this.id,
    required this.message,
    this.isError = false,
    this.actionLabel,
    this.onAction,
  });

  final int id;
  final String message;
  final bool isError;
  final String? actionLabel;
  final Future<void> Function()? onAction;
}

class ParsedBoxHomeDeepLink {
  const ParsedBoxHomeDeepLink.caja(this.idCaja)
    : type = 'caja',
      folderId = null,
      dbFileId = null;

  const ParsedBoxHomeDeepLink.conectar(this.folderId, {this.dbFileId})
    : type = 'conectar',
      idCaja = null;

  final String type;
  final int? idCaja;
  final String? folderId;
  final String? dbFileId;

  static ParsedBoxHomeDeepLink? tryParse(String raw) {
    final trimmed = raw.trim();
    final cajaMatch = RegExp(
      r'^boxhome://caja/(\d+)(?:\?.*)?$',
      caseSensitive: false,
    ).firstMatch(trimmed);
    if (cajaMatch != null) {
      final id = int.tryParse(cajaMatch.group(1)!);
      if (id != null) return ParsedBoxHomeDeepLink.caja(id);
    }

    final connectMatch = RegExp(
      r'^boxhome://conectar\?folder=([a-zA-Z0-9_-]+)(?:&db=([a-zA-Z0-9_-]+))?$',
      caseSensitive: false,
    ).firstMatch(trimmed);
    if (connectMatch != null) {
      return ParsedBoxHomeDeepLink.conectar(
        connectMatch.group(1)!,
        dbFileId: connectMatch.group(2),
      );
    }
    return null;
  }
}

/// Controlador central de BoxHome (Fases 2 y 3) integrando:
/// - Guardia reactiva de conectividad (`RNF-04`).
/// - Protección hacia adelante de esquema (`PRAGMA user_version`).
/// - Motor SQLite local (`fts_inventario` + 4 tablas).
/// - Sincronización y bloqueo optimista en Google Drive (`inventario.db.lock`).
/// - Gestión de fotos optimizadas (`máx. 1600 px`, JPEG `80%`), subida a `/fotos/`,
///   descarga estrictamente bajo demanda, caché local y purga física en papelera.
class _PendingCloudMutation {
  _PendingCloudMutation({
    required this.opCode,
    required this.summary,
    required this.runMutator,
    required this.runAfterCommit,
  });

  final String opCode;
  final String summary;
  final Object? Function(BoxHomeDatabase db) runMutator;
  final Future<void> Function(Object? result)? runAfterCommit;
}

class BoxHomeController extends ChangeNotifier {
  BoxHomeController({
    required this.connectivity,
    required this.credentialsStore,
    required this.oauthService,
    required this.syncEngine,
    PhotoStorageService? photoService,
    this.deepLinkSource,
    this.cliArguments = const [],
    this.optimisticCloudSync = false,
    this.updateChecker,
  }) : photoService =
           photoService ??
           PhotoStorageService(
             remote: syncEngine.remote,
             credentialsStore: credentialsStore,
             workspaceDirectoryPath: syncEngine.workspaceDirectoryPath,
             isOnlineCheck: syncEngine.isOnlineCheck,
             onLog: syncEngine.recordLog,
           ) {
    connectivity.addListener(_onConnectivityChanged);
  }

  final ConnectivityService connectivity;
  final DriveCredentialsStore credentialsStore;
  final GoogleOAuthService oauthService;
  final DriveSyncEngine syncEngine;
  final PhotoStorageService photoService;
  final DeepLinkSource? deepLinkSource;
  final List<String> cliArguments;
  final bool optimisticCloudSync;

  /// Consulta de nuevas versiones en GitHub Releases. `null` (tests) desactiva
  /// por completo el aviso: no se sale a la red.
  final UpdateChecker? updateChecker;

  DeepLinkCoordinator? _deepLinkCoordinator;
  BoxHomeDatabase? _readDb;
  bool _disposed = false;
  bool _initialized = false;
  bool _isSyncing = false;
  Future<int>? _orphanPhotoSweep;
  bool _isBackgroundSyncing = false;
  bool _isReloadingView = false;
  bool _isForcedReload = false;
  bool _remoteLockBusy = false;
  int? _unsupportedRemoteVersion;
  String? _pendingPickerFolderId;
  String? _pendingInviteModalFolderId;
  String? _pendingInviteDbFileId;
  bool _needsFirstInventoryChoice = false;

  // Cola serializada de subidas optimistas en segundo plano con progreso %
  final List<_PendingCloudMutation> _pendingSyncOps = [];
  int _inFlightBatchCount = 0;
  double? _syncUploadProgress;
  String _syncUploadStage = '';
  Future<void>? _syncQueueFuture;

  OAuthClientConfig _oauthConfig = const OAuthClientConfig();
  OAuthSessionTokens? _sessionTokens;
  DriveInventoryBinding? _driveBinding;
  List<DrivePermissionRecord> _sharedMembers = const [];
  DrivePermissionRecord? _publicReadOnlyPermission;
  bool _isLoadingSharedMembers = false;
  bool _isEnsuringPublicReadOnly = false;
  Future<void>? _sharedMembersInFlight;
  String? _sharedMembersLoadedForFolderId;

  // Historial Back / Forward, formularios sucios y preferencias UX (Fase 5)
  final NavigationHistoryController history = NavigationHistoryController();
  final DraftDirtyRegistry dirtyRegistry = DraftDirtyRegistry();
  double Function()? _scrollOffsetReader;
  double? _pendingScrollRestoreOffset;
  double _uiScale = 1.0;
  bool _showBrowserToolbar = false;
  BoxHomeAppearance _appearance = BoxHomeAppearance.system;
  bool _inlineFindOpen = false;
  String _inlineFindQuery = '';
  int _focusGlobalSearchSignal = 0;
  int _focusPageFilterSignal = 0;

  // Estado de navegación y UI
  BoxHomeView _view = BoxHomeView.almacenes;
  HomeModeTab _homeTab = HomeModeTab.almacenes;
  int _selectedAlmacenId = 1;
  int _selectedCajaId = 14;
  String _searchQuery = '';
  String _trashFilter = 'all';
  bool _syncDrawerOpen = false;

  // Estado de Etiquetas PDF
  String _pdfPaper = 'a4'; // a4 | letter | thermal57
  String _pdfTemplate = '2x4'; // 2x4 | 3x7 | 1x1
  bool _pdfIncludeLocation = true;
  final List<int> _pdfSelectedBoxIds = [];
  final Map<int, int> _pdfBoxCopies = {};
  int? _pdfFilterAlmacen;
  String _pdfFilterQuery = '';

  int _toastSeq = 0;
  BoxHomeToastMessage? _activeToast;

  // Getters públicos
  bool get initialized => _initialized;
  bool get isOnline => connectivity.isOnline;
  bool get isSyncing => _isSyncing || _isBackgroundSyncing;
  bool get isUploadingChanges =>
      _isBackgroundSyncing || _pendingSyncOps.isNotEmpty || _syncUploadProgress != null;
  int get pendingSyncCount => _inFlightBatchCount + _pendingSyncOps.length;
  double? get syncUploadProgress => _syncUploadProgress;
  int get syncUploadPercent =>
      ((_syncUploadProgress ?? 0.0) * 100).round().clamp(0, 100);
  String get syncUploadStage => _syncUploadStage;
  bool get isReloadingView => _isReloadingView;
  bool get isForcedReload => _isForcedReload;
  bool get remoteLockBusy => _remoteLockBusy;
  int? get unsupportedRemoteVersion => _unsupportedRemoteVersion;
  bool get isVersionBlocked => _unsupportedRemoteVersion != null;
  String? get pendingPickerFolderId => _pendingPickerFolderId;
  String? get pendingInviteModalFolderId => _pendingInviteModalFolderId;

  /// `true` cuando la cuenta recién conectada no tiene ningún inventario:
  /// antes de crear uno se pregunta si la persona fue invitada (en ese caso
  /// tiene que entrar por el QR o el enlace `boxhome://`).
  bool get needsFirstInventoryChoice => _needsFirstInventoryChoice;

  OAuthClientConfig get oauthConfig => _oauthConfig;
  OAuthSessionTokens? get sessionTokens => _sessionTokens;
  DriveInventoryBinding? get driveBinding => _driveBinding;
  List<DrivePermissionRecord> get sharedMembers => _sharedMembers;
  bool get isLoadingSharedMembers => _isLoadingSharedMembers;
  bool get isPublicReadOnlyEnabled => _publicReadOnlyPermission != null;
  bool get isSignedIn => _sessionTokens != null;
  bool get isReadOnlyGuest => (_driveBinding?.readOnly ?? false) && !isSignedIn;
  bool get isDriveFolderLinked => _driveBinding != null;

  BoxHomeView get view => _view;
  HomeModeTab get homeTab => _homeTab;
  int get selectedAlmacenId => _selectedAlmacenId;
  int get selectedCajaId => _selectedCajaId;
  String get searchQuery => _searchQuery;
  String get trashFilter => _trashFilter;
  bool get syncDrawerOpen => _syncDrawerOpen;

  bool get canGoBack => history.canGoBack;
  bool get canGoForward => history.canGoForward;
  double get uiScale => _uiScale;
  int get uiScalePercent => (_uiScale * 100).round();
  bool get showBrowserToolbar => _showBrowserToolbar;
  BoxHomeAppearance get appearance => _appearance;
  bool get inlineFindOpen => _inlineFindOpen;
  String get inlineFindQuery => _inlineFindQuery;
  int get focusGlobalSearchSignal => _focusGlobalSearchSignal;
  int get focusPageFilterSignal => _focusPageFilterSignal;

  String get pdfPaper => _pdfPaper;
  String get pdfTemplate => _pdfTemplate;
  bool get pdfIncludeLocation => _pdfIncludeLocation;
  List<int> get pdfSelectedBoxIds => List.unmodifiable(_pdfSelectedBoxIds);
  int? get pdfFilterAlmacen => _pdfFilterAlmacen;
  String get pdfFilterQuery => _pdfFilterQuery;
  BoxHomeToastMessage? get activeToast => _activeToast;

  List<SyncLogEntry> get syncLog => syncEngine.syncLog;

  int get currentLocalUserVersion =>
      _readDb != null && !_readDb!.isClosed
          ? _readDb!.userVersion
          : kSupportedDbUserVersion;

  bool get isUsingEphemeralKeyring => credentialsStore.isUsingEphemeralFallback;

  static Future<BoxHomeController> bootstrapProduction({
    List<String> cliArguments = const [],
  }) async {
    final appSupportDir = await getApplicationSupportDirectory();
    final workspaceDir = p.join(appSupportDir.path, 'boxhome_workspace');
    await Directory(workspaceDir).create(recursive: true);

    final connectivity = NetworkConnectivityMonitor();
    final credentials = DriveCredentialsStore(
      FlutterSecureKeyValueStore(
        const FlutterSecureStorage(),
        EncryptedLocalVaultStore(directoryPath: appSupportDir.path),
      ),
    );
    final oauth = GoogleOAuthService(
      credentialsStore: credentials,
      waitForForeground: _waitForMobileForeground,
    );
    final driveApi = GoogleDriveRestApiClient(
      accessTokenProvider: oauth.ensureValidAccessToken,
      forceRefreshAccessToken: oauth.forceRefreshAccessToken,
      hasUserSessionProvider: () async =>
          (await credentials.readSessionTokens()) != null,
      readOnlyApiKeyProvider: () async =>
          (await credentials.readOAuthClientConfig()).pickerApiKey,
    );
    final syncEngine = DriveSyncEngine(
      remote: driveApi,
      credentialsStore: credentials,
      workspaceDirectoryPath: workspaceDir,
      isOnlineCheck: connectivity.checkNow,
    );
    final photoService = PhotoStorageService(
      remote: driveApi,
      credentialsStore: credentials,
      workspaceDirectoryPath: workspaceDir,
      isOnlineCheck: connectivity.checkNow,
      onLog: syncEngine.recordLog,
    );

    final controller = BoxHomeController(
      connectivity: connectivity,
      credentialsStore: credentials,
      oauthService: oauth,
      syncEngine: syncEngine,
      photoService: photoService,
      deepLinkSource: PlatformAppLinksSource(),
      cliArguments: cliArguments,
      optimisticCloudSync: true,
      updateChecker: GitHubReleasesUpdateChecker(
        platform: Platform.isAndroid
            ? UpdatePlatform.android
            : Platform.isWindows
            ? (Abi.current() == Abi.windowsArm64
                  ? UpdatePlatform.windowsArm64
                  : UpdatePlatform.windows)
            : Platform.isLinux
            ? UpdatePlatform.linux
            : UpdatePlatform.other,
      ),
    );
    await controller.initialize();
    return controller;
  }

  /// En Android (especialmente Samsung One UI / Android 12+), el sistema congela
  /// el acceso DNS/red mientras la app permanece en segundo plano detrás de Chrome.
  /// Esperar a que vuelva al estado `resumed` evita `Failed host lookup`.
  static Future<void> _waitForMobileForeground() async {
    if (!Platform.isAndroid && !Platform.isIOS) return;
    final binding = WidgetsBinding.instance;
    if (binding.lifecycleState == AppLifecycleState.resumed) {
      await Future<void>.delayed(const Duration(milliseconds: 200));
      return;
    }
    final completer = Completer<void>();
    late final AppLifecycleListener listener;
    listener = AppLifecycleListener(
      onResume: () {
        if (!completer.isCompleted) completer.complete();
      },
    );
    try {
      await completer.future.timeout(
        const Duration(seconds: 30),
        onTimeout: () {},
      );
      // Breve margen para que el firewall de red de Android reactive DNS.
      await Future<void>.delayed(const Duration(milliseconds: 350));
    } finally {
      listener.dispose();
    }
  }

  Future<void> initialize() async {
    _oauthConfig = await credentialsStore.readOAuthClientConfig();
    _sessionTokens = await credentialsStore.readSessionTokens();
    _driveBinding = await credentialsStore.readDriveBinding();
    final uxPrefs = await credentialsStore.readBrowserUxPreferences();
    _uiScale = uxPrefs.uiScale;
    _showBrowserToolbar = uxPrefs.showBrowserToolbar;
    _appearance = uxPrefs.appearance;
    _onboardingSeen = uxPrefs.onboardingSeen;
    _updateChecksEnabled = uxPrefs.checkForUpdates;
    _dismissedUpdateVersion = uxPrefs.dismissedUpdateVersion;

    await _reopenLocalReadDb();

    if (_driveBinding != null && connectivity.isOnline) {
      await refreshFromDrive(silentToast: true);
      // La lectura sin cuenta está siempre habilitada: se verifica (y crea si
      // falta) el permiso `anyone: reader` en cada arranque con sesión.
      if (isSignedIn) {
        unawaited(refreshSharedMembers(silent: true));
      }
    }

    if (deepLinkSource != null || cliArguments.isNotEmpty) {
      _deepLinkCoordinator = DeepLinkCoordinator(
        source: deepLinkSource ?? ControllableDeepLinkSource(),
        cliArguments: cliArguments,
        onDeepLinkReceived: handleDeepLinkUri,
      );
      await _deepLinkCoordinator!.start();
    }

    _initialized = true;
    notifyListeners();
    if (_updateChecksEnabled || isVersionBlocked) {
      _checkForUpdatesOnce();
    }
    if (credentialsStore.isUsingEphemeralFallback) {
      showToast(
        'Llavero del sistema no disponible: las credenciales solo se conservarán durante esta sesión. Activá KWallet o instalá gnome-keyring para persistirlas.',
        isError: true,
      );
    }
  }

  Future<void> _reopenLocalReadDb() async {
    _readDb?.close();
    _readDb = null;
    try {
      _readDb = BoxHomeDatabase.open(
        syncEngine.workingDbPath,
        supportedVersion: syncEngine.supportedDbVersion,
        migrations: syncEngine.migrations,
      );
      _unsupportedRemoteVersion = null;

      if (_pdfSelectedBoxIds.isEmpty) {
        final boxes = _readDb!.getActiveCajas();
        for (final b in boxes.take(3)) {
          _pdfSelectedBoxIds.add(b.idCaja);
          _pdfBoxCopies[b.idCaja] = 1;
        }
      }
    } on UnsupportedSchemaVersionException catch (e) {
      _unsupportedRemoteVersion = e.foundVersion;
      _checkForUpdatesOnce();
    }
  }

  void _onConnectivityChanged() {
    if (connectivity.isOnline && _driveBinding != null && _initialized) {
      refreshFromDrive(silentToast: true);
    } else {
      notifyListeners();
    }
  }

  void showToast(
    String message, {
    bool isError = false,
    String? actionLabel,
    Future<void> Function()? onAction,
  }) {
    if (Platform.environment['BOXHOME_LOG_STDOUT'] == '1') {
      stdout.writeln('[TOAST${isError ? ' ERROR' : ''}] $message');
    }
    _activeToast = BoxHomeToastMessage(
      id: ++_toastSeq,
      message: message,
      isError: isError,
      actionLabel: actionLabel,
      onAction: onAction,
    );
    notifyListeners();
  }

  void dismissToast(int id) {
    if (_activeToast?.id == id) {
      _activeToast = null;
      notifyListeners();
    }
  }

  Future<void> retryConnectivity() async {
    final online = await connectivity.checkNow();
    if (online) {
      showToast('Conexión restablecida.');
      if (_driveBinding != null) {
        await refreshFromDrive(silentToast: true);
      }
    } else {
      showToast('Seguís sin conexión a Internet.', isError: true);
    }
    notifyListeners();
  }

  // ================= FOTOS BAJO DEMANDA Y CACHÉ =================

  /// Devuelve el archivo local en caché si ya fue descargado/subido antes,
  /// sin realizar ninguna petición de red.
  File? getCachedPhotoSync(String fileId) {
    return photoService.getCachedFileIfPresentSync(fileId);
  }

  /// Descarga una fotografía bajo demanda desde `/fotos/` en Google Drive
  /// (o la sirve desde caché local si ya se descargó) respetando `RNF-04`.
  Future<CachedPhotoAsset?> loadPhotoOnDemand(String fileId) async {
    try {
      final asset = await photoService.loadPhotoOnDemand(fileId);
      notifyListeners();
      return asset;
    } catch (e) {
      _handleSyncException(e);
      return null;
    }
  }

  // ================= NAVEGACIÓN, HISTORIAL Y EXPERIENCIA BROWSER (FASE 5) =================

  void attachScrollOffsetReader(double Function()? reader) {
    _scrollOffsetReader = reader;
  }

  double? consumePendingScrollRestoreOffset() {
    final pending = _pendingScrollRestoreOffset;
    _pendingScrollRestoreOffset = null;
    return pending;
  }

  NavigationSnapshot _buildCurrentSnapshot({double? scrollOffset}) {
    return NavigationSnapshot(
      view: _view,
      homeTab: _homeTab,
      selectedAlmacenId: _selectedAlmacenId,
      selectedCajaId: _selectedCajaId,
      searchQuery: _searchQuery,
      trashFilter: _trashFilter,
      scrollOffset: scrollOffset ?? (_scrollOffsetReader?.call() ?? 0.0),
    );
  }

  void _applySnapshotFromHistory(NavigationSnapshot snap) {
    _view = snap.view;
    _homeTab = snap.homeTab;
    _selectedAlmacenId = snap.selectedAlmacenId;
    _selectedCajaId = snap.selectedCajaId;
    _searchQuery = snap.searchQuery;
    _trashFilter = snap.trashFilter;
    _inlineFindOpen = false;
    _inlineFindQuery = '';
    _pendingScrollRestoreOffset = snap.scrollOffset;
    notifyListeners();
  }

  /// Limpia inmediatamente la pila Back/Forward al cambiar o desvincular
  /// la carpeta compartida de Google Drive (`RNF-06`).
  void resetHistoryToRoot({BoxHomeView rootView = BoxHomeView.almacenes}) {
    _view = rootView;
    _homeTab = HomeModeTab.almacenes;
    _searchQuery = '';
    _trashFilter = 'all';
    _inlineFindOpen = false;
    _inlineFindQuery = '';
    _pendingScrollRestoreOffset = 0.0;
    history.resetWithRoot(
      NavigationSnapshot(
        view: rootView,
        homeTab: _homeTab,
        selectedAlmacenId: _selectedAlmacenId,
        selectedCajaId: _selectedCajaId,
      ),
    );
  }

  void navigate(
    BoxHomeView target, {
    HomeModeTab? homeTab,
    int? idAlmacen,
    int? idCaja,
    String? searchQuery,
  }) {
    final outgoingOffset = _scrollOffsetReader?.call() ?? 0.0;
    final viewChanged = _view != target;

    _view = target;
    if (homeTab != null) _homeTab = homeTab;
    if (idAlmacen != null) _selectedAlmacenId = idAlmacen;
    if (idCaja != null) _selectedCajaId = idCaja;
    if (searchQuery != null) {
      _searchQuery = searchQuery;
    } else if (target == BoxHomeView.almacenes) {
      _searchQuery = '';
    }
    if (viewChanged) {
      _inlineFindOpen = false;
      _inlineFindQuery = '';
    }

    final nextSnap = _buildCurrentSnapshot(scrollOffset: 0.0);
    history.push(nextSnap, outgoingScrollOffset: outgoingOffset);
    _pendingScrollRestoreOffset = 0.0;
    notifyListeners();

    if (target == BoxHomeView.settings &&
        _driveBinding != null &&
        isSignedIn &&
        isOnline &&
        _sharedMembersLoadedForFolderId != _driveBinding!.folderId) {
      unawaited(refreshSharedMembers(silent: true));
    }
  }

  void navigateHomeRoot() {
    navigate(BoxHomeView.almacenes, homeTab: HomeModeTab.almacenes);
  }

  /// Retrocede un paso en el historial restaurando vista y `scrollOffset`
  /// desde la sesión local (cero tráfico de red y sin adquirir `.lock`).
  bool goBack() {
    final prev = history.goBack(
      outgoingScrollOffset: _scrollOffsetReader?.call() ?? 0.0,
    );
    if (prev == null) return false;
    _applySnapshotFromHistory(prev);
    return true;
  }

  /// Avanza un paso en el historial restaurando vista y `scrollOffset`
  /// desde la sesión local (cero tráfico de red y sin adquirir `.lock`).
  bool goForward() {
    final next = history.goForward(
      outgoingScrollOffset: _scrollOffsetReader?.call() ?? 0.0,
    );
    if (next == null) return false;
    _applySnapshotFromHistory(next);
    return true;
  }

  void setHomeTab(HomeModeTab tab) {
    if (_homeTab == tab && _view == BoxHomeView.almacenes) return;
    final outgoingOffset = _scrollOffsetReader?.call() ?? 0.0;
    _homeTab = tab;
    history.push(
      _buildCurrentSnapshot(scrollOffset: 0.0),
      outgoingScrollOffset: outgoingOffset,
    );
    _pendingScrollRestoreOffset = 0.0;
    notifyListeners();
  }

  void setSearchQuery(String query) {
    final wasEmpty = _searchQuery.trim().isEmpty;
    final isNowEmpty = query.trim().isEmpty;
    final outgoingOffset = _scrollOffsetReader?.call() ?? 0.0;
    _searchQuery = query;
    if (wasEmpty != isNowEmpty) {
      history.push(
        _buildCurrentSnapshot(scrollOffset: 0.0),
        outgoingScrollOffset: outgoingOffset,
      );
      _pendingScrollRestoreOffset = 0.0;
    } else {
      history.updateCurrentInPlace(_buildCurrentSnapshot());
    }
    notifyListeners();
  }

  void setTrashFilter(String filter) {
    if (_trashFilter == filter) return;
    final outgoingOffset = _scrollOffsetReader?.call() ?? 0.0;
    _trashFilter = filter;
    history.push(
      _buildCurrentSnapshot(scrollOffset: 0.0),
      outgoingScrollOffset: outgoingOffset,
    );
    _pendingScrollRestoreOffset = 0.0;
    notifyListeners();
  }

  void toggleSyncDrawer([bool? open]) {
    _syncDrawerOpen = open ?? !_syncDrawerOpen;
    notifyListeners();
  }

  /// `Ctrl + K`: abre/enfoca el buscador global `FTS5` en la raíz `Almacenes`.
  void triggerGlobalQuickSearch() {
    if (_view != BoxHomeView.almacenes) {
      navigate(BoxHomeView.almacenes);
    }
    _focusGlobalSearchSignal += 1;
    notifyListeners();
  }

  /// `Ctrl + F`: enfoca el buscador nativo de la pantalla activa (`Almacenes`,
  /// `Etiquetas PDF`, `Escáner QR`) o abre `BrowserFindBar` en vistas de detalle
  /// y papelera.
  void triggerInPageFind() {
    switch (_view) {
      case BoxHomeView.almacenes:
        _focusGlobalSearchSignal += 1;
      case BoxHomeView.pdfLabels:
      case BoxHomeView.qrScanner:
        _focusPageFilterSignal += 1;
      case BoxHomeView.almacenDetail:
      case BoxHomeView.cajaDetail:
      case BoxHomeView.trash:
      case BoxHomeView.settings:
        _inlineFindOpen = true;
        _focusPageFilterSignal += 1;
    }
    notifyListeners();
  }

  void setInlineFindQuery(String query) {
    _inlineFindQuery = query;
    notifyListeners();
  }

  void closeInlineFind() {
    if (!_inlineFindOpen && _inlineFindQuery.isEmpty) return;
    _inlineFindOpen = false;
    _inlineFindQuery = '';
    notifyListeners();
  }

  Future<void> setUiScale(double nextScale, {bool showFeedback = false}) async {
    final normalized = normalizeUiZoomScale(nextScale);
    if ((normalized - _uiScale).abs() < 0.001) return;
    _uiScale = normalized;
    notifyListeners();
    await _saveBrowserUxPreferences();
    if (showFeedback) {
      showToast('Zoom de interfaz: ${(_uiScale * 100).round()}%');
    }
  }

  Future<void> zoomIn() =>
      setUiScale(_uiScale + kUiZoomStep, showFeedback: true);

  Future<void> zoomOut() =>
      setUiScale(_uiScale - kUiZoomStep, showFeedback: true);

  Future<void> resetZoom() => setUiScale(1.0, showFeedback: true);

  Future<void> setShowBrowserToolbar(bool enabled) async {
    if (_showBrowserToolbar == enabled) return;
    _showBrowserToolbar = enabled;
    notifyListeners();
    await _saveBrowserUxPreferences();
  }

  /// Cambia la apariencia (Sistema / Claro / Oscuro) y la persiste localmente.
  /// No toca Drive ni el lock: es una preferencia de este dispositivo.
  Future<void> setAppearance(BoxHomeAppearance appearance) async {
    if (_appearance == appearance) return;
    _appearance = appearance;
    notifyListeners();
    await _saveBrowserUxPreferences();
  }

  Future<void> _saveBrowserUxPreferences() =>
      credentialsStore.saveBrowserUxPreferences(
        BrowserUxPreferences(
          uiScale: _uiScale,
          showBrowserToolbar: _showBrowserToolbar,
          appearance: _appearance,
          onboardingSeen: _onboardingSeen,
          checkForUpdates: _updateChecksEnabled,
          dismissedUpdateVersion: _dismissedUpdateVersion,
        ),
      );

  // ================= NUEVAS VERSIONES (GITHUB RELEASES) =================

  bool _updateChecksEnabled = true;
  String? _dismissedUpdateVersion;
  ReleaseInfo? _latestRelease;
  bool _isCheckingUpdates = false;
  String? _updateCheckError;
  DateTime? _lastUpdateCheckAt;

  /// Versión instalada (la de `pubspec.yaml`).
  String get installedVersion => kBoxHomeVersion;

  /// Si se consulta GitHub al abrir la app (interruptor de Ajustes).
  bool get updateChecksEnabled => _updateChecksEnabled;

  /// Si esta compilación puede consultar nuevas versiones.
  bool get canCheckForUpdates => updateChecker != null;

  bool get isCheckingUpdates => _isCheckingUpdates;
  String? get updateCheckError => _updateCheckError;
  DateTime? get lastUpdateCheckAt => _lastUpdateCheckAt;

  /// Última release publicada, si es más nueva que la instalada.
  ReleaseInfo? get availableUpdate {
    final latest = _latestRelease;
    if (latest == null || !(latest.version > AppVersion.current)) return null;
    return latest;
  }

  /// Aviso no bloqueante en la barra superior. No aparece si el usuario lo
  /// cerró para esa versión, si desactivó los avisos o si ya está a la vista
  /// la guardia de `PRAGMA user_version` (que tiene su propio botón).
  bool get showUpdateBanner {
    final update = availableUpdate;
    if (update == null || !_updateChecksEnabled || isVersionBlocked) {
      return false;
    }
    return _dismissedUpdateVersion != update.version.toString();
  }

  /// Consulta la última release en GitHub. Solo pide metadatos públicos del
  /// repositorio: no envía datos del inventario ni de la cuenta. Respeta
  /// `RNF-04` (sin red no consulta). Con [manual] informa el resultado.
  Future<void> checkForUpdates({bool manual = false}) async {
    final checker = updateChecker;
    if (checker == null || _isCheckingUpdates) return;
    if (!connectivity.isOnline) {
      if (manual) {
        showToast(
          'Sin conexión: no se pudo buscar actualizaciones.',
          isError: true,
        );
      }
      return;
    }
    _isCheckingUpdates = true;
    _updateCheckError = null;
    _safeNotify();
    try {
      final release = await checker.fetchLatestRelease();
      if (_disposed) return;
      _latestRelease = release;
      _lastUpdateCheckAt = DateTime.now();
      if (manual) {
        showToast(
          availableUpdate != null
              ? 'Hay una versión nueva: BoxHome ${release.version}.'
              : 'Ya tenés la última versión de BoxHome ($kBoxHomeVersion).',
        );
      }
    } on UpdateCheckException catch (e) {
      if (_disposed) return;
      _updateCheckError = e.message;
      _lastUpdateCheckAt = DateTime.now();
      if (manual) showToast(e.message, isError: true);
    } finally {
      if (!_disposed) {
        _isCheckingUpdates = false;
        _safeNotify();
      }
    }
  }

  /// Consulta automática (al abrir la app o ante un `user_version` remoto más
  /// nuevo, cuando la guardia necesita saber qué versión descargar aunque los
  /// avisos estén desactivados). No repite si ya hay respuesta en la sesión.
  void _checkForUpdatesOnce() {
    if (_latestRelease != null || _isCheckingUpdates) return;
    unawaited(checkForUpdates());
  }

  Future<void> setUpdateChecksEnabled(bool enabled) async {
    if (_updateChecksEnabled == enabled) return;
    _updateChecksEnabled = enabled;
    notifyListeners();
    await _saveBrowserUxPreferences();
    if (enabled && _latestRelease == null) {
      unawaited(checkForUpdates());
    }
  }

  /// Cierra el aviso de la barra superior hasta que salga otra versión.
  Future<void> dismissUpdateBanner() async {
    final update = availableUpdate;
    if (update == null) return;
    _dismissedUpdateVersion = update.version.toString();
    notifyListeners();
    await _saveBrowserUxPreferences();
  }

  /// Abre la descarga directa para esta plataforma (o la página de la
  /// release) en el navegador del sistema.
  Future<void> openUpdateDownload() async {
    final target = availableUpdate?.bestUrl ?? kBoxHomeReleasesPage;
    final ok = await launchUrl(target, mode: LaunchMode.externalApplication);
    if (!ok) {
      showToast(
        'No se pudo abrir el navegador. Entrá a $kBoxHomeReleasesPage',
        isError: true,
      );
    }
  }

  // ================= INTRODUCCIÓN INICIAL =================

  bool _onboardingSeen = false;
  bool _onboardingReopened = false;

  /// La introducción se muestra solo a quien abre BoxHome por primera vez:
  /// sin sesión, sin inventario vinculado ni datos locales, y sin una
  /// invitación pendiente (quien entra por QR ya sabe a qué viene). Desde
  /// Ajustes se puede volver a ver.
  bool get shouldShowOnboarding {
    if (_onboardingReopened) return true;
    if (_onboardingSeen || isSignedIn || _driveBinding != null) return false;
    if (_pendingInviteModalFolderId != null) return false;
    return activeAlmacenes.isEmpty && activeCajas.isEmpty;
  }

  /// Cierra la introducción (Omitir, Empezar o una de sus acciones) y
  /// recuerda en este dispositivo que ya se vio.
  Future<void> completeOnboarding() async {
    final changed = !_onboardingSeen || _onboardingReopened;
    _onboardingReopened = false;
    if (!changed) return;
    _onboardingSeen = true;
    notifyListeners();
    await _saveBrowserUxPreferences();
  }

  /// Vuelve a mostrar la introducción desde Ajustes.
  void reopenOnboarding() {
    if (_onboardingReopened) return;
    _onboardingReopened = true;
    notifyListeners();
  }

  /// Recarga contextual de vista activa (`F5`, `Ctrl + R`, `Ctrl + Shift + R`)
  /// respetando estrictamente `RNF-04` y verificando `PRAGMA user_version`.
  Future<void> reloadCurrentView({bool force = false}) async {
    if (!isOnline) {
      showToast(
        'Conectate a Internet para recargar el inventario (RNF-04).',
        isError: true,
      );
      return;
    }
    if (_isReloadingView || _isSyncing) return;

    final preservedOffset = _scrollOffsetReader?.call() ?? 0.0;
    _isReloadingView = true;
    _isForcedReload = force;
    notifyListeners();
    try {
      if (force && _driveBinding != null) {
        await photoService.clearLocalCache();
      }
      await refreshFromDrive(silentToast: true);
      _pendingScrollRestoreOffset = preservedOffset;
      showToast(
        _driveBinding != null
            ? (force
                  ? 'Vista recargada desde Google Drive (recarga forzada).'
                  : 'Vista sincronizada con Google Drive.')
            : 'Vista recargada desde SQLite local.',
      );
    } finally {
      _isReloadingView = false;
      _isForcedReload = false;
      notifyListeners();
    }
  }

  // ================= ETIQUETAS PDF (VISTA PREVIA) =================

  int getPdfCopies(int idCaja) => (_pdfBoxCopies[idCaja] ?? 1).clamp(1, 50);

  void setPdfPaper(String paper) {
    _pdfPaper = paper;
    notifyListeners();
  }

  void setPdfTemplate(String template) {
    _pdfTemplate = template;
    notifyListeners();
  }

  void setPdfIncludeLocation(bool include) {
    _pdfIncludeLocation = include;
    notifyListeners();
  }

  void setPdfFilterAlmacen(int? idAlmacen) {
    _pdfFilterAlmacen = idAlmacen;
    notifyListeners();
  }

  void setPdfFilterQuery(String query) {
    _pdfFilterQuery = query;
    notifyListeners();
  }

  void togglePdfBoxSelection(int idCaja, bool selected) {
    if (selected) {
      if (!_pdfSelectedBoxIds.contains(idCaja)) {
        _pdfSelectedBoxIds.add(idCaja);
      }
      _pdfBoxCopies.putIfAbsent(idCaja, () => 1);
    } else {
      _pdfSelectedBoxIds.remove(idCaja);
    }
    notifyListeners();
  }

  void setPdfBoxCopies(int idCaja, int copies) {
    _pdfBoxCopies[idCaja] = copies.clamp(1, 50);
    notifyListeners();
  }

  void selectAllFilteredPdfBoxes(List<CajaRecord> visibleBoxes) {
    for (final b in visibleBoxes) {
      if (!_pdfSelectedBoxIds.contains(b.idCaja)) {
        _pdfSelectedBoxIds.add(b.idCaja);
      }
      _pdfBoxCopies.putIfAbsent(b.idCaja, () => 1);
    }
    notifyListeners();
  }

  void clearFilteredPdfBoxes(List<CajaRecord> visibleBoxes, bool hasFilter) {
    if (hasFilter) {
      final ids = visibleBoxes.map((b) => b.idCaja).toSet();
      _pdfSelectedBoxIds.removeWhere(ids.contains);
    } else {
      _pdfSelectedBoxIds.clear();
    }
    notifyListeners();
  }

  void openSingleBoxPdfPreview(int idCaja) {
    _pdfSelectedBoxIds
      ..clear()
      ..add(idCaja);
    _pdfBoxCopies[idCaja] = 1;
    _pdfFilterAlmacen = null;
    _pdfFilterQuery = '';
    if (_pdfPaper != 'thermal57') {
      _pdfTemplate = '1x1';
    }
    navigate(BoxHomeView.pdfLabels);
  }

  // ================= LECTURAS SQLITE =================

  BoxHomeDatabase? get db =>
      (_readDb != null && !_readDb!.isClosed) ? _readDb : null;

  List<AlmacenRecord> get activeAlmacenes => db?.getActiveAlmacenes() ?? const [];
  List<CajaRecord> get activeCajas => db?.getActiveCajas() ?? const [];
  List<CatalogoRecord> get activeCatalogo => db?.getActiveCatalogo() ?? const [];
  int get totalActiveItems => db?.countAllActiveItems() ?? 0;
  ArchivedEntitiesBundle get archivedEntities =>
      db?.getArchivedEntities() ?? const ArchivedEntitiesBundle();

  FtsSearchResults searchFts5(String q) =>
      db?.searchFts5(q) ?? const FtsSearchResults();

  // ================= DEEP LINKS & ACCESO MANUAL =================

  /// Enlace del QR de una caja. Con inventario en Drive lleva `folder` y `db`
  /// para que la etiqueta abra la caja correcta aunque el dispositivo esté en
  /// otro inventario o sin conectar (lectura sin cuenta).
  String cajaDeepLinkUri(int idCaja) {
    final short = 'boxhome://caja/$idCaja';
    final folderId = _driveBinding?.folderId ?? '';
    final dbFileId = _driveBinding?.dbFileId ?? '';
    if (folderId.isEmpty || dbFileId.isEmpty) return short;
    return '$short?folder=$folderId&db=$dbFileId';
  }

  String get shareInviteUri {
    final folderId = _driveBinding?.folderId ?? 'pendiente-conectar-drive';
    // El `fileId` de inventario.db permite leer sin cuenta por la URL pública
    // de Drive, sin depender de una Clave de API.
    final dbFileId = _driveBinding?.dbFileId ?? '';
    return dbFileId.isEmpty
        ? 'boxhome://conectar?folder=$folderId'
        : 'boxhome://conectar?folder=$folderId&db=$dbFileId';
  }

  Future<void> handleManualOrQrInput(String rawInput) async {
    final trimmed = rawInput.trim();
    if (trimmed.isEmpty) return;

    if (trimmed.toLowerCase().startsWith('boxhome://')) {
      await handleDeepLinkUri(trimmed);
      return;
    }

    final cleanNum = trimmed.startsWith('#')
        ? trimmed.substring(1).trim()
        : trimmed;
    final numericId = int.tryParse(cleanNum);
    if (numericId != null) {
      await handleDeepLinkUri('boxhome://caja/$numericId');
      return;
    }

    navigate(BoxHomeView.almacenes, searchQuery: trimmed);
  }

  Future<void> handleDeepLinkUri(String uri) async {
    final target = BoxHomeDeepLinkTarget.tryParse(uri);
    if (target == null) {
      showToast(
        'Enlace no reconocido. Probá con un número de caja como #14.',
        isError: true,
      );
      return;
    }

    if (!isOnline) {
      showToast(
        'Conectate a Internet para abrir enlaces de BoxHome.',
        isError: true,
      );
      return;
    }

    switch (target) {
      case OpenCajaDeepLink(:final idCaja, :final folderId, :final dbFileId):
        final boundFolder = _driveBinding?.folderId;
        if (folderId != null && boundFolder != folderId) {
          if (boundFolder == null) {
            await _openCajaFromOtherInventory(idCaja, folderId, dbFileId);
          } else {
            showToast(
              'La etiqueta de la Caja #$idCaja es de otro inventario.',
              isError: true,
              actionLabel: 'Abrir ese inventario',
              onAction: () =>
                  _openCajaFromOtherInventory(idCaja, folderId, dbFileId),
            );
          }
          return;
        }
        if (_driveBinding != null) {
          await refreshFromDrive(silentToast: true);
        }
        _openCajaById(idCaja);
      case ConnectFolderDeepLink(:final folderId, :final dbFileId):
        _pendingPickerFolderId = folderId;
        _pendingInviteModalFolderId = folderId;
        _pendingInviteDbFileId = dbFileId;
        // Quien entra por una invitación va directo al aviso.
        if (_onboardingReopened || !_onboardingSeen) {
          unawaited(completeOnboarding());
        }
        _needsFirstInventoryChoice = false;
        syncEngine.recordLog(
          'DEEPLINK_INVITE',
          'Invitación detectada hacia carpeta folder=$folderId',
        );
        notifyListeners();
      case OAuthReturnDeepLink():
        // Retorno silencioso desde Chrome al primer plano de BoxHome tras OAuth/Picker.
        break;
    }
  }

  void _openCajaById(int idCaja) {
    final box = db?.getCajaById(idCaja);
    if (box == null) {
      showToast('No existe la Caja #$idCaja.', isError: true);
      return;
    }
    navigate(BoxHomeView.cajaDetail, idCaja: box.idCaja);
    showToast(
      box.isActive
          ? 'Abierta Caja #${box.idCaja} · ${box.nombre}'
          : 'Caja #${box.idCaja} encontrada en Papelera.',
      isError: !box.isActive,
    );
  }

  /// Abre una caja de una etiqueta de otro inventario (o sin inventario):
  /// con sesión vincula esa carpeta (con Picker si hace falta); sin sesión la
  /// abre en solo lectura con el `db` de la etiqueta.
  Future<void> _openCajaFromOtherInventory(
    int idCaja,
    String folderId,
    String? dbFileId,
  ) async {
    syncEngine.recordLog(
      'DEEPLINK_CAJA_OTRO_INVENTARIO',
      'Caja #$idCaja de folder=$folderId',
    );
    if (isSignedIn) {
      await linkExistingDriveFolder(folderId, autoLaunchPicker: true);
    } else if (dbFileId != null) {
      await connectAnonymousReadOnlyFolder(folderId, dbFileId: dbFileId);
    } else {
      showToast(
        'Iniciá sesión para abrir el inventario de esta etiqueta.',
        isError: true,
        actionLabel: 'Iniciar sesión',
        onAction: signInWithGoogleDrive,
      );
      return;
    }
    if (_driveBinding?.folderId == folderId) {
      _openCajaById(idCaja);
    }
  }

  void dismissPendingInviteModal() {
    if (_pendingInviteModalFolderId == null) return;
    _pendingInviteModalFolderId = null;
    notifyListeners();
  }

  Future<void> confirmPendingInviteFolder(String folderId) async {
    _pendingInviteModalFolderId = null;
    _pendingPickerFolderId = folderId;
    navigate(BoxHomeView.settings);
    if (isSignedIn) {
      await linkExistingDriveFolder(folderId, autoLaunchPicker: true);
    } else {
      await signInWithGoogleDrive();
    }
  }

  Future<void> confirmPendingInviteReadOnly(String folderId) async {
    _pendingInviteModalFolderId = null;
    final dbFileId = _pendingInviteDbFileId;
    _pendingInviteDbFileId = null;
    await connectAnonymousReadOnlyFolder(folderId, dbFileId: dbFileId);
  }

  // ================= SINCRONIZACIÓN GOOGLE DRIVE =================

  Future<void> saveOAuthConfig(OAuthClientConfig config) async {
    await credentialsStore.saveOAuthClientConfig(config);
    _oauthConfig = config;
    showToast('Configuración OAuth guardada en almacenamiento seguro.');
    notifyListeners();
  }

  Future<void> signInWithGoogleDrive() async {
    if (!isOnline) {
      showToast(
        'Necesitás conexión a Internet para iniciar sesión.',
        isError: true,
      );
      return;
    }
    _isSyncing = true;
    notifyListeners();
    try {
      _sessionTokens = await oauthService.signInInteractive();
      showToast(
        'Sesión iniciada como ${_sessionTokens?.accountEmail ?? 'usuario Google'}.',
      );
      if (_pendingPickerFolderId != null) {
        final pending = _pendingPickerFolderId!;
        _pendingPickerFolderId = null;
        await linkExistingDriveFolder(pending, autoLaunchPicker: true);
      } else if (_driveBinding != null && _driveBinding!.readOnly) {
        await linkExistingDriveFolder(
          _driveBinding!.folderId,
          autoLaunchPicker: true,
        );
      } else if (_driveBinding == null) {
        await setUpInventoryAfterSignIn();
      }
    } on OAuthFlowException catch (e) {
      showToast(e.message, isError: true);
    } catch (e) {
      showToast('Error al iniciar sesión: $e', isError: true);
    } finally {
      _isSyncing = false;
      notifyListeners();
    }
  }

  /// Deja el dispositivo listo en un solo paso tras iniciar sesión: si la
  /// cuenta ya tiene un inventario de BoxHome lo vincula (el más reciente).
  /// Si no tiene ninguno y [askBeforeCreating] es `true`, se pregunta antes
  /// de crearlo ([needsFirstInventoryChoice]); si es `false`, se crea directo.
  Future<void> setUpInventoryAfterSignIn({bool askBeforeCreating = true}) async {
    if (!isOnline) {
      showToast(
        'Necesitás conexión a Internet para preparar el inventario.',
        isError: true,
      );
      return;
    }
    List<DriveFileMetadata> found;
    try {
      found = await syncEngine.discoverExistingInventoryFolders();
    } catch (e) {
      _handleSyncException(e);
      return;
    }
    if (found.isEmpty) {
      // Si ya cargó cosas sin sesión, se crea el inventario directo y se
      // suben esos datos a Drive, sin preguntar.
      var hasLocalData = false;
      try {
        hasLocalData = await syncEngine.hasLocalDataWithoutBinding();
      } catch (e) {
        syncEngine.recordLog('LOCAL_DATA_CHECK_ERROR', '$e');
      }
      if (askBeforeCreating && !hasLocalData) {
        _needsFirstInventoryChoice = true;
        notifyListeners();
      } else {
        await createNewDriveInventoryFolder();
      }
      return;
    }
    await linkExistingDriveFolder(found.first.id);
    if (found.length > 1 && _driveBinding?.folderId == found.first.id) {
      showToast(
        'Se encontraron ${found.length} inventarios en tu Drive: se abrió el más reciente. Podés cambiarlo en Compartir y Ajustes → Cambiar de inventario.',
      );
    }
  }

  /// Respuesta "Crear mi inventario" al aviso de primer inventario.
  Future<void> createFirstInventory() async {
    _needsFirstInventoryChoice = false;
    await createNewDriveInventoryFolder();
  }

  /// Respuesta "Me invitaron" al aviso de primer inventario: lleva al escáner
  /// para entrar con el QR o pegar el enlace `boxhome://conectar`.
  void chooseInvitedInventory() {
    _needsFirstInventoryChoice = false;
    navigate(BoxHomeView.qrScanner);
  }

  void dismissFirstInventoryChoice() {
    if (!_needsFirstInventoryChoice) return;
    _needsFirstInventoryChoice = false;
    notifyListeners();
  }

  Future<void> createNewDriveInventoryFolder({
    String folderName = 'BoxHome — Inventario Familiar',
  }) async {
    _isSyncing = true;
    notifyListeners();
    try {
      _readDb?.close();
      _readDb = null;
      final hadLocalData = await syncEngine.hasLocalDataWithoutBinding();
      _driveBinding = await syncEngine.initializeNewInventoryFolder(
        folderName: folderName,
        readLocalPhoto: (id) async =>
            photoService.getCachedFileIfPresentSync(id)?.readAsBytes(),
        onLocalPhotoUploaded: (newId, bytes) async {
          await photoService.writeToLocalCache(newId, bytes);
        },
      );
      _sharedMembers = const [];
      _sharedMembersLoadedForFolderId = null;
      await _reopenLocalReadDb();
      resetHistoryToRoot(rootView: _view);
      showToast(
        hadLocalData
            ? 'Carpeta "$folderName" creada: lo que cargaste sin sesión ya está en Google Drive.'
            : 'Carpeta "$folderName" creada y sincronizada en Google Drive.',
      );
      unawaited(refreshSharedMembers(silent: true));
    } catch (e) {
      await _reopenLocalReadDb();
      _handleSyncException(e);
    } finally {
      _isSyncing = false;
      notifyListeners();
    }
  }

  /// Extrae un `folderId` de Google Drive a partir de:
  /// - `boxhome://conectar?folder=<ID>`
  /// - `https://drive.google.com/drive/folders/<ID>` (o `/drive/u/0/folders/<ID>`)
  /// - un ID directo de carpeta.
  static String extractDriveFolderId(String rawInput) {
    final trimmed = rawInput.trim();
    if (trimmed.isEmpty) return '';

    final deepLink = ParsedBoxHomeDeepLink.tryParse(trimmed);
    if (deepLink?.folderId != null && deepLink!.folderId!.isNotEmpty) {
      return deepLink.folderId!;
    }

    final uri = Uri.tryParse(trimmed);
    if (uri != null &&
        (uri.scheme == 'http' || uri.scheme == 'https') &&
        uri.host.contains('drive.google.com')) {
      final segs = uri.pathSegments;
      final foldersIdx = segs.indexOf('folders');
      if (foldersIdx >= 0 && foldersIdx + 1 < segs.length) {
        final candidate = segs[foldersIdx + 1].trim();
        if (candidate.isNotEmpty) return candidate;
      }
      final qId = uri.queryParameters['id']?.trim();
      if (qId != null && qId.isNotEmpty) return qId;
    }

    return trimmed;
  }

  Future<List<DriveFileMetadata>> discoverDriveInventoryFolders() async {
    if (!isOnline || !isSignedIn) return const [];
    return syncEngine.discoverExistingInventoryFolders();
  }

  Future<void> refreshSharedMembers({bool silent = false}) async {
    // Si ya hay una carga en curso se espera a que termine y se vuelve a
    // consultar, para no devolver una lista desactualizada (p. ej. justo
    // después de agregar una persona mientras corría la carga inicial).
    while (_sharedMembersInFlight != null) {
      await _sharedMembersInFlight;
    }
    final folderId = _driveBinding?.folderId;
    if (folderId == null || !isSignedIn || !isOnline) {
      _sharedMembers = const [];
      _sharedMembersLoadedForFolderId = null;
      notifyListeners();
      return;
    }
    final inFlight = Completer<void>();
    _sharedMembersInFlight = inFlight.future;
    _isLoadingSharedMembers = true;
    notifyListeners();
    try {
      final perms = await syncEngine.listFolderPermissions(folderId);
      _sharedMembers = perms
          .where((p) => p.type == 'user' || p.type == 'group')
          .toList(growable: false);
      DrivePermissionRecord? anyone;
      for (final p in perms) {
        if (p.type == 'anyone') {
          anyone = p;
          break;
        }
      }
      _publicReadOnlyPermission = anyone;
      _sharedMembersLoadedForFolderId = folderId;
      if (anyone == null) {
        await _ensurePublicReadOnlyAccess(folderId);
      }
    } catch (e) {
      if (!silent) {
        _handleSyncException(e);
      }
    } finally {
      _isLoadingSharedMembers = false;
      _sharedMembersInFlight = null;
      inFlight.complete();
      notifyListeners();
    }
  }

  /// Mensaje que Google Drive adjunta al correo de invitación.
  String get inviteEmailMessage =>
      'Te invité a mi inventario de BoxHome. Instalá BoxHome, escaneá el QR '
      'que te muestro o abrí este enlace desde el celular: $shareInviteUri '
      '— después tocá "Conectar dispositivo" e iniciá sesión con esta cuenta de Google.';

  Future<bool> shareInventoryWithEmail(String rawEmail) async {
    final email = rawEmail.trim();
    final emailRegex = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
    if (!emailRegex.hasMatch(email)) {
      showToast('Ingresá un correo de Google válido.', isError: true);
      return false;
    }
    final folderId = _driveBinding?.folderId;
    if (folderId == null) {
      showToast(
        'Vinculá primero tu carpeta de Google Drive antes de agregar personas.',
        isError: true,
      );
      return false;
    }
    if (!isOnline) {
      showToast(
        'Conectate a Internet para compartir el inventario.',
        isError: true,
      );
      return false;
    }
    try {
      await syncEngine.shareFolderWithEmail(
        folderId: folderId,
        emailAddress: email,
        emailMessage: inviteEmailMessage,
      );
      await refreshSharedMembers(silent: true);
      showToast(
        'Listo: $email recibe un correo con la invitación. También puede escanear el QR.',
      );
      return true;
    } catch (e) {
      _handleSyncException(e);
      return false;
    }
  }

  Future<bool> revokeSharedMember(DrivePermissionRecord member) async {
    final folderId = _driveBinding?.folderId;
    if (folderId == null || member.isOwner || member.id.isEmpty) return false;
    if (!isOnline) {
      showToast(
        'Conectate a Internet para revocar el acceso.',
        isError: true,
      );
      return false;
    }
    try {
      await _revokeFolderPermissionAuthorizingChildren(
        folderId: folderId,
        permissionId: member.id,
      );
      _sharedMembers = _sharedMembers
          .where((m) => m.id != member.id)
          .toList(growable: false);
      notifyListeners();
      showToast(
        'Acceso revocado para ${member.emailAddress ?? member.displayLabel}.',
      );
      return true;
    } on OAuthFlowException catch (e) {
      showToast(e.message, isError: true);
      return false;
    } catch (e) {
      _handleSyncException(e);
      return false;
    }
  }

  /// Máximo de archivos ajenos que se autorizan en una sola revocación.
  static const _kMaxChildAuthorizationsPerRevoke = 10;

  /// Quita el permiso de la carpeta. Si Google lo rechaza porque adentro hay
  /// un archivo que subió otra cuenta (y la app no tiene acceso `drive.file`
  /// a él), abre Google Picker para autorizarlo y reintenta.
  Future<void> _revokeFolderPermissionAuthorizingChildren({
    required String folderId,
    required String permissionId,
  }) async {
    final authorized = <String>{};
    // Reintentos con el mismo archivo ya elegido: Google tarda unos segundos
    // en darle a BoxHome el acceso que otorgó Picker.
    var grantRetries = 0;
    while (true) {
      try {
        await syncEngine.revokeFolderPermission(
          folderId: folderId,
          permissionId: permissionId,
        );
        return;
      } on DriveChildFileNotAuthorizedException catch (e) {
        syncEngine.recordLog(
          'REVOKE_SHARE_CHILD_BLOCKED',
          'Archivo hijo sin acceso drive.file: ${e.childFileId}',
        );
        if (authorized.contains(e.childFileId)) {
          if (grantRetries >= pickerGrantRetryDelays.length) rethrow;
          syncEngine.recordLog(
            'REVOKE_SHARE_RETRY',
            'Acceso de Google Picker todavía no visible; reintento ${grantRetries + 1}',
          );
          await Future<void>.delayed(pickerGrantRetryDelays[grantRetries]);
          grantRetries++;
          continue;
        }
        if (authorized.length >= _kMaxChildAuthorizationsPerRevoke) {
          rethrow;
        }
        grantRetries = 0;
        showToast(
          'Hay un archivo en la carpeta que subió otra persona. Elegilo en Google Picker para poder quitar el acceso.',
        );
        final picked = await oauthService.authorizeFilesWithGooglePicker(
          fileIds: [e.childFileId],
        );
        if (!picked.contains(e.childFileId)) {
          throw const OAuthFlowException(
            'No elegiste el archivo en Google Picker: el acceso sigue activo.',
          );
        }
        authorized.add(e.childFileId);
      }
    }
  }

  /// La lectura sin cuenta (`anyone: reader`) está siempre habilitada en la
  /// carpeta del inventario. Si falta el permiso, se crea en silencio; si la
  /// cuenta no tiene permisos para crearlo (p. ej. un editor invitado), se
  /// ignora sin molestar al usuario.
  Future<void> _ensurePublicReadOnlyAccess(String folderId) async {
    if (_isEnsuringPublicReadOnly || !isSignedIn || !isOnline) return;
    if (_driveBinding?.readOnly ?? false) return;
    _isEnsuringPublicReadOnly = true;
    try {
      _publicReadOnlyPermission =
          await syncEngine.enablePublicReadOnlyAccess(folderId);
    } catch (e) {
      // Sin permisos de propietario o error transitorio: se reintenta en la
      // próxima actualización de la lista de personas con acceso. Queda en la
      // consola de sync para poder diagnosticarlo.
      syncEngine.recordLog('SHARE_PUBLIC_READONLY_ERROR', '$e');
    } finally {
      _isEnsuringPublicReadOnly = false;
    }
  }

  /// Conecta en solo lectura sin cuenta. Con `dbFileId` (lo trae el QR) baja
  /// `inventario.db` por la URL pública de Drive, sin Clave de API.
  Future<bool> connectAnonymousReadOnlyFolder(
    String rawFolderOrLink, {
    String? dbFileId,
  }) async {
    final folderId = extractDriveFolderId(rawFolderOrLink);
    if (folderId.isEmpty) return false;
    final publicDbFileId =
        dbFileId ?? ParsedBoxHomeDeepLink.tryParse(rawFolderOrLink)?.dbFileId;
    if (!isOnline) {
      showToast(
        'Necesitás conexión a Internet para abrir el inventario.',
        isError: true,
      );
      return false;
    }

    _isSyncing = true;
    notifyListeners();
    try {
      _readDb?.close();
      _readDb = null;
      _driveBinding = await syncEngine.bindExistingInventoryFolder(
        folderId,
        readOnly: true,
        publicDbFileId: publicDbFileId,
      );
      _pendingPickerFolderId = null;
      _needsFirstInventoryChoice = false;
      _sharedMembers = const [];
      _publicReadOnlyPermission = null;
      _sharedMembersLoadedForFolderId = null;
      await _reopenLocalReadDb();
      resetHistoryToRoot(rootView: BoxHomeView.almacenes);
      showToast(
        'Conectado a "${_driveBinding!.folderName}" en modo solo lectura.',
      );
      return true;
    } on AnonymousReadOnlyNotEnabledException catch (e) {
      await _reopenLocalReadDb();
      showToast(
        e.toString(),
        isError: true,
        actionLabel: 'Iniciar sesión',
        onAction: () => confirmPendingInviteFolder(folderId),
      );
      return false;
    } catch (e) {
      await _reopenLocalReadDb();
      _handleSyncException(e);
      return false;
    } finally {
      _isSyncing = false;
      notifyListeners();
    }
  }

  /// Esperas entre reintentos al vincular una carpeta recién elegida en
  /// Google Picker: Google tarda unos segundos en darle a BoxHome acceso a
  /// lo que hay adentro (`inventario.db`, `.lock`).
  @visibleForTesting
  List<Duration> pickerGrantRetryDelays = const [
    Duration(seconds: 2),
    Duration(seconds: 3),
    Duration(seconds: 5),
  ];

  Future<void> linkExistingDriveFolder(
    String rawFolderOrLink, {
    bool autoLaunchPicker = false,
    List<String> authorizedFileIds = const [],
    bool afterPicker = false,
  }) async {
    final folderId = extractDriveFolderId(rawFolderOrLink);
    if (folderId.isEmpty) return;

    _isSyncing = true;
    notifyListeners();
    var launchPickerAfterFinally = false;
    try {
      _readDb?.close();
      _readDb = null;
      for (var attempt = 0; ; attempt++) {
        try {
          _driveBinding = await syncEngine.bindExistingInventoryFolder(
            folderId,
            authorizedFileIds: authorizedFileIds,
          );
          break;
        } on PickerAuthorizationRequiredException {
          if (!afterPicker || attempt >= pickerGrantRetryDelays.length) {
            rethrow;
          }
          syncEngine.recordLog(
            'LINK_FOLDER_RETRY',
            'Acceso de Google Picker todavía no visible; reintento ${attempt + 1}',
          );
          await Future<void>.delayed(pickerGrantRetryDelays[attempt]);
        }
      }
      _pendingPickerFolderId = null;
      _needsFirstInventoryChoice = false;
      _sharedMembers = const [];
      _sharedMembersLoadedForFolderId = null;
      await _reopenLocalReadDb();
      resetHistoryToRoot(rootView: _view);
      showToast('Conectado a carpeta "${_driveBinding!.folderName}".');
      unawaited(refreshSharedMembers(silent: true));
    } on PickerAuthorizationRequiredException catch (e) {
      _pendingPickerFolderId = e.folderId;
      await _reopenLocalReadDb();
      if (autoLaunchPicker && _oauthConfig.hasPickerConfig) {
        launchPickerAfterFinally = true;
        showToast(
          'Carpeta compartida detectada: confirmala una sola vez en Google Picker.',
        );
      } else if (afterPicker) {
        showToast(
          'Google todavía no le dio acceso a BoxHome a la carpeta elegida. Probá de nuevo en unos segundos y revisá que tu cuenta tenga acceso de Editor.',
          isError: true,
          actionLabel: _oauthConfig.hasPickerConfig
              ? 'Abrir Google Picker'
              : null,
          onAction: _oauthConfig.hasPickerConfig
              ? () => authorizeSharedFolderViaPicker(folderId: e.folderId)
              : null,
        );
      } else {
        showToast(
          'Esta carpeta es de otra cuenta: autorizála una vez en Google Picker.',
          isError: true,
          actionLabel: _oauthConfig.hasPickerConfig
              ? 'Abrir Google Picker'
              : null,
          onAction: _oauthConfig.hasPickerConfig
              ? () => authorizeSharedFolderViaPicker(folderId: e.folderId)
              : null,
        );
      }
    } catch (e) {
      await _reopenLocalReadDb();
      _handleSyncException(e);
    } finally {
      _isSyncing = false;
      notifyListeners();
    }

    if (launchPickerAfterFinally) {
      await authorizeSharedFolderViaPicker(folderId: folderId);
    }
  }

  Future<void> authorizeSharedFolderViaPicker({String? folderId}) async {
    _isSyncing = true;
    notifyListeners();
    try {
      final selection = await oauthService.authorizeFolderWithGooglePicker(
        initialFolderId: folderId ?? _pendingPickerFolderId,
      );
      syncEngine.recordLog(
        'PICKER_SELECTED',
        '${selection.folderId} (${selection.folderName}) pedida=${folderId ?? _pendingPickerFolderId}',
      );
      await linkExistingDriveFolder(
        selection.folderId,
        autoLaunchPicker: false,
        authorizedFileIds: selection.authorizedFileIds,
        afterPicker: true,
      );
    } on OAuthFlowException catch (e) {
      showToast(e.message, isError: true);
    } catch (e) {
      _handleSyncException(e);
    } finally {
      _isSyncing = false;
      notifyListeners();
    }
  }

  Future<void> waitForPendingSync() async {
    final active = _syncQueueFuture;
    if (active != null) {
      await active;
    }
  }

  Future<void> refreshFromDrive({bool silentToast = false}) async {
    await waitForPendingSync();
    if (_driveBinding == null) {
      await _reopenLocalReadDb();
      if (!silentToast) {
        showToast('Copia SQLite local recargada.');
      }
      notifyListeners();
      return;
    }

    _isSyncing = true;
    _remoteLockBusy = false;
    notifyListeners();
    try {
      _readDb?.close();
      _readDb = null;
      await syncEngine.syncReadFromDrive();
      _driveBinding = await credentialsStore.readDriveBinding();
      await _reopenLocalReadDb();
      _maybeStartOrphanPhotoSweep();
      if (!silentToast) {
        showToast('Inventario sincronizado con Google Drive.');
      }
    } catch (e) {
      await _reopenLocalReadDb();
      _handleSyncException(e);
    } finally {
      _isSyncing = false;
      notifyListeners();
    }
  }

  /// Barrido de fotos huérfanas en `/fotos/` (subidas cuya transacción
  /// falló). Corre en segundo plano tras un refresh exitoso, solo con sesión,
  /// sin cambios pendientes y como mucho una vez cada 7 días por dispositivo.
  void _maybeStartOrphanPhotoSweep() {
    if (_orphanPhotoSweep != null || _disposed) return;
    final binding = _driveBinding;
    final readDb = _readDb;
    if (binding == null || binding.readOnly || !isSignedIn || readDb == null) {
      return;
    }
    if (_pendingSyncOps.isNotEmpty || !photoService.isOrphanSweepDue()) return;

    // Las referencias salen del inventario.db recién sincronizado, antes de
    // cualquier await, para no leer un SQLite que otra operación reemplace.
    final referenced = readDb.allReferencedPhotoIds();
    _orphanPhotoSweep = photoService
        .purgeOrphanPhotos(referencedFileIds: referenced)
        .catchError((Object e) {
          syncEngine.recordLog('PHOTO_ORPHAN_ERROR', '$e');
          return 0;
        })
        .whenComplete(() => _orphanPhotoSweep = null);
  }

  /// Espera el barrido de fotos huérfanas en curso, si lo hay (para tests).
  @visibleForTesting
  Future<int?> waitForOrphanPhotoSweep() async => _orphanPhotoSweep;

  Future<void> disconnectGoogleDrive() async {
    _pendingSyncOps.clear();
    await waitForPendingSync();
    await oauthService.signOut();
    await photoService.clearLocalCache();
    _sessionTokens = null;
    _driveBinding = null;
    _sharedMembers = const [];
    _publicReadOnlyPermission = null;
    _sharedMembersLoadedForFolderId = null;
    _pendingPickerFolderId = null;
    _needsFirstInventoryChoice = false;
    _unsupportedRemoteVersion = null;
    _remoteLockBusy = false;
    // La copia local es del inventario de esa cuenta: se borra para que el
    // dispositivo quede vacío y no muestre almacenes ajenos sin sesión.
    _readDb?.close();
    _readDb = null;
    await syncEngine.clearLocalWorkspace();
    _searchQuery = '';
    _pdfSelectedBoxIds.clear();
    _pdfBoxCopies.clear();
    await _reopenLocalReadDb();
    resetHistoryToRoot(rootView: _view);
    showToast('Cuenta de Google Drive desvinculada de este dispositivo.');
    notifyListeners();
  }

  Future<void> loadDemoDataIntoLocalSqlite({
    bool includeSamplePhotos = true,
  }) async {
    if (includeSamplePhotos) {
      await materializeDemoPhotosInCache(photoService);
    }
    await _runMutation(
      opCode: 'SEED_DEMO',
      summary: 'Datos de demostración cargados en SQLite',
      mutator: (wdb) {
        seedDemoInventory(wdb, includeSamplePhotos: includeSamplePhotos);
        return true;
      },
      successToast: 'Datos de ejemplo cargados en SQLite.',
    );
    _selectedAlmacenId = 1;
    _selectedCajaId = 14;
    _pdfSelectedBoxIds
      ..clear()
      ..addAll([14, 15, 7]);
    _pdfBoxCopies
      ..clear()
      ..addAll({14: 1, 15: 1, 7: 1});
    notifyListeners();
  }

  // ================= ESCRITURAS SINCRONIZADAS =================

  void _safeNotify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  void _updateUploadProgress(double? progress, String stage) {
    _syncUploadProgress = progress?.clamp(0.0, 1.0);
    _syncUploadStage = stage;
    _safeNotify();
  }

  Future<bool> _runMutation<T>({
    required String opCode,
    required String summary,
    Future<void> Function()? beforeLock,
    required T Function(BoxHomeDatabase db) mutator,
    Future<void> Function(T result)? onAfterCommit,
    String Function(T result)? successToastBuilder,
    String? successToast,
    String? undoLabel,
    Future<void> Function()? onUndo,
  }) async {
    if (isReadOnlyGuest) {
      showToast(
        'Estás en modo solo lectura. Iniciá sesión con Google para editar.',
        isError: true,
        actionLabel: 'Iniciar sesión',
        onAction: signInWithGoogleDrive,
      );
      return false;
    }
    if (optimisticCloudSync && _driveBinding != null) {
      return _runOptimisticCloudMutation<T>(
        opCode: opCode,
        summary: summary,
        beforeLock: beforeLock,
        mutator: mutator,
        onAfterCommit: onAfterCommit,
        successToastBuilder: successToastBuilder,
        successToast: successToast,
        undoLabel: undoLabel,
        onUndo: onUndo,
      );
    }

    _isSyncing = true;
    _remoteLockBusy = false;
    _safeNotify();

    try {
      if (beforeLock != null) {
        await beforeLock();
      }
      _readDb?.close();
      _readDb = null;

      final res = await syncEngine.executeWriteTransaction<T>(
        operationCode: opCode,
        summary: summary,
        mutator: mutator,
        onAfterCommit: onAfterCommit,
      );
      _driveBinding = await credentialsStore.readDriveBinding();
      await _reopenLocalReadDb();

      final msg = successToastBuilder != null
          ? successToastBuilder(res)
          : successToast;
      if (msg != null) {
        showToast(msg, actionLabel: undoLabel, onAction: onUndo);
      }
      return true;
    } catch (e) {
      await _reopenLocalReadDb();
      _handleSyncException(e);
      return false;
    } finally {
      _isSyncing = false;
      _safeNotify();
    }
  }

  Future<bool> _runOptimisticCloudMutation<T>({
    required String opCode,
    required String summary,
    Future<void> Function()? beforeLock,
    required T Function(BoxHomeDatabase db) mutator,
    Future<void> Function(T result)? onAfterCommit,
    String Function(T result)? successToastBuilder,
    String? successToast,
    String? undoLabel,
    Future<void> Function()? onUndo,
  }) async {
    if (!isOnline) {
      showToast(
        'Necesitás conexión a Internet para guardar cambios en BoxHome.',
        isError: true,
      );
      return false;
    }

    _remoteLockBusy = false;

    try {
      if (beforeLock != null) {
        _updateUploadProgress(
          _syncUploadProgress ?? 0.05,
          'Procesando adjuntos...',
        );
        await beforeLock();
      }

      // 1. Aplicar inmediatamente en el SQLite local para respuesta instantánea
      _readDb?.close();
      _readDb = null;
      Directory(syncEngine.workspaceDirectoryPath).createSync(recursive: true);
      final localDb = BoxHomeDatabase.open(
        syncEngine.workingDbPath,
        supportedVersion: syncEngine.supportedDbVersion,
        migrations: syncEngine.migrations,
      );
      late final T localRes;
      try {
        localRes = mutator(localDb);
        localDb.verifyIntegrity();
      } finally {
        localDb.close();
      }
      await _reopenLocalReadDb();

      final msg = successToastBuilder != null
          ? successToastBuilder(localRes)
          : successToast;
      if (msg != null) {
        showToast(msg, actionLabel: undoLabel, onAction: onUndo);
      }

      // 2. Encolar subida real a Google Drive en segundo plano
      _pendingSyncOps.add(
        _PendingCloudMutation(
          opCode: opCode,
          summary: summary,
          runMutator: (wdb) => mutator(wdb),
          runAfterCommit: onAfterCommit == null
              ? null
              : (res) => onAfterCommit(res as T),
        ),
      );
      if (!_isBackgroundSyncing) {
        _updateUploadProgress(0.08, 'Preparando subida a Google Drive...');
      } else {
        _safeNotify();
      }
      _ensureSyncQueueRunning();
      return true;
    } catch (e) {
      await _reopenLocalReadDb();
      if (!_isBackgroundSyncing && _pendingSyncOps.isEmpty) {
        _syncUploadProgress = null;
        _syncUploadStage = '';
      }
      _handleSyncException(e);
      _safeNotify();
      return false;
    }
  }

  void _ensureSyncQueueRunning() {
    if (_syncQueueFuture != null) return;
    _syncQueueFuture = _drainSyncQueue().whenComplete(() {
      _syncQueueFuture = null;
      if (_pendingSyncOps.isNotEmpty && !_disposed) {
        _ensureSyncQueueRunning();
      }
    });
  }

  Future<void> _drainSyncQueue() async {
    _isBackgroundSyncing = true;
    _safeNotify();
    var hadError = false;

    try {
      while (_pendingSyncOps.isNotEmpty && !_disposed) {
        if (_driveBinding == null) {
          _pendingSyncOps.clear();
          break;
        }
        final batch = List<_PendingCloudMutation>.from(_pendingSyncOps);
        _pendingSyncOps.clear();
        _inFlightBatchCount = batch.length;
        _safeNotify();

        final opCode = batch.length == 1
            ? batch.first.opCode
            : 'BATCH_${batch.length}_OPS';
        final summary = batch.length == 1
            ? batch.first.summary
            : '${batch.length} cambios sincronizados en lote';

        try {
          await syncEngine.executeWriteTransaction<List<Object?>>(
            operationCode: opCode,
            summary: summary,
            onProgress: (p, stage) {
              if (!_disposed) {
                _updateUploadProgress(p, stage);
              }
            },
            mutator: (wdb) {
              final results = <Object?>[];
              for (final job in batch) {
                results.add(job.runMutator(wdb));
              }
              return results;
            },
            onAfterCommit: (results) async {
              for (var i = 0; i < batch.length; i++) {
                final cb = batch[i].runAfterCommit;
                if (cb != null) {
                  await cb(results[i]);
                }
              }
            },
            onSyncWorkingDb: (stagingFile) async {
              if (_pendingSyncOps.isEmpty && !_disposed) {
                _readDb?.close();
                _readDb = null;
                await stagingFile.copy(syncEngine.workingDbPath);
                await _reopenLocalReadDb();
              }
            },
          );
          _driveBinding = await credentialsStore.readDriveBinding();
        } catch (e) {
          hadError = true;
          _pendingSyncOps.clear();
          _inFlightBatchCount = 0;
          if (!_disposed) {
            _handleSyncException(e);
            try {
              _readDb?.close();
              _readDb = null;
              await syncEngine.syncReadFromDrive();
              _driveBinding = await credentialsStore.readDriveBinding();
            } catch (_) {}
            await _reopenLocalReadDb();
          }
          break;
        } finally {
          _inFlightBatchCount = 0;
        }
      }

      if (!hadError && !_disposed && _pendingSyncOps.isEmpty) {
        _updateUploadProgress(1.0, 'Cambios sincronizados');
        await Future<void>.delayed(const Duration(milliseconds: 350));
      }
    } finally {
      _isBackgroundSyncing = false;
      if (_pendingSyncOps.isEmpty) {
        _syncUploadProgress = null;
        _syncUploadStage = '';
      }
      _safeNotify();
    }
  }

  void _handleSyncException(Object error) {
    if (error is UnsupportedSchemaVersionException) {
      _unsupportedRemoteVersion = error.foundVersion;
      _checkForUpdatesOnce();
      showToast(
        'Inventario actualizado desde una versión más nueva de BoxHome.',
        isError: true,
      );
    } else if (error is LockBusyException) {
      _remoteLockBusy = true;
      showToast(
        'Otra persona de la casa está guardando cambios en este momento. Probá en unos segundos.',
        isError: true,
      );
    } else if (error is LockConflictException) {
      _remoteLockBusy = true;
      showToast(error.message, isError: true);
    } else if (error is OfflineOperationBlockedException) {
      showToast(error.message, isError: true);
    } else if (error is DriveWritePermissionDeniedException) {
      syncEngine.recordLog(
        'WRITE_PERMISSION_DENIED',
        '${error.resourceId}: ${error.details ?? 'sin detalle'}',
      );
      showToast(error.toString(), isError: true);
    } else if (error is DriveApiException &&
        error.statusCode == 401 &&
        _sessionTokens != null) {
      syncEngine.recordLog('SESSION_REJECTED', error.rawBody ?? error.message);
      showToast(
        error.message,
        isError: true,
        actionLabel: 'Iniciar sesión',
        onAction: signInWithGoogleDrive,
      );
    } else if (error is DriveApiException) {
      final activationUrl = error.activationUrl;
      showToast(
        error.message,
        isError: true,
        actionLabel: activationUrl != null ? 'Habilitar API ↗' : null,
        onAction: activationUrl != null
            ? () async {
                await launchUrl(
                  Uri.parse(activationUrl),
                  mode: LaunchMode.externalApplication,
                );
              }
            : null,
      );
    } else {
      showToast(error.toString(), isError: true);
    }
  }

  // Operaciones CRUD completas con soporte de fotos, movimiento y purga física

  Future<bool> saveAlmacen({
    int? idAlmacen,
    required String ubicacion,
    String? descripcion,
    List<DraftPhotoItem>? draftPhotos,
  }) async {
    final prevFotos = idAlmacen != null
        ? (db?.getAlmacenById(idAlmacen)?.fotos ?? const <String>[])
        : const <String>[];
    List<String>? resolvedFotos;
    var removedCandidates = const <String>[];

    return _runMutation<List<String>>(
      opCode: idAlmacen == null ? 'INSERT_ALMACEN' : 'UPDATE_ALMACEN',
      summary: idAlmacen == null
          ? 'Nuevo almacén "$ubicacion"'
          : 'Actualizado almacén #$idAlmacen',
      beforeLock: draftPhotos == null
          ? null
          : () async {
              final r = await photoService.resolveDraftPhotos(
                previousFileIds: prevFotos,
                draftItems: draftPhotos,
              );
              resolvedFotos = r.finalFileIds;
              removedCandidates = r.removedCandidateIds;
            },
      mutator: (wdb) {
        if (idAlmacen == null) {
          wdb.createAlmacen(
            ubicacion: ubicacion,
            descripcion: descripcion,
            fotos: resolvedFotos ?? const [],
          );
          return const <String>[];
        }
        wdb.updateAlmacen(
          idAlmacen: idAlmacen,
          ubicacion: ubicacion,
          descripcion: descripcion,
          fotos: resolvedFotos,
        );
        return wdb.filterUnreferencedPhotoIds(removedCandidates);
      },
      onAfterCommit: (unreferencedIds) async {
        if (unreferencedIds.isNotEmpty) {
          await photoService.deletePhysicalPhotos(unreferencedIds);
        }
      },
      successToast: idAlmacen == null
          ? 'Almacén guardado.'
          : 'Almacén actualizado.',
    );
  }

  Future<bool> archiveAlmacen(int idAlmacen) {
    return _runMutation(
      opCode: 'ARCHIVE_ALMACEN',
      summary: 'Almacén #$idAlmacen enviado a papelera',
      mutator: (wdb) => wdb.archiveAlmacen(idAlmacen),
      successToast: 'Almacén enviado a papelera.',
      undoLabel: 'Deshacer',
      onUndo: () => restoreEntity('almacen', idAlmacen),
    );
  }

  Future<bool> saveCaja({
    int? idCaja,
    required int idAlmacen,
    required String nombre,
    String? descripcion,
    List<DraftPhotoItem>? draftPhotos,
  }) async {
    final prevFotos = idCaja != null
        ? (db?.getCajaById(idCaja)?.fotos ?? const <String>[])
        : const <String>[];
    List<String>? resolvedFotos;
    var removedCandidates = const <String>[];

    return _runMutation<(CajaRecord?, List<String>)>(
      opCode: idCaja == null ? 'INSERT_CAJA' : 'UPDATE_CAJA',
      summary: idCaja == null
          ? 'Nueva caja "$nombre"'
          : 'Actualizada caja #$idCaja',
      beforeLock: draftPhotos == null
          ? null
          : () async {
              final r = await photoService.resolveDraftPhotos(
                previousFileIds: prevFotos,
                draftItems: draftPhotos,
              );
              resolvedFotos = r.finalFileIds;
              removedCandidates = r.removedCandidateIds;
            },
      mutator: (wdb) {
        if (idCaja == null) {
          final created = wdb.createCaja(
            idAlmacen: idAlmacen,
            nombre: nombre,
            descripcion: descripcion,
            fotos: resolvedFotos ?? const [],
          );
          return (created, const <String>[]);
        }
        final updated = wdb.updateCaja(
          idCaja: idCaja,
          idAlmacen: idAlmacen,
          nombre: nombre,
          descripcion: descripcion,
          fotos: resolvedFotos,
        );
        return (updated, wdb.filterUnreferencedPhotoIds(removedCandidates));
      },
      onAfterCommit: (tuple) async {
        if (tuple.$2.isNotEmpty) {
          await photoService.deletePhysicalPhotos(tuple.$2);
        }
      },
      successToastBuilder: (tuple) => idCaja == null && tuple.$1 != null
          ? 'Caja #${tuple.$1!.idCaja} creada.'
          : 'Caja actualizada.',
    );
  }

  Future<bool> archiveCaja(int idCaja) {
    return _runMutation(
      opCode: 'ARCHIVE_CAJA',
      summary: 'Caja #$idCaja enviada a papelera',
      mutator: (wdb) => wdb.archiveCaja(idCaja),
      successToast: 'Caja enviada a papelera.',
      undoLabel: 'Deshacer',
      onUndo: () => restoreEntity('caja', idCaja),
    );
  }

  Future<bool> saveCatalogo({
    int? idCatalogo,
    required String nombre,
    String? descripcion,
  }) {
    if (idCatalogo == null) {
      return _runMutation(
        opCode: 'INSERT_CATALOGO',
        summary: 'Nuevo artículo en catálogo "$nombre"',
        mutator: (wdb) =>
            wdb.createCatalogo(nombre: nombre, descripcion: descripcion),
        successToast: 'Agregado al catálogo reutilizable.',
      );
    }
    return _runMutation(
      opCode: 'UPDATE_CATALOGO',
      summary: 'Actualizado catálogo #$idCatalogo',
      mutator: (wdb) => wdb.updateCatalogo(
        idCatalogo: idCatalogo,
        nombre: nombre,
        descripcion: descripcion,
      ),
      successToast: 'Catálogo actualizado.',
    );
  }

  Future<bool> archiveCatalogo(int idCatalogo) {
    return _runMutation(
      opCode: 'ARCHIVE_CATALOGO',
      summary: 'Catálogo #$idCatalogo enviado a papelera',
      mutator: (wdb) => wdb.archiveCatalogo(idCatalogo),
      successToast: 'Artículo quitado del catálogo (enviado a papelera).',
      undoLabel: 'Deshacer',
      onUndo: () => restoreEntity('catalogo', idCatalogo),
    );
  }

  Future<bool> saveItem({
    int? idProductoXCaja,
    required int idCaja,
    required String nombre,
    String? descripcion,
    required bool mostrarCantidad,
    required int cantidad,
    int? idCatalogo,
    bool saveToCatalog = false,
    List<DraftPhotoItem>? draftPhotos,
  }) async {
    final prevFotos = idProductoXCaja != null
        ? (db?.getItemById(idProductoXCaja)?.fotos ?? const <String>[])
        : const <String>[];
    List<String>? resolvedFotos;
    var removedCandidates = const <String>[];

    return _runMutation<List<String>>(
      opCode: idProductoXCaja == null ? 'INSERT_ITEM' : 'UPDATE_ITEM',
      summary: idProductoXCaja == null
          ? 'Agregado "$nombre" en caja #$idCaja'
          : 'Editado ítem "$nombre"',
      beforeLock: draftPhotos == null
          ? null
          : () async {
              final r = await photoService.resolveDraftPhotos(
                previousFileIds: prevFotos,
                draftItems: draftPhotos,
              );
              resolvedFotos = r.finalFileIds;
              removedCandidates = r.removedCandidateIds;
            },
      mutator: (wdb) {
        if (idProductoXCaja == null) {
          wdb.addItemToCaja(
            idCaja: idCaja,
            nombre: nombre,
            descripcion: descripcion,
            fotos: resolvedFotos ?? const [],
            mostrarCantidad: mostrarCantidad,
            cantidad: cantidad,
            idCatalogo: idCatalogo,
            saveToCatalog: saveToCatalog,
          );
          return const <String>[];
        }
        wdb.updateItem(
          idProductoXCaja: idProductoXCaja,
          nombre: nombre,
          descripcion: descripcion,
          fotos: resolvedFotos,
          mostrarCantidad: mostrarCantidad,
          cantidad: cantidad,
          idCatalogo: idCatalogo,
          saveToCatalog: saveToCatalog,
        );
        return wdb.filterUnreferencedPhotoIds(removedCandidates);
      },
      onAfterCommit: (unreferencedIds) async {
        if (unreferencedIds.isNotEmpty) {
          await photoService.deletePhysicalPhotos(unreferencedIds);
        }
      },
      successToast: idProductoXCaja == null
          ? 'Producto guardado en la caja.'
          : 'Producto actualizado.',
    );
  }

  Future<bool> adjustItemQty(int idProductoXCaja, int delta) {
    return _runMutation(
      opCode: 'ADJUST_QTY',
      summary: 'Stock ajustado (${delta > 0 ? '+$delta' : '$delta'})',
      mutator: (wdb) => wdb.adjustItemQty(idProductoXCaja, delta),
      successToast: 'Cantidad actualizada.',
    );
  }

  Future<bool> moveItem({
    required int idProductoXCaja,
    required int targetCajaId,
    required int qty,
  }) {
    final wasCounted = db?.getItemById(idProductoXCaja)?.mostrarCantidad ?? false;
    return _runMutation(
      opCode: 'MOVE_ATOMIC',
      summary: 'Movimiento atómico hacia caja #$targetCajaId',
      mutator: (wdb) => wdb.moveItemUnits(
        idProductoXCaja: idProductoXCaja,
        targetCajaId: targetCajaId,
        qty: qty,
      ),
      successToast: wasCounted
          ? 'Movidas $qty unidad(es) a la Caja #$targetCajaId.'
          : 'Producto movido a la Caja #$targetCajaId.',
    );
  }

  Future<bool> archiveItem(int idProductoXCaja) {
    return _runMutation(
      opCode: 'ARCHIVE_ITEM',
      summary: 'Producto #$idProductoXCaja enviado a papelera',
      mutator: (wdb) => wdb.archiveItem(idProductoXCaja),
      successToast: 'Producto enviado a papelera.',
      undoLabel: 'Deshacer',
      onUndo: () => restoreEntity('producto', idProductoXCaja),
    );
  }

  Future<bool> restoreEntity(String kind, int id) {
    return _runMutation(
      opCode: 'RESTORE_${kind.toUpperCase()}',
      summary: 'Restaurado $kind #$id desde papelera',
      mutator: (wdb) => switch (kind) {
        'almacen' => wdb.restoreAlmacen(id),
        'caja' => wdb.restoreCaja(id),
        'catalogo' => wdb.restoreCatalogo(id),
        _ => wdb.restoreItem(id),
      },
      successToast: 'Elemento restaurado al inventario activo.',
    );
  }

  Future<bool> purgeEntity(String kind, int id) {
    return _runMutation<List<String>>(
      opCode: 'PURGE_DRIVE',
      summary: 'Purga física de $kind #$id + borrado de .jpg en Drive',
      mutator: (wdb) => wdb.purgeEntity(kind, id),
      onAfterCommit: (unreferencedPhotoIds) async {
        if (unreferencedPhotoIds.isNotEmpty) {
          await photoService.deletePhysicalPhotos(unreferencedPhotoIds);
        }
      },
      successToastBuilder: (photoIds) => photoIds.isEmpty
          ? 'Elemento eliminado definitivamente.'
          : 'Elemento y ${photoIds.length} foto(s) eliminados definitivamente.',
    );
  }

  Future<bool> purgeAllArchived(String filterKind) {
    return _runMutation<List<String>>(
      opCode: 'PURGE_ALL_DRIVE',
      summary: 'Vaciar papelera ($filterKind) + borrado de .jpg en Drive',
      mutator: (wdb) => wdb.purgeAllArchived(filterKind: filterKind),
      onAfterCommit: (unreferencedPhotoIds) async {
        if (unreferencedPhotoIds.isNotEmpty) {
          await photoService.deletePhysicalPhotos(unreferencedPhotoIds);
        }
      },
      successToastBuilder: (photoIds) => photoIds.isEmpty
          ? 'Papelera vaciada definitivamente.'
          : 'Papelera vaciada (${photoIds.length} foto(s) eliminadas de Drive).',
    );
  }

  @override
  void dispose() {
    _disposed = true;
    _pendingSyncOps.clear();
    connectivity.removeListener(_onConnectivityChanged);
    _deepLinkCoordinator?.dispose();
    _readDb?.close();
    super.dispose();
  }
}
