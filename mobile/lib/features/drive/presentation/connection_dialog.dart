import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:sim_racing_controller/features/drive/presentation/drive_theme.dart';

final class ConnectionSettings {
  const ConnectionSettings({required this.host, required this.sessionId});

  final String host;
  final int sessionId;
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

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: DrivePalette.pitSlate,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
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
                if (address == null || address.type != InternetAddressType.IPv4) {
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
              style: TextStyle(fontSize: 12),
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
