import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:sim_racing_controller/features/drive/domain/game.dart';

/// A live active-game update broadcast by the Windows bridge on UDP 20132.
final class GameStateMessage {
  const GameStateMessage({
    required this.gameId,
    required this.game,
    this.sessionId,
    this.displayName,
  });

  /// Canonical bridge game id (e.g. "fh6", "sekiro"), or null when no
  /// supported game is running. Unknown ids are preserved so future games
  /// degrade gracefully instead of breaking the parser.
  final String? gameId;

  /// Resolved supported game, or null when idle or [gameId] is unknown.
  final Game? game;

  /// Bridge session id carried by the payload, when present.
  final int? sessionId;

  /// Human-readable name reported by the bridge.
  final String? displayName;

  bool get hasUnknownGame => gameId != null && game == null;
}

/// Parses one UDP payload. Returns null for unrelated or malformed messages.
GameStateMessage? parseGameStateMessage(String source) {
  final Object? decoded;
  try {
    decoded = jsonDecode(source);
  } on FormatException {
    return null;
  }
  if (decoded is! Map<String, dynamic> || decoded['type'] != 'game_state') {
    return null;
  }

  final rawGame = decoded['game'];
  final String? gameId;
  if (rawGame == null) {
    gameId = null;
  } else if (rawGame is String) {
    final trimmed = rawGame.trim();
    gameId = trimmed.isEmpty ? null : trimmed;
  } else {
    return null;
  }

  final session = decoded['session'];
  final sessionId = session is num ? session.toInt() : null;
  final rawName = decoded['name'];
  final reportedName = rawName is String && rawName.trim().isNotEmpty
      ? rawName.trim()
      : null;
  final resolved = GameRegistry.fromBridgeId(gameId);

  return GameStateMessage(
    gameId: gameId,
    game: resolved,
    sessionId: sessionId,
    displayName: reportedName ?? resolved?.displayName,
  );
}

/// Listens for the bridge's live game_state datagrams (UDP 20132).
///
/// This sits beside the telemetry clients so switching the HUD never needs to
/// touch the control session or the active telemetry socket.
final class GameStateClient {
  GameStateClient._(this._socket, this._sessionId) {
    _subscription = _socket.listen(_handleEvent);
  }

  static const int defaultPort = 20132;

  final RawDatagramSocket _socket;
  final int? _sessionId;
  final StreamController<GameStateMessage> _controller =
      StreamController<GameStateMessage>.broadcast();
  StreamSubscription<RawSocketEvent>? _subscription;

  static Future<GameStateClient> bind({
    int port = defaultPort,
    int? sessionId,
  }) async {
    if (port < 0 || port > 65535) {
      throw ArgumentError.value(port, 'port', 'Must be between 0 and 65535.');
    }
    final socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, port);
    return GameStateClient._(socket, sessionId);
  }

  int get port => _socket.port;

  Stream<GameStateMessage> get messages => _controller.stream;

  void _handleEvent(RawSocketEvent event) {
    if (event != RawSocketEvent.read) return;
    while (true) {
      final datagram = _socket.receive();
      if (datagram == null) break;
      final message = parseGameStateMessage(
        utf8.decode(datagram.data, allowMalformed: true),
      );
      if (message == null) continue;
      if (_sessionId != null &&
          message.sessionId != null &&
          message.sessionId != _sessionId) {
        continue;
      }
      _controller.add(message);
    }
  }

  Future<void> close() async {
    await _subscription?.cancel();
    _socket.close();
    await _controller.close();
  }
}
