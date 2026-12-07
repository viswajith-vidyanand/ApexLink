import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:sim_racing_controller/features/drive/presentation/drive_theme.dart';

/// Full-screen camera page that returns the first decoded QR payload.
/// Parsing/validation lives in the connection dialog so this page stays a
/// thin camera shell.
final class QrScannerPage extends StatefulWidget {
  const QrScannerPage({super.key});

  @override
  State<QrScannerPage> createState() => _QrScannerPageState();
}

class _QrScannerPageState extends State<QrScannerPage> {
  bool _handled = false;

  void _onDetect(BarcodeCapture capture) {
    if (_handled) return;
    for (final barcode in capture.barcodes) {
      final raw = barcode.rawValue;
      if (raw == null || raw.trim().isEmpty) continue;
      _handled = true;
      Navigator.of(context).pop(raw);
      return;
    }
  }

  @override
  Widget build(BuildContext context) {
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
                child: Container(
                  width: 230,
                  height: 230,
                  decoration: BoxDecoration(
                    border: Border.all(
                      color: DrivePalette.throttleGreen,
                      width: 2,
                    ),
                    borderRadius: BorderRadius.circular(24),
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
            top: 12,
            left: 12,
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
