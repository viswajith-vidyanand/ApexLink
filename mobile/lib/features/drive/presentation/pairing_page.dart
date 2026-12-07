import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:sim_racing_controller/features/drive/presentation/connection_dialog.dart';
import 'package:sim_racing_controller/features/drive/presentation/drive_theme.dart';
import 'package:sim_racing_controller/features/drive/presentation/qr_scanner_page.dart';

/// Launch screen shown before the controller: scan the bridge's pairing
/// QR code (auto-connects on a valid ApexLink code) or enter the laptop
/// IPv4 + session manually. On a successful connection the caller swaps
/// this page for the driving deck.
final class PairingPage extends StatefulWidget {
  const PairingPage({
    required this.initialHost,
    required this.initialSessionId,
    required this.onConnect,
    this.allowSkip = false,
    this.onSkip,
    super.key,
  });

  final String initialHost;
  final int initialSessionId;
  final bool allowSkip;
  final VoidCallback? onSkip;

  /// Returns true when the connection opened; the caller then hides this
  /// page. Returning false keeps the user here with an error hint.
  final Future<bool> Function(ConnectionSettings settings) onConnect;

  @override
  State<PairingPage> createState() => _PairingPageState();
}

class _PairingPageState extends State<PairingPage> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _host = TextEditingController(
    text: widget.initialHost,
  );
  late final TextEditingController _session = TextEditingController(
    text: widget.initialSessionId.toString(),
  );
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _host.dispose();
    _session.dispose();
    super.dispose();
  }

  Future<void> _submit(ConnectionSettings settings) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final ok = await widget.onConnect(settings);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = ok
          ? null
          : 'Could not connect. Start ApexLink Bridge on the PC, keep both '
                'devices on the same private Wi-Fi, then try again.';
    });
  }

  void _connectManual() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    _submit(
      ConnectionSettings(
        host: _host.text.trim(),
        sessionId: int.parse(_session.text.trim()),
      ),
    );
  }

  Future<void> _scanQr() async {
    if (_busy) return;
    final raw = await Navigator.of(context).push<String>(
      MaterialPageRoute<String>(builder: (_) => const QrScannerPage()),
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
    _submit(parsed);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: DrivePalette.surface,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(12),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: DrivePalette.pitSlate,
                  border: Border.all(color: DrivePalette.gunmetal),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Form(
                  key: _formKey,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          Container(
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(
                              color: DrivePalette.pitElevated,
                              border: Border.all(color: DrivePalette.gunmetal),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Icon(
                              Icons.qr_code_scanner,
                              color: DrivePalette.throttleGreen,
                              size: 22,
                            ),
                          ),
                          const SizedBox(width: 12),
                          const Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  'ApexLink',
                                  style: TextStyle(
                                    color: DrivePalette.pitWhite,
                                    fontSize: 18,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: 0.4,
                                  ),
                                ),
                                Text(
                                  'Your phone. Your wheel.',
                                  style: TextStyle(
                                    color: DrivePalette.slateMuted,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      const Text(
                        'SCAN TO PAIR',
                        style: TextStyle(
                          color: DrivePalette.pitWhite,
                          fontSize: 19,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 1,
                        ),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'Start ApexLink Bridge on your PC, then scan its '
                        'pairing QR code.',
                        style: TextStyle(
                          color: DrivePalette.slateMuted,
                          fontSize: 12.5,
                          height: 1.3,
                        ),
                      ),
                      const SizedBox(height: 10),
                      _PairingButton(
                        key: const ValueKey<String>('scan-qr-button'),
                        label: 'SCAN QR CODE',
                        icon: Icons.qr_code_scanner,
                        onTap: _busy ? null : _scanQr,
                      ),
                      const SizedBox(height: 12),
                      const Row(
                        children: <Widget>[
                          Expanded(child: Divider()),
                          Padding(
                            padding: EdgeInsets.symmetric(horizontal: 10),
                            child: Text(
                              'OR ENTER MANUALLY',
                              style: TextStyle(
                                color: DrivePalette.slateMuted,
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 1,
                              ),
                            ),
                          ),
                          Expanded(child: Divider()),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Expanded(
                            flex: 2,
                            child: TextFormField(
                              key: const ValueKey<String>('host-field'),
                              controller: _host,
                              decoration: const InputDecoration(
                                labelText: 'Laptop IPv4 address',
                                hintText: '192.168.1.50',
                              ),
                              keyboardType: TextInputType.number,
                              validator: (value) {
                                final address = InternetAddress.tryParse(
                                  value?.trim() ?? '',
                                );
                                if (address == null ||
                                    address.type != InternetAddressType.IPv4) {
                                  return 'Enter a valid laptop IPv4 address.';
                                }
                                return null;
                              },
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextFormField(
                              key: const ValueKey<String>('session-field'),
                              controller: _session,
                              decoration: const InputDecoration(
                                labelText: 'Session ID',
                              ),
                              keyboardType: TextInputType.number,
                              validator: (value) {
                                final session = int.tryParse(
                                  value?.trim() ?? '',
                                );
                                if (session == null ||
                                    session < 1 ||
                                    session > 0xFFFFFFFF) {
                                  return 'Enter a session from 1 to 4294967295.';
                                }
                                return null;
                              },
                            ),
                          ),
                        ],
                      ),
                      if (_error != null) ...<Widget>[
                        const SizedBox(height: 12),
                        Text(
                          _error!,
                          style: const TextStyle(
                            color: DrivePalette.brakeRedBright,
                            fontSize: 12,
                            height: 1.35,
                          ),
                        ),
                      ],
                      const SizedBox(height: 12),
                      _PairingButton(
                        label: 'CONNECT',
                        busy: _busy,
                        onTap: _busy ? null : _connectManual,
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Private trusted LAN only · Control 20128 · '
                        'Dashboard 20129',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: DrivePalette.slateMuted,
                          fontSize: 11,
                        ),
                      ),
                      if (widget.allowSkip && widget.onSkip != null)
                        TextButton(
                          onPressed: _busy ? null : widget.onSkip,
                          child: const Text('CONTINUE OFFLINE'),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Solid throttle-green pairing action button (custom-drawn so it renders
/// identically under any Material theme).
final class _PairingButton extends StatelessWidget {
  const _PairingButton({
    required this.label,
    required this.onTap,
    this.icon,
    this.busy = false,
    super.key,
  });

  final String label;
  final VoidCallback? onTap;
  final IconData? icon;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: DriveMotion.duration(context, 90),
          curve: DriveMotion.easeOut,
          height: 48,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: enabled
                ? DrivePalette.throttleGreen
                : DrivePalette.surfaceHigh,
            borderRadius: BorderRadius.circular(12),
          ),
          child: busy
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.4,
                    color: DrivePalette.onThrottle,
                  ),
                )
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    if (icon != null) ...<Widget>[
                      Icon(icon, size: 20, color: DrivePalette.onThrottle),
                      const SizedBox(width: 8),
                    ],
                    Text(
                      label,
                      maxLines: 1,
                      style: TextStyle(
                        color: enabled
                            ? DrivePalette.onThrottle
                            : DrivePalette.slateMuted,
                        fontSize: 14,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.8,
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}
