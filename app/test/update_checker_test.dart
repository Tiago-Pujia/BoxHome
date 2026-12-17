import 'dart:convert';
import 'dart:io';

import 'package:boxhome/core/connectivity/connectivity_monitor.dart';
import 'package:boxhome/core/theme/boxhome_tokens.dart';
import 'package:boxhome/core/updates/app_version.dart';
import 'package:boxhome/core/updates/update_checker.dart';
import 'package:boxhome/data/drive/drive_credentials_store.dart';
import 'package:boxhome/data/drive/drive_sync_engine.dart';
import 'package:boxhome/data/drive/google_oauth_service.dart';
import 'package:boxhome/data/local/demo_seed.dart';
import 'package:boxhome/main.dart';
import 'package:boxhome/state/boxhome_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqlite3/sqlite3.dart';

import 'drive_lock_sync_test.dart';

/// Devuelve siempre la misma release sin salir a la red.
class FakeUpdateChecker implements UpdateChecker {
  FakeUpdateChecker(this.release, {this.error});

  final ReleaseInfo? release;
  final UpdateCheckException? error;
  int calls = 0;

  @override
  Future<ReleaseInfo> fetchLatestRelease() async {
    calls++;
    if (error != null) throw error!;
    return release!;
  }
}

ReleaseInfo releaseOf(String version) => ReleaseInfo(
  version: AppVersion.tryParse(version)!,
  pageUrl: Uri.parse(
    'https://github.com/Tiago-Pujia/control-almacen/releases/tag/v$version',
  ),
);

Map<String, dynamic> githubJson(String tag, {bool draft = false}) => {
  'tag_name': tag,
  'draft': draft,
  'html_url':
      'https://github.com/Tiago-Pujia/control-almacen/releases/tag/$tag',
  'published_at': '2027-01-10T12:00:00Z',
  'assets': [
    {
      'name': 'BoxHome-0.3.0-android-arm64-v8a.apk',
      'browser_download_url':
          'https://example.test/BoxHome-0.3.0-android-arm64-v8a.apk',
    },
    {
      'name': 'BoxHome-0.3.0-windows-arm64-setup.exe',
      'browser_download_url':
          'https://example.test/BoxHome-0.3.0-windows-arm64-setup.exe',
    },
    {
      'name': 'BoxHome-0.3.0-android.apk',
      'browser_download_url': 'https://example.test/BoxHome-0.3.0-android.apk',
    },
    {
      'name': 'BoxHome-0.3.0-windows-x64-setup.exe',
      'browser_download_url':
          'https://example.test/BoxHome-0.3.0-windows-x64-setup.exe',
    },
    {
      'name': 'boxhome_0.3.0_amd64.deb',
      'browser_download_url': 'https://example.test/boxhome_0.3.0_amd64.deb',
    },
  ],
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => BoxHomeTokens.applyBrightness(Brightness.light));
  tearDown(() => BoxHomeTokens.applyBrightness(Brightness.light));

  group('AppVersion', () {
    test('kBoxHomeVersion coincide con version: de pubspec.yaml', () {
      final pubspec = File('pubspec.yaml').readAsStringSync();
      final match = RegExp(
        r'^version:\s*([^+\s]+)',
        multiLine: true,
      ).firstMatch(pubspec);
      expect(match, isNotNull);
      expect(kBoxHomeVersion, match!.group(1));
      expect(AppVersion.current.toString(), kBoxHomeVersion);
    });

    test('interpreta tags con v, prerelease y build', () {
      expect(AppVersion.tryParse('v1.2.3').toString(), '1.2.3');
      expect(AppVersion.tryParse('1.2.3+7').toString(), '1.2.3');
      expect(AppVersion.tryParse('0.3.0-beta.1')!.isPreRelease, isTrue);
      expect(AppVersion.tryParse('latest'), isNull);
      expect(AppVersion.tryParse('1.2'), isNull);
    });

    test('ordena según SemVer', () {
      AppVersion v(String s) => AppVersion.tryParse(s)!;
      expect(v('0.3.0') > v('0.2.9'), isTrue);
      expect(v('0.10.0') > v('0.9.0'), isTrue);
      expect(v('1.0.0') > v('0.99.99'), isTrue);
      expect(v('0.3.0') > v('0.3.0-rc.1'), isTrue);
      expect(v('0.3.0-beta.2') > v('0.3.0-beta.1'), isTrue);
      expect(v('0.3.0-beta.10') > v('0.3.0-beta.9'), isTrue);
      expect(v('0.3.0-rc.1') > v('0.3.0-beta.5'), isTrue);
      expect(v('v0.3.0'), v('0.3.0+5'));
      expect(v('0.3.0') > v('0.3.0'), isFalse);
    });
  });

  group('ReleaseInfo.fromGitHubJson', () {
    test('elige el .apk universal en Android y el instalador según la arquitectura en Windows', () {
      final android = ReleaseInfo.fromGitHubJson(
        githubJson('v0.3.0'),
        platform: UpdatePlatform.android,
      )!;
      expect(android.version.toString(), '0.3.0');
      // El universal, aunque haya APK por ABI antes en la lista.
      expect(android.bestUrl.path, endsWith('/BoxHome-0.3.0-android.apk'));

      final windows = ReleaseInfo.fromGitHubJson(
        githubJson('v0.3.0'),
        platform: UpdatePlatform.windows,
      )!;
      expect(windows.bestUrl.path, endsWith('windows-x64-setup.exe'));

      final windowsArm = ReleaseInfo.fromGitHubJson(
        githubJson('v0.3.0'),
        platform: UpdatePlatform.windowsArm64,
      )!;
      expect(windowsArm.bestUrl.path, endsWith('windows-arm64-setup.exe'));
    });

    test('en Linux abre la página de la release (depende de la distro)', () {
      final linux = ReleaseInfo.fromGitHubJson(
        githubJson('v0.3.0'),
        platform: UpdatePlatform.linux,
      )!;
      expect(linux.downloadUrl, isNull);
      expect(linux.bestUrl.path, endsWith('/releases/tag/v0.3.0'));
    });

    test('ignora borradores y tags que no son versiones', () {
      expect(
        ReleaseInfo.fromGitHubJson(
          githubJson('v0.3.0', draft: true),
          platform: UpdatePlatform.android,
        ),
        isNull,
      );
      expect(
        ReleaseInfo.fromGitHubJson(
          githubJson('nightly'),
          platform: UpdatePlatform.android,
        ),
        isNull,
      );
    });
  });

  group('GitHubReleasesUpdateChecker', () {
    test('consulta releases/latest del repositorio sin credenciales', () async {
      late http.Request seen;
      final checker = GitHubReleasesUpdateChecker(
        platform: UpdatePlatform.android,
        httpClient: MockClient((request) async {
          seen = request;
          return http.Response(jsonEncode(githubJson('v0.3.0')), 200);
        }),
      );
      final release = await checker.fetchLatestRelease();
      expect(release.version.toString(), '0.3.0');
      expect(
        seen.url.toString(),
        'https://api.github.com/repos/Tiago-Pujia/control-almacen/releases/latest',
      );
      expect(seen.headers.containsKey('Authorization'), isFalse);
    });

    test('traduce 404 y respuestas inválidas a UpdateCheckException', () async {
      for (final response in [
        http.Response('{"message":"Not Found"}', 404),
        http.Response('<html>', 200),
        http.Response('[]', 200),
        http.Response('', 503),
      ]) {
        final checker = GitHubReleasesUpdateChecker(
          platform: UpdatePlatform.linux,
          httpClient: MockClient((_) async => response),
        );
        await expectLater(
          checker.fetchLatestRelease(),
          throwsA(isA<UpdateCheckException>()),
        );
      }
    });
  });

  group('BrowserUxPreferences', () {
    test('persiste el interruptor y la versión descartada', () {
      const prefs = BrowserUxPreferences(
        checkForUpdates: false,
        dismissedUpdateVersion: '0.3.0',
      );
      final restored = BrowserUxPreferences.fromJson(prefs.toJson());
      expect(restored.checkForUpdates, isFalse);
      expect(restored.dismissedUpdateVersion, '0.3.0');

      // Preferencias anteriores a la Fase 6: avisos activados.
      final legacy = BrowserUxPreferences.fromJson({'uiScale': 1.0});
      expect(legacy.checkForUpdates, isTrue);
      expect(legacy.dismissedUpdateVersion, isNull);
    });
  });

  group('BoxHomeController y nuevas versiones', () {
    late Directory dir;

    setUp(() => dir = Directory.systemTemp.createTempSync('boxhome_updates_'));
    tearDown(() => dir.deleteSync(recursive: true));

    Future<BoxHomeController> buildController({
      required UpdateChecker? checker,
      DriveCredentialsStore? store,
      bool online = true,
      bool seed = false,
    }) async {
      final connectivity = ControllableConnectivityService(
        initialOnline: online,
      );
      final credentials =
          store ?? DriveCredentialsStore(InMemorySecureKeyValueStore());
      final syncEngine = DriveSyncEngine(
        remote: FakeGoogleDriveRemote(),
        credentialsStore: credentials,
        workspaceDirectoryPath: dir.path,
        isOnlineCheck: connectivity.checkNow,
      );
      if (seed) {
        await syncEngine.initializeNewInventoryFolder();
        await syncEngine.executeWriteTransaction<void>(
          operationCode: 'SEED_UPDATES',
          summary: 'Semilla actualizaciones',
          mutator: (wdb) => seedDemoInventory(wdb, includeSamplePhotos: false),
        );
      }
      final controller = BoxHomeController(
        connectivity: connectivity,
        credentialsStore: credentials,
        oauthService: GoogleOAuthService(credentialsStore: credentials),
        syncEngine: syncEngine,
        updateChecker: checker,
      );
      await controller.initialize();
      // El chequeo inicial corre sin await.
      await Future<void>.delayed(const Duration(milliseconds: 10));
      return controller;
    }

    test('sin UpdateChecker no consulta ni muestra avisos', () async {
      final controller = await buildController(checker: null);
      addTearDown(controller.dispose);
      expect(controller.canCheckForUpdates, isFalse);
      expect(controller.availableUpdate, isNull);
      expect(controller.showUpdateBanner, isFalse);
      expect(controller.installedVersion, kBoxHomeVersion);
    });

    test('avisa de una versión más nueva y recuerda el descarte', () async {
      final store = DriveCredentialsStore(InMemorySecureKeyValueStore());
      final checker = FakeUpdateChecker(releaseOf('99.0.0'));
      final controller = await buildController(checker: checker, store: store);
      addTearDown(controller.dispose);

      expect(checker.calls, 1);
      expect(controller.availableUpdate?.version.toString(), '99.0.0');
      expect(controller.showUpdateBanner, isTrue);

      await controller.dismissUpdateBanner();
      expect(controller.showUpdateBanner, isFalse);
      // Sigue disponible en Ajustes aunque se cierre el aviso.
      expect(controller.availableUpdate, isNotNull);
      final prefs = await store.readBrowserUxPreferences();
      expect(prefs.dismissedUpdateVersion, '99.0.0');
    });

    test('la misma versión (o una más vieja) no genera aviso', () async {
      final controller = await buildController(
        checker: FakeUpdateChecker(releaseOf(kBoxHomeVersion)),
      );
      addTearDown(controller.dispose);
      expect(controller.lastUpdateCheckAt, isNotNull);
      expect(controller.availableUpdate, isNull);
      expect(controller.showUpdateBanner, isFalse);
    });

    test('con los avisos desactivados no consulta al abrir', () async {
      final store = DriveCredentialsStore(InMemorySecureKeyValueStore());
      await store.saveBrowserUxPreferences(
        const BrowserUxPreferences(checkForUpdates: false),
      );
      final checker = FakeUpdateChecker(releaseOf('99.0.0'));
      final controller = await buildController(checker: checker, store: store);
      addTearDown(controller.dispose);
      expect(checker.calls, 0);

      // El botón "Buscar actualizaciones" sigue funcionando.
      await controller.checkForUpdates(manual: true);
      expect(checker.calls, 1);
      expect(controller.availableUpdate, isNotNull);
      expect(controller.showUpdateBanner, isFalse);
    });

    test('sin conexión no sale a la red (RNF-04)', () async {
      final checker = FakeUpdateChecker(releaseOf('99.0.0'));
      final controller = await buildController(checker: checker, online: false);
      addTearDown(controller.dispose);
      await controller.checkForUpdates(manual: true);
      expect(checker.calls, 0);
      expect(controller.availableUpdate, isNull);
    });

    test('un error de GitHub queda informado sin romper la app', () async {
      final controller = await buildController(
        checker: FakeUpdateChecker(
          null,
          error: const UpdateCheckException('No se pudo conectar con GitHub.'),
        ),
      );
      addTearDown(controller.dispose);
      expect(controller.updateCheckError, 'No se pudo conectar con GitHub.');
      expect(controller.availableUpdate, isNull);
      expect(controller.isCheckingUpdates, isFalse);
    });

    test(
      'un user_version superior consulta la última versión aunque los avisos estén apagados',
      () async {
        final store = DriveCredentialsStore(InMemorySecureKeyValueStore());
        await store.saveBrowserUxPreferences(
          const BrowserUxPreferences(checkForUpdates: false),
        );
        // Copia local escrita por un BoxHome más nuevo.
        final probe = DriveSyncEngine(
          remote: FakeGoogleDriveRemote(),
          credentialsStore: store,
          workspaceDirectoryPath: dir.path,
          isOnlineCheck: () async => true,
        );
        final raw = sqlite3.open(probe.workingDbPath);
        raw.execute('PRAGMA user_version = 999;');
        raw.close();

        final checker = FakeUpdateChecker(releaseOf('99.0.0'));
        final controller = await buildController(
          checker: checker,
          store: store,
        );
        addTearDown(controller.dispose);

        expect(controller.isVersionBlocked, isTrue);
        expect(checker.calls, 1);
        expect(controller.availableUpdate?.version.toString(), '99.0.0');
        // La guardia bloqueante ya tiene su botón: no se duplica el aviso.
        expect(controller.showUpdateBanner, isFalse);
      },
    );
  });

  testWidgets(
    'el aviso aparece en la barra y Ajustes muestra versión y descarga',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final dir = Directory.systemTemp.createTempSync('boxhome_updates_ui_');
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
          operationCode: 'SEED_UPDATES_UI',
          summary: 'Semilla actualizaciones UI',
          mutator: (wdb) => seedDemoInventory(wdb, includeSamplePhotos: false),
        );
        controller = BoxHomeController(
          connectivity: connectivity,
          credentialsStore: store,
          oauthService: GoogleOAuthService(credentialsStore: store),
          syncEngine: syncEngine,
          updateChecker: FakeUpdateChecker(releaseOf('99.0.0')),
        );
        await controller.initialize();
        await Future<void>.delayed(const Duration(milliseconds: 10));
      });
      addTearDown(controller.dispose);

      await tester.pumpWidget(BoxHomeRoot(controller: controller));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('update-available-banner')), findsOneWidget);
      expect(
        find.text('Hay una versión nueva de BoxHome: 99.0.0'),
        findsOneWidget,
      );

      controller.navigate(BoxHomeView.settings);
      await tester.pumpAndSettle();
      expect(find.text('Versión y actualizaciones'), findsOneWidget);
      expect(find.text(kBoxHomeVersion), findsOneWidget);
      expect(find.text('Disponible: 99.0.0'), findsOneWidget);
      expect(find.text('Descargar 99.0.0 ↗'), findsOneWidget);

      await tester.tap(find.byTooltip('Ocultar hasta la próxima versión'));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('update-available-banner')), findsNothing);
    },
  );
}
