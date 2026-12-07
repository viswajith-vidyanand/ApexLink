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
  });

  final String name;
  final String host;
  final int sessionId;
  final int latencyMs;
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
    RawDatagramSocket? socket;
    final stopwatch = Stopwatch()..start();
    try {
      socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
      socket.broadcastEnabled = true;
      final target = broadcastAddress ?? InternetAddress('255.255.255.255');
      final payload = utf8.encode(probePayload);
      socket.send(payload, target, discoveryPort);
      final subscription = socket.listen((event) {
        if (event != RawSocketEvent.read) return;
        final datagram = socket!.receive();
        if (datagram == null) return;
        try {
          final decoded = jsonDecode(utf8.decode(datagram.data));
          if (decoded is! Map<String, dynamic>) return;
          if (decoded['app'] != 'ApexLink') return;
          final session = decoded['session'];
          if (session is! num) return;
          final host = datagram.address.address;
          results.putIfAbsent(
            host,
            () => DiscoveredHost(
              name: decoded['name']?.toString() ?? host,
              host: host,
              sessionId: session.toInt(),
              latencyMs: stopwatch.elapsedMilliseconds,
            ),
          );
        } on FormatException {
          // Not a bridge reply; ignore.
        }
      });
      await Future<void>.delayed(timeout);
      await subscription.cancel();
    } on Object {
      // Discovery is best-effort: manual entry remains available.
    } finally {
      socket?.close();
    }
    final hosts = results.values.toList()
      ..sort((a, b) => a.latencyMs.compareTo(b.latencyMs));
    return hosts;
  }
}
