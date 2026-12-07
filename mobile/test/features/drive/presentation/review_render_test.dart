import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sim_racing_controller/features/drive/data/drive_settings.dart';
import 'package:sim_racing_controller/features/drive/domain/dashboard_telemetry.dart';
import 'package:sim_racing_controller/features/drive/domain/deck_config.dart';
import 'package:sim_racing_controller/features/drive/presentation/deck_sheet.dart';
import 'package:sim_racing_controller/features/drive/domain/steering_mode.dart';
import 'package:sim_racing_controller/features/drive/presentation/drive_screen.dart';
import 'package:sim_racing_controller/features/drive/presentation/drive_theme.dart';

const bool _captureReview = bool.fromEnvironment('CAPTURE_REVIEW');
bool _fontsLoaded = false;

Future<void> _loadSdkFontsIfCapturing() async {
  if (!_captureReview || _fontsLoaded) return;
  _fontsLoaded = true;
  const fontsDir =
      r'C:\Users\Asus\dev\flutter\bin\cache\artifacts\material_fonts';
  if (!Directory(fontsDir).existsSync()) return;

  final roboto = FontLoader('Roboto');
  for (final name in <String>[
    'roboto-regular.ttf',
    'roboto-medium.ttf',
    'roboto-bold.ttf',
    'roboto-black.ttf',
  ]) {
    final file = File('$fontsDir/$name');
    if (file.existsSync()) {
      final bytes = await file.readAsBytes();
      roboto.addFont(Future<ByteData>.value(ByteData.sublistView(bytes)));
    }
  }
  await roboto.load();

  // Bundle fonts from pubspec assets (Space Grotesk / Ubuntu / Space Mono).
  Future<void> loadFamily(String family, List<String> files) async {
    final loader = FontLoader(family);
    for (final path in files) {
      final file = File(path);
      if (file.existsSync()) {
        final bytes = await file.readAsBytes();
        loader.addFont(Future<ByteData>.value(ByteData.sublistView(bytes)));
      }
    }
    await loader.load();
  }

  await loadFamily('Space Grotesk', <String>['assets/fonts/SpaceGrotesk.ttf']);
  await loadFamily('Ubuntu', <String>[
    'assets/fonts/Ubuntu-Regular.ttf',
    'assets/fonts/Ubuntu-Medium.ttf',
  ]);
  await loadFamily('Space Mono', <String>[
    'assets/fonts/SpaceMono-Regular.ttf',
    'assets/fonts/SpaceMono-Bold.ttf',
  ]);

  final iconsFile = File('$fontsDir/materialicons-regular.otf');
  if (iconsFile.existsSync()) {
    final icons = FontLoader('MaterialIcons');
    final bytes = await iconsFile.readAsBytes();
    icons.addFont(Future<ByteData>.value(ByteData.sublistView(bytes)));
    await icons.load();
  }
}

Future<void> _renderReviewShot(
  WidgetTester tester,
  String filename, {
  required Size size,
  required Widget child,
  bool settle = true,
}) async {
  await tester.runAsync(_loadSdkFontsIfCapturing);
  final boundaryKey = GlobalKey();
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));

  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        fontFamily: 'Roboto',
        scaffoldBackgroundColor: DrivePalette.asphalt,
        colorScheme: ColorScheme.fromSeed(
          seedColor: DrivePalette.throttleGreen,
          brightness: Brightness.dark,
        ),
      ),
      home: RepaintBoundary(key: boundaryKey, child: child),
    ),
  );
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    // Looping animations (e.g. the pairing laser) never settle; pump a
    // few frames instead.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
  }
  expect(tester.takeException(), isNull);

  if (!_captureReview) return;

  await tester.runAsync(() async {
    final boundary =
        boundaryKey.currentContext!.findRenderObject()!
            as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: 2.0);
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    if (byteData == null) return;
    final outDir = Directory('../.impeccable/review');
    await outDir.create(recursive: true);
    await File('${outDir.path}/$filename')
        .writeAsBytes(byteData.buffer.asUint8List());
  });
}

void main() {
  testWidgets('renders AMOLED Motorsport scan-to-pair launch screen', (
    tester,
  ) async {
    await _renderReviewShot(
      tester,
      'mobile-pairing-scan.png',
      size: const Size(390, 844),
      child: DriveScreen(
        telemetry: DashboardTelemetry.unavailable(),
        startWithPairing: true,
      ),
      settle: false,
    );
  });

  testWidgets('renders AMOLED Motorsport control deck editor screen', (
    tester,
  ) async {
    await _renderReviewShot(
      tester,
      'mobile-control-deck.png',
      size: const Size(844, 390),
      child: ControlDeckPage(
        currentSlots: DeckPreset.horizonRace.slots,
        onPadButtonsChanged: (_) {},
        canEdit: true,
      ),
    );
  });

  testWidgets(
    'renders AMOLED Motorsport phone landscape view without overflow',
    (tester) async {
      await _renderReviewShot(
        tester,
        'mobile-phone-landscape.png',
        size: const Size(844, 390),
        child: DriveScreen(
          telemetry: DashboardTelemetry.demo(),
          initialMode: SteeringMode.gyro,
          batteryPercent: 84,
        ),
      );
    },
  );

  testWidgets(
    'renders AMOLED Motorsport swapped touch-wheel view without overflow',
    (tester) async {
      final store = MemoryDriveSettingsStore(
        DriveSettings(swapSides: true, steeringMode: SteeringMode.wheel),
      );
      await _renderReviewShot(
        tester,
        'mobile-swapped-wheel.png',
        size: const Size(844, 390),
        child: DriveScreen(
          telemetry: DashboardTelemetry(
            rpm: 7250,
            maxRpm: 8000,
            gear: '5',
            speedKph: 214,
            isLive: true,
            isDemo: false,
            slip: true,
            miniMap: const MiniMapState(
              kind: MiniMapKind.trail,
              points: <Offset>[
                Offset(0.12, 0.82),
                Offset(0.28, 0.62),
                Offset(0.45, 0.66),
                Offset(0.62, 0.36),
                Offset(0.84, 0.22),
              ],
              visible: true,
              isDemo: false,
            ),
          ),
          settingsStore: store,
          batteryPercent: 84,
        ),
      );
    },
  );

  testWidgets(
    'renders AMOLED Motorsport compact and tablet landscape views cleanly',
    (tester) async {
      await _renderReviewShot(
        tester,
        'mobile-compact-568x320.png',
        size: const Size(568, 320),
        child: DriveScreen(
          telemetry: DashboardTelemetry.unavailable(),
          initialMode: SteeringMode.buttons,
        ),
      );

      await _renderReviewShot(
        tester,
        'mobile-tablet-1024x768.png',
        size: const Size(1024, 768),
        child: DriveScreen(
          telemetry: DashboardTelemetry.demo(),
          initialMode: SteeringMode.wheel,
        ),
      );
    },
  );
}
