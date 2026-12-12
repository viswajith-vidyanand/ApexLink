import 'dart:async';

import 'package:flutter/services.dart' as services;
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:sim_racing_controller/features/drive/presentation/drive_theme.dart';

/// Full-screen camera page that returns the first decoded QR payload.
/// Parsing/validation lives in the connection dialog so this page stays a
/// thin camera shell. The frame mirrors the connect-hub viewfinder: red
/// corner brackets with a sweeping laser; on detection the brackets flash
/// green with a haptic tick before the page pops.
final class QrScannerPage extends StatefulWidget {
  const QrScannerPage({super.key});

  @override
  State<QrScannerPage> createState() => _QrScannerPageState();
}

class _QrScannerPageState extends State<QrScannerPage>
    with SingleTickerProviderStateMixin {
  bool _handled = false;
  bool _detected = false;
  Timer? _popTimer;

  // Mock scan-sweep: 2.4s full cycle ease-in-out (1.2s each way, reversed).
  late final AnimationController _laser = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
    animationBehavior: AnimationBehavior.preserve,
  );

  @override
  void initState() {
    super.initState();
    _laser.repeat(reverse: true);
  }

  @override
  void dispose() {
    _popTimer?.cancel();
    _laser.dispose();
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) {
    if (_handled) return;
    for (final barcode in capture.barcodes) {
      final raw = barcode.rawValue;
      if (raw == null || raw.trim().isEmpty) continue;
      _handled = true;
      setState(() => _detected = true);
      _laser.stop();
      try {
        services.HapticFeedback.lightImpact();
      } on Object {
        // Haptics are best-effort on unsupported devices.
      }
      _popTimer = Timer(DriveMotion.duration(context, 150), () {
        if (mounted) Navigator.of(context).pop(raw);
      });
      return;
    }
  }

  Widget _corner({
    required bool top,
    required bool left,
    required Color color,
  }) {
    return Container(
      width: 20,
      height: 20,
      decoration: BoxDecoration(
        border: Border(
          top: top ? BorderSide(color: color, width: 3) : BorderSide.none,
          bottom: !top ? BorderSide(color: color, width: 3) : BorderSide.none,
          left: left ? BorderSide(color: color, width: 3) : BorderSide.none,
          right: !left ? BorderSide(color: color, width: 3) : BorderSide.none,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final reduced = DriveMotion.reducedMotion(context);
    final bracketColor = _detected
        ? DrivePalette.throttleBright
        : DrivePalette.brakeRedBright;
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: <Widget>[
          MobileScanner(
            onDetect: _onDetect,
            errorBuilder: (context, error) => _ScannerError(error: error),
          ),
          Positioned.fill(
            child: IgnorePointer(
              child: Center(
                child: SizedBox(
                  width: 230,
                  height: 230,
                  child: Stack(
                    children: <Widget>[
                      Positioned(
                        top: 0,
                        left: 0,
                        child: _corner(
                          top: true,
                          left: true,
                          color: bracketColor,
                        ),
                      ),
                      Positioned(
                        top: 0,
                        right: 0,
                        child: _corner(
                          top: true,
                          left: false,
                          color: bracketColor,
                        ),
                      ),
                      Positioned(
                        bottom: 0,
                        left: 0,
                        child: _corner(
                          top: false,
                          left: true,
                          color: bracketColor,
                        ),
                      ),
                      Positioned(
                        bottom: 0,
                        right: 0,
                        child: _corner(
                          top: false,
                          left: false,
                          color: bracketColor,
                        ),
                      ),
                      if (!reduced && !_detected)
                        AnimatedBuilder(
                          animation: _laser,
                          builder: (context, _) {
                            final t = Curves.easeInOut.transform(_laser.value);
                            return Positioned(
                              left: 12,
                              right: 12,
                              top: 10 + t * 208,
                              child: Container(
                                height: 2,
                                decoration: const BoxDecoration(
                                  gradient: LinearGradient(
                                    colors: <Color>[
                                      Color(0x00000000),
                                      DrivePalette.brakeRedBright,
                                      Color(0x00000000),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      if (_detected)
                        const Center(
                          child: Icon(
                            Icons.check_circle,
                            size: 44,
                            color: DrivePalette.throttleBright,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            left: 12,
            bottom: 28,
            right: 12,
            child: const Text(
              'Point at the QR code on your PC',
              textAlign: TextAlign.center,
              style: TextStyle(color: DrivePalette.pitWhite, fontSize: 14),
            ),
          ),
          Positioned(
            top: 0,
            left: 0,
            child: SafeArea(
              child: IconButton(
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close, color: DrivePalette.pitWhite),
                tooltip: 'Close scanner',
              ),
            ),
          ),
        ],
      ),
    );
  }
}

final class _ScannerError extends StatelessWidget {
  const _ScannerError({required this.error});

  final MobileScannerException error;

  @override
  Widget build(BuildContext context) {
    final permissionDenied =
        error.errorCode == MobileScannerErrorCode.permissionDenied;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const Icon(
              Icons.no_photography_outlined,
              color: DrivePalette.cautionAmber,
              size: 44,
            ),
            const SizedBox(height: 16),
            Text(
              permissionDenied
                  ? 'Camera permission denied. Allow camera access in system settings, or close this and type the address manually.'
                  : 'Camera unavailable on this device. Close this and type the address manually.',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: DrivePalette.pitWhite,
                fontSize: 14,
              ),
            ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('CLOSE'),
            ),
          ],
        ),
      ),
    );
  }
}
