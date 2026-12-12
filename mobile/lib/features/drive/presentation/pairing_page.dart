import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/services.dart' as services;
import 'package:material_ui/material_ui.dart';
import 'package:sim_racing_controller/features/drive/data/lan_discovery.dart';
import 'package:sim_racing_controller/features/drive/data/update_checker.dart';
import 'package:sim_racing_controller/features/drive/presentation/connection_dialog.dart';
import 'package:sim_racing_controller/features/drive/presentation/drive_theme.dart';
import 'package:sim_racing_controller/features/drive/presentation/qr_scanner_page.dart';
import 'package:sim_racing_controller/features/drive/presentation/widgets/motion_widgets.dart';

/// Launch screen shown before the controller, built 1:1 from the Stitch
/// connect-hub design: brand header, hero status banner, and
/// Scan QR / LAN Scan / Manual IP tabs. A successful connection flips
/// the banner to its connected state, then calls [onEnter].
final class PairingPage extends StatefulWidget {
  const PairingPage({
    required this.initialHost,
    required this.initialSessionId,
    required this.onConnect,
    this.allowSkip = false,
    this.onSkip,
    this.onEnter,
    this.onOpenSettings,
    this.onCheckUpdates,
    this.profileHint = '',
    this.checkVpnActive,
    this.onOpenVpnSettings,
    super.key,
  });

  final String initialHost;
  final int initialSessionId;
  final bool allowSkip;
  final VoidCallback? onSkip;
  final VoidCallback? onEnter;
  final VoidCallback? onOpenSettings;
  final VoidCallback? onCheckUpdates;
  final String profileHint;
  final Future<bool> Function()? checkVpnActive;
  final VoidCallback? onOpenVpnSettings;

  /// Attempts a connection; true keeps the banner flow moving to
  /// [onEnter], false shows the failure state.
  final Future<bool> Function(ConnectionSettings settings) onConnect;

  @override
  State<PairingPage> createState() => _PairingPageState();
}

class _PairingPageState extends State<PairingPage>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  static const services.MethodChannel _deviceChannel = services.MethodChannel(
    'com.simracing.apexlink/device',
  );
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _host = TextEditingController(
    text: widget.initialHost,
  );
  late final TextEditingController _session = TextEditingController(
    text: widget.initialSessionId.toString(),
  );
  // Mock scan-sweep: 2.4s full cycle ease-in-out (1.2s each way, reversed).
  late final AnimationController _laser = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
    animationBehavior: AnimationBehavior.preserve,
  );
  // Mock cam-breathe: 6s full cycle ease-in-out (3s each way).
  late final AnimationController _breathe = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 3000),
    animationBehavior: AnimationBehavior.preserve,
  );
  // Mock LIVE dot pulse: 2s full cycle ease-in-out (1s each way).
  late final AnimationController _liveDot = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1000),
    animationBehavior: AnimationBehavior.preserve,
  );
  Timer? _enterTimer;

  int _tab = 0;
  bool _busy = false;
  bool _scanning = false;
  bool _scanDone = false;
  String? _error;
  String? _connectedHost;
  List<DiscoveredHost> _hosts = const <DiscoveredHost>[];
  bool _connectionSuccess = false;
  bool _connectionFailure = false;
  bool _vpnActive = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _laser.repeat(reverse: true);
    _breathe.repeat(reverse: true);
    _liveDot.repeat(reverse: true);
    unawaited(_refreshVpnState());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_refreshVpnState(rescanOnClear: true));
    }
  }

  Future<void> _refreshVpnState({bool rescanOnClear = false}) async {
    var active = false;
    try {
      if (widget.checkVpnActive != null) {
        active = await widget.checkVpnActive!();
      } else {
        active = (await _deviceChannel.invokeMethod<bool>('isVpnActive')) ?? false;
      }
    } on Object {
      active = false;
    }
    if (!mounted) return;
    final wasActive = _vpnActive;
    if (active != _vpnActive) {
      setState(() => _vpnActive = active);
    }
    if (rescanOnClear && wasActive && !active && _tab == 1 && !_scanning) {
      unawaited(_scanLan());
    }
  }

  void _openVpnSettings() {
    if (widget.onOpenVpnSettings != null) {
      widget.onOpenVpnSettings!();
      return;
    }
    unawaited(
      _deviceChannel.invokeMethod<void>('openVpnSettings').catchError((Object _) {}),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Reduced motion removes the looping animations entirely (mock
    // prefers-reduced-motion block) instead of freezing them mid-value.
    if (DriveMotion.reducedMotion(context)) {
      _laser.stop();
      _laser.value = 0;
      _breathe.stop();
      _breathe.value = 0;
      _liveDot.stop();
      _liveDot.value = 0;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _laser.dispose();
    _breathe.dispose();
    _liveDot.dispose();
    _enterTimer?.cancel();
    _host.dispose();
    _session.dispose();
    super.dispose();
  }

  void _syncLaser() {
    final reduced = DriveMotion.reducedMotion(context);
    final active = _tab == 0 && !_busy && _connectedHost == null && !reduced;
    if (active) {
      if (!_laser.isAnimating) _laser.repeat(reverse: true);
      if (!_breathe.isAnimating) _breathe.repeat(reverse: true);
      if (!_liveDot.isAnimating) _liveDot.repeat(reverse: true);
    } else {
      _laser.stop();
      _breathe.stop();
      _liveDot.stop();
    }
  }

  Future<void> _submit(
    ConnectionSettings settings, {
    bool quickEnter = false,
  }) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
      _connectionSuccess = false;
      _connectionFailure = false;
    });
    _syncLaser();
    final ok = await widget.onConnect(settings);
    if (!mounted) return;
    if (!ok) {
      setState(() {
        _busy = false;
        _error =
            'Could not connect. Start ApexLink Bridge on the PC, keep both '
            'devices on the same private Wi-Fi, then try again.';
        _connectionFailure = true;
      });
      _syncLaser();
      return;
    }
    setState(() {
      _busy = false;
      _connectedHost = settings.host;
      _connectionSuccess = true;
    });
    _syncLaser();
    _enterTimer?.cancel();
    _enterTimer = Timer(
      Duration(milliseconds: quickEnter ? 180 : 800),
      () {
        if (mounted) widget.onEnter?.call();
      },
    );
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
      buildFluidPageRoute<String>(
        context,
        expandFrom: const Alignment(0, 0.25),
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
    _host.text = parsed.host;
    _session.text = parsed.sessionId.toString();
    await _submit(parsed, quickEnter: true);
  }

  Future<void> _scanLan() async {
    if (_scanning) return;
    setState(() {
      _scanning = true;
      _hosts = const <DiscoveredHost>[];
    });
    final hosts = await LanDiscovery.discover();
    if (!mounted) return;
    setState(() {
      _hosts = hosts;
      _scanning = false;
      _scanDone = true;
    });
  }

  void _selectTab(int index) {
    setState(() => _tab = index);
    _syncLaser();
    if (index == 1 && !_scanning && (!_scanDone || _hosts.isEmpty)) {
      _scanLan();
    }
  }

  Future<void> _showSupport() async {
    await showMotorsportDialog<void>(
      context: context,
      builder: (_) => _SupportDialog(
        onOpenStudio: widget.onOpenSettings == null
            ? null
            : () => widget.onOpenSettings!.call(),
      ),
    );
  }

  void _onLaunch() {
    if (_busy) return;
    if (_connectedHost != null) {
      _enterTimer?.cancel();
      widget.onEnter?.call();
      return;
    }
    _selectTab(0);
    _scanQr();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: DrivePalette.surface,
      body: LayoutBuilder(
        builder: (context, constraints) {
          final landscapeShort = constraints.maxHeight < 500;
          final gap = landscapeShort ? 8.0 : 16.0;
          final topInset =
              !landscapeShort && MediaQuery.viewPaddingOf(context).top > 0
              ? 18.0
              : (landscapeShort ? 8.0 : 16.0);
          return SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              landscapeShort ? 12 : 16,
              topInset,
              landscapeShort ? 12 : 16,
              landscapeShort ? 8 : 16,
            ),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: Form(
                  key: _formKey,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      StaggeredEnter(index: 0, child: _header()),
                      SizedBox(height: gap),
                      StaggeredEnter(
                        index: 1,
                        child: _heroBanner(landscapeShort),
                      ),
                      if (_vpnActive) ...<Widget>[
                        SizedBox(height: gap * 0.75),
                        _vpnWarningCard(landscapeShort),
                      ],
                      SizedBox(height: gap),
                      StaggeredEnter(index: 2, child: _tabs()),
                      SizedBox(height: gap),
                      StaggeredEnter(
                        index: 3,
                        child: AnimatedSize(
                          duration: DriveMotion.duration(context, 360),
                          curve: Curves.fastOutSlowIn,
                          alignment: Alignment.topCenter,
                          child: SlidingFadeSwitcher(
                            switchKey: _tab,
                            index: _tab,
                            durationMs: 380,
                            reverseDurationMs: 320,
                            alignment: Alignment.topCenter,
                            child: switch (_tab) {
                              1 => _lanPanel(),
                              2 => _manualPanel(),
                              _ => _qrPanel(landscapeShort),
                            },
                          ),
                        ),
                      ),
                      SizedBox(height: gap),
                      StaggeredEnter(index: 4, child: _footer(landscapeShort)),
                      if (widget.onCheckUpdates != null)
                        StaggeredEnter(
                          index: 5,
                          child: TextButton(
                            onPressed: _busy ? null : widget.onCheckUpdates,
                            child: const Text('CHECK FOR UPDATES'),
                          ),
                        ),
                      if (widget.allowSkip && widget.onSkip != null)
                        StaggeredEnter(
                          index: 6,
                          child: TextButton(
                            onPressed: _busy ? null : widget.onSkip,
                            child: const Text('CONTINUE OFFLINE'),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _header() {
    return Row(
      children: <Widget>[
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: DrivePalette.brakeRedBright,
            borderRadius: BorderRadius.circular(12),
          ),
          child: const Icon(
            Icons.sports_motorsports,
            color: Color(0xFF2B0004),
            size: 18,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                'ApexLink',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: DrivePalette.pitWhite,
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                appBuildLabel.isEmpty
                    ? 'VIRTUAL WHEEL · V$currentAppVersion'
                    : 'VIRTUAL WHEEL · V$currentAppVersion · $appBuildLabel',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: DrivePalette.slateMuted,
                  fontSize: 9,
                  fontWeight: FontWeight.w700,
                  fontFamily: 'Space Mono',
                  letterSpacing: 0.8,
                ),
              ),
            ],
          ),
        ),
        PressScale(
          child: IconButton(
            key: const ValueKey<String>('support-button'),
            onPressed: _showSupport,
            tooltip: 'Support & Logs',
            icon: const Icon(Icons.help_outline, size: 18),
            style: IconButton.styleFrom(
              foregroundColor: DrivePalette.pitWhite,
              backgroundColor: DrivePalette.pitElevated,
              side: const BorderSide(color: DrivePalette.gunmetal),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              minimumSize: const Size(40, 40),
              padding: EdgeInsets.zero,
            ),
          ),
        ),
      ],
    );
  }

  Widget _heroBanner(bool landscapeShort) {
    final failed = _error != null;
    final connected = _connectedHost != null;
    final (badgeText, badgeBg, badgeBorder, badgeInk) = connected
        ? (
            'Connected',
            DrivePalette.throttleContainer,
            DrivePalette.throttleGreen,
            DrivePalette.onThrottleContainer,
          )
        : failed
        ? (
            'Connection Failed',
            DrivePalette.brakeContainer,
            DrivePalette.brakeRedBright,
            DrivePalette.onBrakeContainer,
          )
        : (
            _busy ? 'Connecting…' : 'Awaiting PC',
            DrivePalette.amberContainer,
            DrivePalette.accentAmber,
            DrivePalette.onAmberContainer,
          );
    final title = connected
        ? _connectedHost!
        : _busy
        ? 'Connecting…'
        : failed
        ? 'Link failed'
        : 'Link your PC';
    final sub = connected
        ? 'ApexLink Bridge synced. Opening controller…'
        : _busy
        ? 'Talking to the bridge on your LAN…'
        : _error ?? 'Scan the Windows QR or pick a LAN host.';
    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: 4,
        vertical: landscapeShort ? 2 : 6,
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                AnimatedContainer(
                  duration: DriveMotion.duration(context, 200),
                  curve: DriveMotion.easeOut,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: badgeBg,
                    border: Border.all(color: badgeBorder),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: AnimatedDefaultTextStyle(
                    duration: DriveMotion.duration(context, 200),
                    curve: DriveMotion.easeOut,
                    style: TextStyle(
                      color: badgeInk,
                      fontSize: 9,
                      fontWeight: FontWeight.w700,
                      fontFamily: 'Space Mono',
                      letterSpacing: 0.8,
                    ),
                    child: Text(badgeText.toUpperCase(), maxLines: 1),
                  ),
                ),
                const SizedBox(height: 8),
                AnimatedSwitcher(
                  duration: DriveMotion.duration(context, 300),
                  switchInCurve: DriveMotion.springOut,
                  switchOutCurve: DriveMotion.easeOut,
                  transitionBuilder: (child, animation) {
                    return ScaleTransition(
                      scale: animation,
                      child: FadeTransition(opacity: animation, child: child),
                    );
                  },
                  child: Text(
                    title,
                    key: ValueKey<String>(title),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: DrivePalette.pitWhite,
                      fontSize: landscapeShort ? 18 : 22,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.3,
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                AnimatedSwitcher(
                  duration: DriveMotion.duration(context, 250),
                  switchInCurve: DriveMotion.easeOut,
                  switchOutCurve: DriveMotion.easeOut,
                  transitionBuilder: (child, animation) {
                    return SlideTransition(
                      position: Tween<Offset>(
                        begin: const Offset(0, 0.1),
                        end: Offset.zero,
                      ).animate(animation),
                      child: FadeTransition(opacity: animation, child: child),
                    );
                  },
                  child: Text(
                    sub,
                    key: ValueKey<String>(sub),
                    maxLines: landscapeShort ? 1 : 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: DrivePalette.slateMuted,
                      fontSize: 12,
                      height: 1.35,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Stack(
            alignment: Alignment.center,
            children: <Widget>[
              AnimatedContainer(
                duration: DriveMotion.duration(context, 300),
                curve: DriveMotion.springOut,
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: connected
                      ? DrivePalette.throttleContainer
                      : _busy
                          ? DrivePalette.amberContainer
                          : DrivePalette.pitSlate,
                  border: Border.all(
                    color: connected
                        ? DrivePalette.throttleGreen
                        : _busy
                            ? DrivePalette.accentAmber
                            : DrivePalette.gunmetal,
                  ),
                  boxShadow: connected
                      ? <BoxShadow>[
                          BoxShadow(
                            color: DrivePalette.throttleGreen.withValues(
                              alpha: 0.35,
                            ),
                            blurRadius: 16,
                            spreadRadius: 2,
                          ),
                        ]
                      : _busy
                          ? <BoxShadow>[
                              BoxShadow(
                                color: DrivePalette.accentAmber.withValues(
                                  alpha: 0.25,
                                ),
                                blurRadius: 12,
                              ),
                            ]
                          : null,
                ),
              ),
              AnimatedSwitcher(
                duration: DriveMotion.duration(context, 300),
                switchInCurve: DriveMotion.elasticOut,
                switchOutCurve: DriveMotion.easeIn,
                transitionBuilder: (child, animation) {
                  return ScaleTransition(
                    scale: Tween<double>(begin: 0.4, end: 1.0).animate(animation),
                    child: RotationTransition(
                      turns: Tween<double>(begin: -0.125, end: 0.0).animate(animation),
                      child: child,
                    ),
                  );
                },
                child: connected
                    ? RpmLedSweep(
                        key: const ValueKey<String>('connected-icon'),
                        children: [
                          ElasticMorphIcon(
                            icon: Icons.check_circle,
                            morphKey: true,
                            color: DrivePalette.onThrottleContainer,
                            size: 22,
                          ),
                        ],
                      )
                    : _busy
                        ? ElasticMorphIcon(
                            key: const ValueKey<String>('connecting-icon'),
                            icon: Icons.sync,
                            morphKey: 'connecting',
                            color: DrivePalette.accentAmber,
                            size: 22,
                          )
                        : ElasticMorphIcon(
                            key: const ValueKey<String>('qr-icon'),
                            icon: switch (_tab) {
                              1 => Icons.radar,
                              2 => Icons.lan_outlined,
                              _ => Icons.qr_code_scanner,
                            },
                            morphKey: 'tab-$_tab',
                            color: DrivePalette.slateMuted,
                            size: 22,
                          ),
              ),
              if (_connectionSuccess)
                _SuccessPopOverlay(
                  color: DrivePalette.throttleGreen,
                  onComplete: () {
                    if (mounted) setState(() => _connectionSuccess = false);
                  },
                ),
              if (_connectionFailure)
                _FailureShakeOverlay(
                  color: DrivePalette.brakeRedBright,
                  onComplete: () {
                    if (mounted) setState(() => _connectionFailure = false);
                  },
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _vpnWarningCard(bool landscapeShort) {
    return Container(
      key: const ValueKey<String>('vpn-warning-card'),
      padding: EdgeInsets.symmetric(
        horizontal: 14,
        vertical: landscapeShort ? 8 : 12,
      ),
      decoration: BoxDecoration(
        color: DrivePalette.amberContainer,
        border: Border.all(color: DrivePalette.accentAmber),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: <Widget>[
          const Icon(
            Icons.vpn_lock,
            color: DrivePalette.accentAmber,
            size: 20,
          ),
          const SizedBox(width: 10),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  'VPN BLOCKING LOCAL WI-FI',
                  style: TextStyle(
                    color: DrivePalette.onAmberContainer,
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    fontFamily: 'Space Mono',
                    letterSpacing: 0.7,
                  ),
                ),
                SizedBox(height: 2),
                Text(
                  'Active VPN (e.g. 1.1.1.1 WARP) routes LAN packets away from your PC. Pause VPN or exclude ApexLink.',
                  style: TextStyle(
                    color: DrivePalette.pitWhite,
                    fontSize: 11.5,
                    height: 1.3,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          TextButton(
            key: const ValueKey<String>('vpn-settings-button'),
            onPressed: _openVpnSettings,
            style: TextButton.styleFrom(
              foregroundColor: DrivePalette.onAmberContainer,
              backgroundColor: DrivePalette.accentAmber.withValues(alpha: 0.2),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: const Text(
              'VPN',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                fontFamily: 'Space Mono',
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _tabs() {
    const labels = <String>['Scan QR', 'LAN Scan', 'Manual IP'];
    return SlidingPillRail(
      height: 42,
      selectedIndex: _tab,
      labels: <String>[for (final label in labels) label.toUpperCase()],
      semanticLabels: labels,
      fontSize: 11,
      trackColor: DrivePalette.pitSlate,
      onSelected: _selectTab,
    );
  }

  Widget _panel({required List<Widget> children}) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: DrivePalette.pitSlate,
        border: Border.all(color: DrivePalette.gunmetal),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );
  }

  Widget _qrPanel(bool landscapeShort) {
    final finderHeight = landscapeShort ? 118.0 : 176.0;
    return _panel(
      children: <Widget>[
        Row(
          children: <Widget>[
            const Flexible(
              fit: FlexFit.loose,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  'CAMERA VIEWFINDER',
                  maxLines: 1,
                  style: TextStyle(
                    color: DrivePalette.slateMuted,
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.8,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Flexible(
              fit: FlexFit.loose,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    AnimatedBuilder(
                      animation: _liveDot,
                      builder: (context, _) {
                        final t = Curves.easeInOut.transform(_liveDot.value);
                        return Container(
                          width: 6,
                          height: 6,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: DrivePalette.throttleBright.withValues(
                              alpha: 1.0 - 0.5 * t,
                            ),
                            boxShadow: <BoxShadow>[
                              BoxShadow(
                                color: DrivePalette.throttleBright.withValues(
                                  alpha: 0.5 * (1.0 - t),
                                ),
                                blurRadius: 6,
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                    const SizedBox(width: 6),
                    Text(
                      _busy ? 'SCANNING…' : 'LIVE CAM',
                      maxLines: 1,
                      style: const TextStyle(
                        color: DrivePalette.throttleBright,
                        fontSize: 9,
                        fontWeight: FontWeight.w700,
                        fontFamily: 'Space Mono',
                        letterSpacing: 0.8,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Container(
          height: finderHeight,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: DrivePalette.trackWell,
            border: Border.all(color: DrivePalette.gunmetal),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Stack(
            children: <Widget>[
              // Subtle simulated PC monitor QR preview matching Stitch v3
              // camera breathing effect without blocking target instructions.
              AnimatedBuilder(
                animation: _breathe,
                builder: (context, child) {
                  if (DriveMotion.reducedMotion(context)) {
                    return child!;
                  }
                  final t = Curves.easeInOut.transform(_breathe.value);
                  final scale = 1.0 + 0.03 * t;
                  return Transform.translate(
                    offset: Offset(-2.0 * t, 2.0 * t),
                    child: Transform.scale(scale: scale, child: child),
                  );
                },
                child: Center(
                  child: Opacity(
                    opacity: 0.28,
                    child: Container(
                      width: landscapeShort ? 148 : 196,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: DrivePalette.pitSlate,
                        border: Border.all(color: DrivePalette.gunmetal),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: const <Widget>[
                              Text(
                                'APEXLINK PC',
                                style: TextStyle(
                                  color: DrivePalette.pitWhite,
                                  fontSize: 7,
                                  fontFamily: 'Space Mono',
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Icon(
                                Icons.laptop_windows,
                                size: 9,
                                color: DrivePalette.slateMuted,
                              ),
                            ],
                          ),
                          SizedBox(height: landscapeShort ? 58 : 88),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              _corner(top: 12, left: 12, vertical: true, horizontal: true),
              _corner(top: 12, right: 12, vertical: true, horizontal: false),
              _corner(bottom: 12, left: 12, vertical: false, horizontal: true),
              _corner(
                bottom: 12,
                right: 12,
                vertical: false,
                horizontal: false,
              ),
              AnimatedBuilder(
                animation: _laser,
                builder: (context, _) {
                  if (DriveMotion.reducedMotion(context)) {
                    return const SizedBox.shrink();
                  }
                  final t = Curves.easeInOut.transform(_laser.value);
                  final laserTop = 8 + t * (finderHeight - 20);
                  return Positioned(
                    left: 20,
                    right: 20,
                    top: laserTop,
                    child: Container(
                      height: 2,
                      decoration: BoxDecoration(
                        color: DrivePalette.brakeRedBright.withValues(
                          alpha: 0.75 + 0.25 * t,
                        ),
                        boxShadow: <BoxShadow>[
                          BoxShadow(
                            color: DrivePalette.brakeRedBright.withValues(
                              alpha: 0.75,
                            ),
                            blurRadius: 8,
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
              const Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Icon(
                      Icons.qr_code_2,
                      size: 30,
                      color: DrivePalette.pitWhite,
                    ),
                    SizedBox(height: 6),
                    Text(
                      'Align Windows QR code',
                      style: TextStyle(
                        color: DrivePalette.pitWhite,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        fontFamily: 'Space Mono',
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        _PairingButton(
          key: const ValueKey<String>('scan-qr-button'),
          label: 'Pair via QR Code',
          secondary: true,
          onTap: _busy ? null : _scanQr,
        ),
      ],
    );
  }

  Widget _corner({
    double? top,
    double? bottom,
    double? left,
    double? right,
    required bool vertical,
    required bool horizontal,
  }) {
    return Positioned(
      top: top,
      bottom: bottom,
      left: left,
      right: right,
      child: Container(
        width: 20,
        height: 20,
        decoration: BoxDecoration(
          border: Border(
            top: vertical
                ? const BorderSide(color: DrivePalette.brakeRedBright, width: 2)
                : BorderSide.none,
            bottom: !vertical
                ? const BorderSide(color: DrivePalette.brakeRedBright, width: 2)
                : BorderSide.none,
            left: horizontal
                ? const BorderSide(color: DrivePalette.brakeRedBright, width: 2)
                : BorderSide.none,
            right: !horizontal
                ? const BorderSide(color: DrivePalette.brakeRedBright, width: 2)
                : BorderSide.none,
          ),
          borderRadius: BorderRadius.only(
            topLeft: Radius.circular(vertical && horizontal ? 6 : 0),
            topRight: Radius.circular(vertical && !horizontal ? 6 : 0),
            bottomLeft: Radius.circular(!vertical && horizontal ? 6 : 0),
            bottomRight: Radius.circular(!vertical && !horizontal ? 6 : 0),
          ),
        ),
      ),
    );
  }

  Widget _lanPanel() {
    return _panel(
      children: <Widget>[
        Row(
          children: <Widget>[
            const Text(
              'TRUSTED LAN HOSTS',
              style: TextStyle(
                color: DrivePalette.slateMuted,
                fontSize: 10,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.8,
              ),
            ),
            const Spacer(),
            AnimatedSwitcher(
              duration: DriveMotion.duration(context, 200),
              child: Text(
                _scanning
                    ? 'SCANNING…'
                    : _scanDone
                    ? '${_hosts.length} FOUND'
                    : 'NOT SCANNED',
                key: ValueKey<String>(
                  _scanning
                      ? 'scanning'
                      : _scanDone
                      ? 'found-${_hosts.length}'
                      : 'not-scanned',
                ),
                style: const TextStyle(
                  color: DrivePalette.throttleBright,
                  fontSize: 9,
                  fontWeight: FontWeight.w700,
                  fontFamily: 'Space Mono',
                  letterSpacing: 0.8,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        AnimatedSize(
          duration: DriveMotion.duration(context, 260),
          curve: DriveMotion.springOut,
          alignment: Alignment.topCenter,
          child: AnimatedSwitcher(
            duration: DriveMotion.duration(context, 240),
            switchInCurve: DriveMotion.springOut,
            switchOutCurve: DriveMotion.easeOut,
            child: _scanning
                ? Padding(
                    key: const ValueKey<String>('lan-scanning'),
                    padding: const EdgeInsets.symmetric(vertical: 18),
                    child: Center(
                      child: DriveMotion.reducedMotion(context)
                          ? const Text(
                              'Scanning LAN…',
                              style: TextStyle(
                                color: DrivePalette.slateMuted,
                                fontSize: 12,
                              ),
                            )
                          : const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.4,
                                color: DrivePalette.throttleGreen,
                              ),
                            ),
                    ),
                  )
                : _hosts.isEmpty
                ? const Padding(
                    key: ValueKey<String>('lan-empty'),
                    padding: EdgeInsets.symmetric(vertical: 10),
                    child: Text(
                      'No bridge found on this network yet.\n'
                      'Make sure ApexLink Bridge is running, then rescan.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: DrivePalette.slateMuted,
                        fontSize: 12,
                        height: 1.4,
                      ),
                    ),
                  )
                : Column(
                    key: ValueKey<String>('lan-hosts-${_hosts.length}'),
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      for (final host in _hosts) ...<Widget>[
                        _hostRow(host),
                        const SizedBox(height: 10),
                      ],
                    ],
                  ),
          ),
        ),
        _PairingButton(
          label: _scanDone ? 'Rescan' : 'Scan LAN',
          icon: Icons.radar,
          secondary: true,
          busy: _scanning,
          onTap: _scanning ? null : _scanLan,
        ),
      ],
    );
  }

  Widget _hostRow(DiscoveredHost host) {
    return Semantics(
      button: true,
      label: 'Connect to ${host.name} at ${host.host}',
      child: PressScale(
        child: PressRipple(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _busy
                ? null
                : () => _submit(
                    ConnectionSettings(host: host.host, sessionId: host.sessionId),
                  ),
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: DrivePalette.trackWell,
                border: Border.all(color: DrivePalette.gunmetal),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          host.name.toUpperCase(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: DrivePalette.pitWhite,
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          '${host.host} · ${host.latencyMs} ms',
                          style: const TextStyle(
                            color: DrivePalette.slateMuted,
                            fontSize: 11,
                            fontFamily: 'Space Mono',
                            fontFeatures: <FontFeature>[
                              FontFeature.tabularFigures(),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Text(
                    'CONNECT',
                    style: TextStyle(
                      color: DrivePalette.throttleBright,
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.6,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _manualPanel() {
    const labelStyle = TextStyle(
      color: DrivePalette.slateMuted,
      fontSize: 10,
      fontWeight: FontWeight.w800,
      letterSpacing: 0.8,
    );
    return _panel(
      children: <Widget>[
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Expanded(
              flex: 2,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  const Text('PC IP ADDRESS', style: labelStyle),
                  const SizedBox(height: 6),
                  TextFormField(
                    key: const ValueKey<String>('host-field'),
                    controller: _host,
                    decoration: const InputDecoration(hintText: '192.168.1.50'),
                    keyboardType: TextInputType.number,
                    style: const TextStyle(
                      fontFamily: 'Space Mono',
                      fontSize: 15,
                    ),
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
                ],
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  const Text('SESSION ID', style: labelStyle),
                  const SizedBox(height: 6),
                  TextFormField(
                    key: const ValueKey<String>('session-field'),
                    controller: _session,
                    decoration: const InputDecoration(hintText: '42'),
                    keyboardType: TextInputType.number,
                    style: const TextStyle(
                      fontFamily: 'Space Mono',
                      fontSize: 15,
                    ),
                    validator: (value) {
                      final session = int.tryParse(value?.trim() ?? '');
                      if (session == null ||
                          session < 1 ||
                          session > 0xFFFFFFFF) {
                        return 'Enter a session from 1 to 4294967295.';
                      }
                      return null;
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        _PairingButton(
          label: 'Connect to Host',
          secondary: true,
          busy: _busy,
          onTap: _busy ? null : _connectManual,
        ),
      ],
    );
  }

  Widget _footer(bool landscapeShort) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const Divider(),
        const SizedBox(height: 10),
        Row(
          children: <Widget>[
            const Flexible(
              fit: FlexFit.loose,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  'Profile: Forza Horizon 6',
                  maxLines: 1,
                  style: TextStyle(
                    color: DrivePalette.slateMuted,
                    fontSize: 11,
                    fontFamily: 'Space Mono',
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Flexible(
              fit: FlexFit.loose,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: Text(
                  widget.profileHint,
                  maxLines: 1,
                  style: const TextStyle(
                    color: DrivePalette.slateMuted,
                    fontSize: 11,
                    fontFamily: 'Space Mono',
                    fontFeatures: <FontFeature>[FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        _PairingButton(
          label: 'Launch Racing Controller',
          icon: Icons.play_arrow,
          primary: true,
          busy: _busy,
          onTap: _busy ? null : _onLaunch,
        ),
        if (!landscapeShort) ...<Widget>[
          const SizedBox(height: 8),
          const Text(
            'Private trusted LAN only · Control 20128 · Dashboard 20129',
            textAlign: TextAlign.center,
            style: TextStyle(color: DrivePalette.slateMuted, fontSize: 11),
          ),
        ],
      ],
    );
  }
}

/// Support & Error Log modal from the Stitch connect hub: auto-attach-log
/// toggle, error description, and a send button that morphs to its sent
/// state for ~1.1s before the card dismisses (mock timing).
final class _SupportDialog extends StatefulWidget {
  const _SupportDialog({this.onOpenStudio});

  final VoidCallback? onOpenStudio;

  @override
  State<_SupportDialog> createState() => _SupportDialogState();
}

class _SupportDialogState extends State<_SupportDialog> {
  final TextEditingController _errorController = TextEditingController();
  bool _autoLog = true;
  bool _sent = false;

  @override
  void dispose() {
    _errorController.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_sent) return;
    setState(() => _sent = true);
    await Future<void>.delayed(const Duration(milliseconds: 1100));
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final buildText = appBuildLabel.isEmpty ? 'dev' : appBuildLabel;
    final sendFg = _sent ? DrivePalette.onThrottle : const Color(0xFF2B0004);
    return Material(
      type: MaterialType.transparency,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 20),
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: DrivePalette.pitSlate,
          border: Border.all(color: DrivePalette.gunmetal),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                const Icon(
                  Icons.support_agent,
                  size: 18,
                  color: DrivePalette.brakeRedBright,
                ),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Support & Error Log',
                    style: TextStyle(
                      color: DrivePalette.pitWhite,
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                PressScale(
                  child: IconButton(
                    key: const ValueKey<String>('support-close-button'),
                    onPressed: () => Navigator.of(context).pop(),
                    tooltip: 'Close support',
                    icon: const Icon(Icons.close, size: 16),
                    style: IconButton.styleFrom(
                      foregroundColor: DrivePalette.pitWhite,
                      backgroundColor: DrivePalette.pitElevated,
                      side: const BorderSide(color: DrivePalette.gunmetal),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(999),
                      ),
                      minimumSize: const Size(32, 32),
                      padding: EdgeInsets.zero,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: DrivePalette.trackWell,
                border: Border.all(
                  color: DrivePalette.gunmetal.withValues(alpha: 0.6),
                ),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        const Text(
                          'Auto-attach log',
                          style: TextStyle(
                            color: DrivePalette.pitWhite,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _autoLog
                              ? 'v$currentAppVersion · $buildText · 0 drops'
                              : 'Log excluded',
                          style: TextStyle(
                            color: _autoLog
                                ? DrivePalette.throttleBright
                                : DrivePalette.slateMuted,
                            fontSize: 10,
                            fontFamily: 'Space Mono',
                          ),
                        ),
                      ],
                    ),
                  ),
                  Switch(
                    key: const ValueKey<String>('support-autolog-switch'),
                    value: _autoLog,
                    onChanged: (value) => setState(() => _autoLog = value),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            const Text(
              'WHAT ERROR DID YOU RUN INTO?',
              style: TextStyle(
                color: DrivePalette.slateMuted,
                fontSize: 10,
                fontWeight: FontWeight.w700,
                fontFamily: 'Space Mono',
                letterSpacing: 0.8,
              ),
            ),
            const SizedBox(height: 6),
            TextField(
              key: const ValueKey<String>('support-error-field'),
              controller: _errorController,
              minLines: 3,
              maxLines: 3,
              style: const TextStyle(
                color: DrivePalette.pitWhite,
                fontSize: 12,
              ),
              decoration: InputDecoration(
                hintText: 'Describe the connection or controller error...',
                hintStyle: const TextStyle(
                  color: DrivePalette.slateMuted,
                  fontSize: 12,
                ),
                filled: true,
                fillColor: DrivePalette.trackWell,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: DrivePalette.gunmetal),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: DrivePalette.gunmetal),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(
                    color: DrivePalette.brakeRedBright,
                    width: 1.5,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            PressScale(
              durationMs: 200,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _sent ? null : _send,
                child: AnimatedContainer(
                  duration: DriveMotion.duration(context, 200),
                  curve: DriveMotion.easeOut,
                  height: 48,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: _sent
                        ? DrivePalette.throttleGreen
                        : DrivePalette.brakeRedBright,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Icon(
                        _sent ? Icons.check_circle : Icons.send,
                        size: 18,
                        color: sendFg,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        _sent
                            ? (_autoLog ? 'LOG & REPORT SENT' : 'REPORT SENT')
                            : 'SEND LOG & ERROR',
                        style: TextStyle(
                          color: sendFg,
                          fontSize: 13,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.8,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (widget.onOpenStudio != null) ...<Widget>[
              const SizedBox(height: 8),
              TextButton(
                onPressed: () {
                  Navigator.of(context).pop();
                  widget.onOpenStudio!.call();
                },
                child: const Text(
                  'CONTROLLER STUDIO',
                  style: TextStyle(
                    color: DrivePalette.slateMuted,
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    fontFamily: 'Space Mono',
                    letterSpacing: 0.8,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Success pop overlay that appears over the hero icon on successful connection.
final class _SuccessPopOverlay extends StatefulWidget {
  const _SuccessPopOverlay({required this.color, required this.onComplete});
  final Color color;
  final VoidCallback onComplete;

  @override
  State<_SuccessPopOverlay> createState() => _SuccessPopOverlayState();
}

class _SuccessPopOverlayState extends State<_SuccessPopOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 600),
    animationBehavior: AnimationBehavior.preserve,
  )..addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        widget.onComplete();
      }
    });

  @override
  void initState() {
    super.initState();
    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final t = Curves.easeOutCubic.transform(_controller.value);
        final scale = 1.0 + 0.8 * t;
        final opacity = 1.0 - t;
        return Transform.scale(
          scale: scale,
          child: Opacity(
            opacity: opacity,
            child: Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: widget.color, width: 3),
                boxShadow: <BoxShadow>[
                  BoxShadow(
                    color: widget.color.withValues(alpha: 0.5 * opacity),
                    blurRadius: 20 * t,
                    spreadRadius: 4 * t,
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Failure shake overlay that appears over the hero icon on connection failure.
final class _FailureShakeOverlay extends StatefulWidget {
  const _FailureShakeOverlay({required this.color, required this.onComplete});
  final Color color;
  final VoidCallback onComplete;

  @override
  State<_FailureShakeOverlay> createState() => _FailureShakeOverlayState();
}

class _FailureShakeOverlayState extends State<_FailureShakeOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 500),
    animationBehavior: AnimationBehavior.preserve,
  )..addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        widget.onComplete();
      }
    });

  @override
  void initState() {
    super.initState();
    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final t = _controller.value;
        // Shake: 3 oscillations
        final shake = 12 * math.sin(t * math.pi * 6) * (1 - t);
        final opacity = 1.0 - t;
        return Transform.translate(
          offset: Offset(shake, 0),
          child: Opacity(
            opacity: opacity,
            child: Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: widget.color, width: 3),
                boxShadow: <BoxShadow>[
                  BoxShadow(
                    color: widget.color.withValues(alpha: 0.5 * opacity),
                    blurRadius: 16 * opacity,
                    spreadRadius: 2 * opacity,
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Pairing action button: solid throttle-green by default, red primary
/// for Launch, dark secondary for panel actions. Custom-drawn so it
/// renders identically under any Material theme.
final class _PairingButton extends StatelessWidget {
  const _PairingButton({
    required this.label,
    required this.onTap,
    this.icon,
    this.busy = false,
    this.primary = false,
    this.secondary = false,
    super.key,
  });

  final String label;
  final VoidCallback? onTap;
  final IconData? icon;
  final bool busy;
  final bool primary;
  final bool secondary;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    final bg = !enabled
        ? DrivePalette.surfaceHigh
        : primary
        ? DrivePalette.brakeRedBright
        : secondary
        ? DrivePalette.pitElevated
        : DrivePalette.throttleGreen;
    final fg = !enabled
        ? DrivePalette.slateMuted
        : primary
        ? const Color(0xFF2B0004)
        : secondary
        ? DrivePalette.pitWhite
        : DrivePalette.onThrottle;
    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      child: PressRipple(
        rippleColor: primary ? DrivePalette.brakeRedBright : null,
        maxRadius: primary ? 20 : 16,
        duration: Duration(milliseconds: primary ? 300 : 480),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: AnimatedContainer(
            duration: DriveMotion.duration(context, 200),
            curve: DriveMotion.easeOut,
            height: 48,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: bg,
              border: Border.all(
                color: secondary ? DrivePalette.gunmetal : Colors.transparent,
              ),
              borderRadius: BorderRadius.circular(secondary ? 999 : 12),
            ),
            // A spinner is a progress indicator, not decoration: it must show
            // whenever the action is busy, regardless of the motion setting.
            child: busy
                ? SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.4,
                      color: fg,
                    ),
                  )
                : FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        if (icon != null) ...<Widget>[
                          Icon(icon, size: 20, color: fg),
                          const SizedBox(width: 8),
                        ],
                        Text(
                          label.toUpperCase(),
                          maxLines: 1,
                          style: TextStyle(
                            color: fg,
                            fontSize: 13,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.8,
                          ),
                        ),
                      ],
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}
