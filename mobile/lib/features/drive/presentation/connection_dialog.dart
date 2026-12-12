import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:sim_racing_controller/features/drive/presentation/drive_theme.dart';
import 'package:sim_racing_controller/features/drive/presentation/qr_scanner_page.dart';

final class ConnectionSettings {
  const ConnectionSettings({required this.host, required this.sessionId});

  final String host;
  final int sessionId;
}

/// Parses an ApexLink pairing payload. Supported formats:
/// - JSON: `{"app":"ApexLink","v":1,"host":"192.168.1.20","session":123456}`
/// - Deep link: `apexlink://connect?host=192.168.1.20&session=123456`
/// - Pipe: `192.168.1.20|123456`
///
/// Returns null for anything else (including foreign QR codes).
ConnectionSettings? parseApexLinkPairingPayload(String rawValue) {
  final text = rawValue.trim();
  if (text.isEmpty) return null;

  String? host;
  int? sessionId;

  try {
    final decoded = jsonDecode(text);
    if (decoded is Map<String, dynamic>) {
      final app = decoded['app'];
      if (app is String && app != 'ApexLink') return null;
      final decodedHost = decoded['host'];
      if (decodedHost is String) host = decodedHost;
      final decodedSession = decoded['session'];
      if (decodedSession is num) {
        sessionId = decodedSession.toInt();
      } else if (decodedSession is String) {
        sessionId = int.tryParse(decodedSession.trim());
      }
    }
  } on FormatException {
    // Not JSON; fall through to the other formats.
  }

  if (host == null || sessionId == null) {
    final uri = Uri.tryParse(text);
    if (uri != null && uri.scheme == 'apexlink') {
      host ??= uri.queryParameters['host'];
      sessionId ??= int.tryParse(uri.queryParameters['session'] ?? '');
    }
  }

  if (host == null || sessionId == null) {
    final parts = text.split('|');
    if (parts.length == 2) {
      host = parts[0].trim();
      sessionId = int.tryParse(parts[1].trim());
    }
  }

  if (host == null || sessionId == null) return null;
  final address = InternetAddress.tryParse(host.trim());
  if (address == null || address.type != InternetAddressType.IPv4) return null;
  if (sessionId < 1 || sessionId > 0xFFFFFFFF) return null;

  return ConnectionSettings(host: host.trim(), sessionId: sessionId);
}

Future<ConnectionSettings?> showConnectionDialog(
  BuildContext context, {
  String initialHost = '127.0.0.1',
  int initialSessionId = 42,
}) {
  return showMotorsportDialog<ConnectionSettings>(
    context: context,
    builder: (context) => _ConnectionDialog(
      initialHost: initialHost,
      initialSessionId: initialSessionId,
    ),
  );
}

final class _ConnectionDialog extends StatefulWidget {
  const _ConnectionDialog({
    required this.initialHost,
    required this.initialSessionId,
  });

  final String initialHost;
  final int initialSessionId;

  @override
  State<_ConnectionDialog> createState() => _ConnectionDialogState();
}

class _ConnectionDialogState extends State<_ConnectionDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _host = TextEditingController(
    text: widget.initialHost,
  );
  late final TextEditingController _session = TextEditingController(
    text: widget.initialSessionId.toString(),
  );

  @override
  void dispose() {
    _host.dispose();
    _session.dispose();
    super.dispose();
  }

  void _connect() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    Navigator.of(context).pop(
      ConnectionSettings(
        host: _host.text.trim(),
        sessionId: int.parse(_session.text.trim()),
      ),
    );
  }

  Future<void> _scanQr() async {
    final raw = await Navigator.of(context).push<String>(
      buildFluidPageRoute<String>(
        context,
        builder: (_) => const QrScannerPage(),
      ),
    );
    if (raw == null || !mounted) return;
    final parsed = parseApexLinkPairingPayload(raw);
    if (parsed == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('That QR code is not an ApexLink pairing code.'),
        ),
      );
      return;
    }
    Navigator.of(context).pop(parsed);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: DrivePalette.pitSlate,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: DrivePalette.gunmetal),
      ),
      title: const Text('CONNECT TO LAPTOP'),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const Text(
              'Private trusted LAN only. Start the bridge with the same session ID.',
            ),
            const SizedBox(height: 16),
            TextFormField(
              key: const ValueKey<String>('host-field'),
              controller: _host,
              decoration: const InputDecoration(
                labelText: 'Laptop IPv4 address',
                hintText: '192.168.1.50',
              ),
              keyboardType: TextInputType.number,
              validator: (value) {
                final address = InternetAddress.tryParse(value?.trim() ?? '');
                if (address == null ||
                    address.type != InternetAddressType.IPv4) {
                  return 'Enter a valid laptop IPv4 address.';
                }
                return null;
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              key: const ValueKey<String>('session-field'),
              controller: _session,
              decoration: const InputDecoration(labelText: 'Session ID'),
              keyboardType: TextInputType.number,
              validator: (value) {
                final session = int.tryParse(value?.trim() ?? '');
                if (session == null || session < 1 || session > 0xFFFFFFFF) {
                  return 'Enter a session from 1 to 4294967295.';
                }
                return null;
              },
            ),
            const SizedBox(height: 8),
            const Text(
              'Control 20128 · FH6 input 20127 · Dashboard 20129',
              style: TextStyle(color: DrivePalette.slateMuted, fontSize: 12),
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                key: const ValueKey<String>('scan-qr-button'),
                onPressed: _scanQr,
                style: OutlinedButton.styleFrom(
                  foregroundColor: DrivePalette.pitWhite,
                  backgroundColor: DrivePalette.pitElevated,
                  side: const BorderSide(color: DrivePalette.gunmetal),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                icon: const Icon(Icons.qr_code_scanner),
                label: const Text('SCAN QR CODE'),
              ),
            ),
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('CANCEL'),
        ),
        FilledButton(onPressed: _connect, child: const Text('CONNECT')),
      ],
    );
  }
}
