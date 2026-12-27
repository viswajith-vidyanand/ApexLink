import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// A bridge found by LAN discovery.
final class DiscoveredHost {
  const DiscoveredHost({
    required this.name,
    required this.host,
    required this.sessionId,
    required this.latencyMs,
    this.gameId,
  });

  final String name;
  final String host;
  final int sessionId;
  final int latencyMs;

  /// Canonical game id reported by the bridge (e.g. "fh6"), when known.
  final String? gameId;
}

abstract final class LanDiscovery {
  static const int discoveryPort = 20131;
  static const String probePayload = 'APEXLINK_DISCOVER_V1';

  /// Broadcasts a discovery probe and collects bridge replies.
  ///
  /// Bridges answer with JSON `{app, v, name, session}`; the host IP is
  /// taken from the reply's source address and latency is measured from
  /// probe send to reply.
  static Future<List<DiscoveredHost>> discover({
    Duration timeout = const Duration(seconds: 3),
    InternetAddress? broadcastAddress,
  }) async {
    final results = <String, DiscoveredHost>{};
    final stopwatch = Stopwatch()..start();
    final sockets = <RawDatagramSocket>[];
    final cleanups = <Future<void> Function()>[];
    final sends = <void Function()>[];
    try {
      final payload = utf8.encode(probePayload);

      Future<void> attachProbe(
        InternetAddress bindAddress,
        List<InternetAddress> targets,
      ) async {
        RawDatagramSocket? sock;
        try {
          sock = await RawDatagramSocket.bind(bindAddress, 0);
          sock.broadcastEnabled = true;
          sockets.add(sock);
          final sub = sock.listen(
            (event) {
              if (event != RawSocketEvent.read) return;
              _collectDatagrams(sock!, stopwatch, results);
            },
            onError: (_) {},
          );
          cleanups.add(sub.cancel);
          void emit() {
            for (final target in targets) {
              try {
                sock!.send(payload, target, discoveryPort);
              } on Object {
                // Ignore per-interface send errors; other targets remain active.
              }
            }
          }

          sends.add(emit);
          emit();
        } on Object {
          sock?.close();
        }
      }

      if (broadcastAddress != null) {
        await attachProbe(InternetAddress.anyIPv4, [broadcastAddress]);
      } else {
        final targetsByKey = <String, InternetAddress>{
          '255.255.255.255': InternetAddress('255.255.255.255'),
        };
        final interfaceAddrs = <InternetAddress>[];
        try {
          final interfaces = await NetworkInterface.list(
            includeLoopback: false,
            type: InternetAddressType.IPv4,
          );
          for (final iface in interfaces) {
            for (final addr in iface.addresses) {
              final bytes = addr.rawAddress;
              if (bytes.length != 4) continue;
              interfaceAddrs.add(addr);
              final directed = '${bytes[0]}.${bytes[1]}.${bytes[2]}.255';
              targetsByKey.putIfAbsent(directed, () => InternetAddress(directed));
            }
          }
        } on Object {
          // Interface enumeration is best-effort; limited broadcast still runs.
        }

        await attachProbe(
          InternetAddress.anyIPv4,
          targetsByKey.values.toList(growable: false),
        );
        for (final addr in interfaceAddrs) {
          final bytes = addr.rawAddress;
          final directed = '${bytes[0]}.${bytes[1]}.${bytes[2]}.255';
          await attachProbe(addr, [
            InternetAddress(directed),
            InternetAddress('255.255.255.255'),
          ]);
        }
      }

      const retryDelay = Duration(milliseconds: 250);
      if (timeout > const Duration(milliseconds: 350)) {
        await Future<void>.delayed(retryDelay);
        for (final emit in sends) {
          emit();
        }
        await Future<void>.delayed(timeout - retryDelay);
      } else {
        await Future<void>.delayed(timeout);
      }
    } on Object {
      // Discovery is best-effort: manual entry remains available.
    } finally {
      for (final cleanup in cleanups) {
        try {
          await cleanup();
        } on Object {
          // Ignore cleanup errors.
        }
      }
      for (final sock in sockets) {
        sock.close();
      }
    }
    final hosts = results.values.toList()
      ..sort((a, b) => a.latencyMs.compareTo(b.latencyMs));
    return hosts;
  }

  static void _collectDatagrams(
    RawDatagramSocket sock,
    Stopwatch stopwatch,
    Map<String, DiscoveredHost> results,
  ) {
    while (true) {
      final datagram = sock.receive();
      if (datagram == null) break;
      try {
        final decoded = jsonDecode(utf8.decode(datagram.data));
        if (decoded is! Map<String, dynamic>) continue;
        if (decoded['app'] != 'ApexLink') continue;
        final session = decoded['session'];
        if (session is! num) continue;
        final host = datagram.address.address;
        final rawGame = decoded['game'];
        final gameId = rawGame is String && rawGame.trim().isNotEmpty
            ? rawGame.trim()
            : null;
        results.putIfAbsent(
          host,
          () => DiscoveredHost(
            name: decoded['name']?.toString() ?? host,
            host: host,
            sessionId: session.toInt(),
            latencyMs: stopwatch.elapsedMilliseconds,
            gameId: gameId,
          ),
        );
      } on FormatException {
        // Not a bridge reply; ignore.
      }
    }
  }
}
