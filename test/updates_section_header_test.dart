import 'package:flutter_test/flutter_test.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_filex/open_filex.dart';
import 'package:provider/provider.dart';
import 'package:zeta/models/update_model.dart';
import 'package:zeta/pages/settings/components/updates_section.dart';
import 'package:zeta/providers/update_provider.dart';
import 'package:zeta/theme/app_theme.dart';

class _FakeUpdateProvider extends ChangeNotifier implements UpdateProvider {
  UpdateStatus _status = UpdateStatus.idle;
  AppUpdateInfo? _updateInfo;
  DownloadProgress? _downloadProgress;
  String? _downloadedFilePath;
  String? _errorMessage;
  DateTime? _lastCheckedAt;
  String _currentVersion = '1.8.2+12';
  bool _autoCheck = true;

  int checkForUpdatesCalls = 0;
  int startDownloadCalls = 0;
  int cancelDownloadCalls = 0;
  int installCalls = 0;
  int redownloadCalls = 0;

  void configure({
    UpdateStatus? status,
    AppUpdateInfo? updateInfo,
    DownloadProgress? downloadProgress,
    String? downloadedFilePath,
    String? errorMessage,
    DateTime? lastCheckedAt,
    String? currentVersion,
  }) {
    if (status != null) _status = status;
    _updateInfo = updateInfo;
    _downloadProgress = downloadProgress;
    _downloadedFilePath = downloadedFilePath;
    _errorMessage = errorMessage;
    _lastCheckedAt = lastCheckedAt;
    if (currentVersion != null) _currentVersion = currentVersion;
    notifyListeners();
  }

  @override
  UpdateStatus get status => _status;

  @override
  AppUpdateInfo? get updateInfo => _updateInfo;

  @override
  DownloadProgress? get downloadProgress => _downloadProgress;

  @override
  String? get downloadedFilePath => _downloadedFilePath;

  @override
  String? get errorMessage => _errorMessage;

  @override
  DateTime? get lastCheckedAt => _lastCheckedAt;

  @override
  String get currentVersion => _updateInfo?.currentVersion ?? _currentVersion;

  @override
  bool get isChecking => _status == UpdateStatus.checking;

  @override
  bool get isDownloading => _status == UpdateStatus.downloading;

  @override
  bool get isDownloaded => _status == UpdateStatus.downloaded;

  @override
  bool get isUpdateAvailable => _status == UpdateStatus.updateAvailable;

  @override
  bool get isUpToDate => _status == UpdateStatus.upToDate;

  @override
  bool get hasError => _status == UpdateStatus.error;

  @override
  String get owner => 'Abhishek-Maurya2';

  @override
  String get repo => 'Zeta';

  @override
  bool get autoCheck => _autoCheck;

  @override
  Future<void> checkForUpdates({bool silent = false}) async {
    checkForUpdatesCalls++;
  }

  @override
  Future<void> startDownload() async {
    startDownloadCalls++;
  }

  @override
  Future<void> redownloadAndInstall() async {
    redownloadCalls++;
  }

  @override
  void cancelDownload() {
    cancelDownloadCalls++;
  }

  @override
  Future<OpenResult?> install() async {
    installCalls++;
    return null;
  }

  @override
  Future<void> saveSettings({
    String? owner,
    String? repo,
    bool? autoCheck,
  }) async {
    if (autoCheck != null) _autoCheck = autoCheck;
    notifyListeners();
  }

  @override
  void clearError() {
    _errorMessage = null;
    notifyListeners();
  }
}

AppUpdateInfo _sampleInfo({
  String currentVersion = '1.8.2',
  String latestVersion = '1.9.0',
}) {
  const asset = UpdateAsset(
    id: 1,
    name: 'zeta-v1.9.0.apk',
    sizeBytes: 24 * 1024 * 1024,
    browserDownloadUrl: 'https://example.com/zeta.apk',
    apiUrl: 'https://api.example.com/assets/1',
    extension: 'apk',
  );
  return AppUpdateInfo(
    currentVersion: currentVersion,
    latestVersion: latestVersion,
    tagName: 'v$latestVersion',
    releaseNotes: 'Refined Material 3 Expressive header and stability fixes.',
    apkAsset: asset,
    exeAsset: asset,
    assets: const [asset],
  );
}

Widget _wrapWithHarness(
  _FakeUpdateProvider provider, {
  Size viewportSize = const Size(700, 900),
  double textScaleFactor = 1.0,
  bool disableAnimations = false,
  void Function(String)? onToast,
}) {
  return ChangeNotifierProvider<UpdateProvider>.value(
    value: provider,
    child: MaterialApp(
      theme: AppTheme.light(const Color(0xFF6750A4)),
      home: MediaQuery(
        data: MediaQueryData(
          size: viewportSize,
          textScaler: TextScaler.linear(textScaleFactor),
          disableAnimations: disableAnimations,
        ),
        child: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: UpdatesSection(onToast: onToast ?? (_) {}),
          ),
        ),
      ),
    ),
  );
}

void main() {
  group('UpdatesSection M3 Expressive header', () {
    testWidgets('renders idle state with version tag, cookie4Sided emblem, and Check CTA',
        (tester) async {
      final provider = _FakeUpdateProvider()
        ..configure(
          status: UpdateStatus.idle,
          currentVersion: '1.8.2+12',
        );

      await tester.pumpWidget(_wrapWithHarness(provider));
      await tester.pumpAndSettle();

      expect(find.text('Zeta'), findsOneWidget);
      expect(find.text('v1.8.2 (#12)'), findsOneWidget);
      expect(find.text('Software updates'), findsOneWidget);
      expect(find.text('GitHub Releases'), findsOneWidget);
      expect(find.text('Check for Updates'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(M3ECard).first,
          matching: find.text('Zeta'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byType(M3ECard).at(1),
          matching: find.text('Check for Updates'),
        ),
        findsOneWidget,
      );
      expect(find.byType(M3EBadge), findsOneWidget);

      final shapeContainer = tester.widget<M3EShapeContainer>(
        find.byType(M3EShapeContainer).first,
      );
      expect(shapeContainer.kind, M3EShapeKind.cookie4Sided);

      await tester.tap(find.text('Check for Updates'));
      await tester.pump();
      expect(provider.checkForUpdatesCalls, 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('renders upToDate state with clover4Leaf emblem and timestamp',
        (tester) async {
      final provider = _FakeUpdateProvider()
        ..configure(
          status: UpdateStatus.upToDate,
          lastCheckedAt: DateTime.now().subtract(const Duration(minutes: 4)),
        );

      await tester.pumpWidget(_wrapWithHarness(provider));
      await tester.pumpAndSettle();

      expect(find.text('Up to date'), findsOneWidget);
      expect(find.text('Last checked 4m ago'), findsOneWidget);

      final shapeContainer = tester.widget<M3EShapeContainer>(
        find.byType(M3EShapeContainer).first,
      );
      expect(shapeContainer.kind, M3EShapeKind.clover4Leaf);
      expect(tester.takeException(), isNull);
    });

    testWidgets('renders updateAvailable state with sunny emblem and triggers download',
        (tester) async {
      final provider = _FakeUpdateProvider()
        ..configure(
          status: UpdateStatus.updateAvailable,
          updateInfo: _sampleInfo(),
        );

      await tester.pumpWidget(_wrapWithHarness(provider));
      await tester.pumpAndSettle();

      expect(find.text('v1.9.0 available'), findsOneWidget);
      expect(find.text('Update to v1.9.0 (24.0 MB)'), findsOneWidget);

      final shapeContainer = tester.widget<M3EShapeContainer>(
        find.byType(M3EShapeContainer).first,
      );
      expect(shapeContainer.kind, M3EShapeKind.sunny);

      await tester.tap(find.text('Update to v1.9.0 (24.0 MB)'));
      await tester.pump();
      expect(provider.startDownloadCalls, 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('renders downloading state with wavy progress, metrics, and Cancel action',
        (tester) async {
      final provider = _FakeUpdateProvider()
        ..configure(
          status: UpdateStatus.downloading,
          updateInfo: _sampleInfo(),
          downloadProgress: const DownloadProgress(
            progress: 0.48,
            speedKbps: 2048,
            receivedBytes: 12 * 1024 * 1024,
            totalBytes: 24 * 1024 * 1024,
          ),
        );

      await tester.pumpWidget(_wrapWithHarness(provider));
      await tester.pump();

      expect(find.text('Downloading v1.9.0'), findsOneWidget);
      expect(find.text('48% • 12.0 MB / 24.0 MB • 2.0 MB/s'), findsOneWidget);
      expect(find.byType(M3EProgressIndicator), findsOneWidget);
      expect(find.text('Cancel'), findsOneWidget);

      await tester.tap(find.text('Cancel'));
      await tester.pump();
      expect(provider.cancelDownloadCalls, 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('renders downloaded state with filled Install and outlined Redownload CTAs',
        (tester) async {
      final provider = _FakeUpdateProvider()
        ..configure(
          status: UpdateStatus.downloaded,
          updateInfo: _sampleInfo(),
          downloadedFilePath: '/tmp/zeta-v1.9.0.apk',
        );

      await tester.pumpWidget(_wrapWithHarness(provider));
      await tester.pumpAndSettle();

      expect(find.text('v1.9.0 ready to install'), findsOneWidget);
      expect(find.text('Install v1.9.0'), findsOneWidget);
      expect(find.text('Redownload'), findsOneWidget);

      await tester.tap(find.text('Install v1.9.0'));
      await tester.pump();
      expect(provider.installCalls, 1);

      await tester.tap(find.text('Redownload'));
      await tester.pump();
      expect(provider.redownloadCalls, 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('renders checking state with contained loading indicator',
        (tester) async {
      final provider = _FakeUpdateProvider()
        ..configure(status: UpdateStatus.checking);

      await tester.pumpWidget(_wrapWithHarness(provider));
      await tester.pump();

      expect(find.text('Checking for updates'), findsOneWidget);
      expect(find.byType(M3ELoadingIndicator), findsOneWidget);
      expect(find.text('Checking…'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('renders error state with recovery message and Try Again CTA',
        (tester) async {
      final provider = _FakeUpdateProvider()
        ..configure(
          status: UpdateStatus.error,
          errorMessage: 'Network timeout while checking releases',
        );

      await tester.pumpWidget(_wrapWithHarness(provider));
      await tester.pumpAndSettle();

      expect(find.text('Update check failed'), findsOneWidget);
      expect(
        find.text('Network timeout while checking releases'),
        findsOneWidget,
      );
      expect(find.text('Try Again'), findsOneWidget);

      await tester.tap(find.text('Try Again'));
      await tester.pump();
      expect(provider.checkForUpdatesCalls, 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'adapts cleanly on narrow viewport, large text scale, and reduced motion without overflow',
        (tester) async {
      tester.view.physicalSize = const Size(340, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final provider = _FakeUpdateProvider()
        ..configure(
          status: UpdateStatus.updateAvailable,
          updateInfo: _sampleInfo(),
        );

      await tester.pumpWidget(
        _wrapWithHarness(
          provider,
          viewportSize: const Size(340, 800),
          textScaleFactor: 1.5,
          disableAnimations: true,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Zeta'), findsOneWidget);
      expect(find.text('Update to v1.9.0 (24.0 MB)'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'list items trigger redownload once and toggle auto-check cleanly',
        (tester) async {
      final toasts = <String>[];
      final provider = _FakeUpdateProvider()
        ..configure(
          status: UpdateStatus.idle,
          updateInfo: _sampleInfo(),
        );

      await tester.pumpWidget(
        _wrapWithHarness(provider, onToast: toasts.add),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Reinstall Latest'));
      await tester.pump();
      expect(provider.redownloadCalls, 1);

      await tester.tap(find.text('Check Automatically'));
      await tester.pump();
      expect(provider.autoCheck, isFalse);
      expect(toasts.last, 'Automatic update checks disabled');

      await tester.tap(find.byType(M3ESwitch));
      await tester.pump();
      expect(provider.autoCheck, isTrue);
      expect(toasts.last, 'Automatic update checks enabled');
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'centers footer dock actions and hides duplicate Reinstall Latest when update is available or downloaded',
        (tester) async {
      final provider = _FakeUpdateProvider()
        ..configure(
          status: UpdateStatus.idle,
          updateInfo: _sampleInfo(),
        );

      await tester.pumpWidget(_wrapWithHarness(provider));
      await tester.pumpAndSettle();

      final dockRect = tester.getRect(find.byType(M3ECard).at(1));
      final buttonRect = tester.getRect(find.text('Check for Updates'));
      expect(
        (buttonRect.center.dx - dockRect.center.dx).abs(),
        lessThan(24.0),
      );
      expect(find.text('Reinstall Latest'), findsOneWidget);

      provider.configure(
        status: UpdateStatus.updateAvailable,
        updateInfo: _sampleInfo(),
      );
      await tester.pumpAndSettle();
      expect(find.text('Reinstall Latest'), findsNothing);

      provider.configure(
        status: UpdateStatus.downloaded,
        updateInfo: _sampleInfo(),
        downloadedFilePath: '/tmp/zeta-v1.9.0.apk',
      );
      await tester.pumpAndSettle();
      expect(find.text('Reinstall Latest'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('surfaces installer error message in downloaded state',
        (tester) async {
      final provider = _FakeUpdateProvider()
        ..configure(
          status: UpdateStatus.downloaded,
          updateInfo: _sampleInfo(),
          downloadedFilePath: '/tmp/zeta-v1.9.0.apk',
          errorMessage: 'Failed to launch installer: Permission denied',
        );

      await tester.pumpWidget(_wrapWithHarness(provider));
      await tester.pumpAndSettle();

      expect(
        find.text('Failed to launch installer: Permission denied'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  });
}
