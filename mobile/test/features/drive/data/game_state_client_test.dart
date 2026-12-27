import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sim_racing_controller/features/drive/data/game_state_client.dart';
import 'package:sim_racing_controller/features/drive/domain/game.dart';

void main() {
  group('parseGameStateMessage', () {
    test('parses supported FH6 and Sekiro payloads', () {
      final fh6 = parseGameStateMessage(
        jsonEncode(<String, Object?>{
          'type': 'game_state',
          'session': 424242,
          'game': 'fh6',
          'name': 'Forza Horizon 6',
        }),
      );
      expect(fh6, isNotNull);
      expect(fh6!.gameId, 'fh6');
      expect(fh6.game, Game.fh6);
      expect(fh6.sessionId, 424242);
      expect(fh6.displayName, 'Forza Horizon 6');
      expect(fh6.hasUnknownGame, isFalse);

      final sekiro = parseGameStateMessage(
        jsonEncode(<String, Object?>{
          'type': 'game_state',
          'session': 7,
          'game': ' SEKIRO ',
          'name': null,
        }),
      );
      expect(sekiro, isNotNull);
      expect(sekiro!.game, Game.sekiro);
      expect(sekiro.sessionId, 7);
      expect(sekiro.displayName, 'Sekiro: Shadows Die Twice');
      expect(sekiro.hasUnknownGame, isFalse);
    });

    test('null or blank game means no supported game is running', () {
      for (final payload in <Map<String, Object?>>[
        <String, Object?>{
          'type': 'game_state',
          'session': 1,
          'game': null,
          'name': null,
        },
        <String, Object?>{
          'type': 'game_state',
          'session': 1,
          'game': '   ',
          'name': null,
        },
        <String, Object?>{'type': 'game_state', 'session': 1},
      ]) {
        final message = parseGameStateMessage(jsonEncode(payload));
        expect(message, isNotNull);
        expect(message!.gameId, isNull);
        expect(message.game, isNull);
        expect(message.sessionId, 1);
        expect(message.hasUnknownGame, isFalse);
      }
    });

    test('unknown game ids degrade gracefully for future games', () {
      final message = parseGameStateMessage(
        jsonEncode(<String, Object?>{
          'type': 'game_state',
          'session': 9,
          'game': 'armored-core-6',
          'name': 'Armored Core VI',
        }),
      );
      expect(message, isNotNull);
      expect(message!.gameId, 'armored-core-6');
      expect(message.game, isNull);
      expect(message.hasUnknownGame, isTrue);
      expect(message.displayName, 'Armored Core VI');
    });

    test('ignores malformed, foreign-type, and non-string game payloads', () {
      expect(parseGameStateMessage('not-json'), isNull);
      expect(parseGameStateMessage('[]'), isNull);
      expect(
        parseGameStateMessage(
          jsonEncode(<String, Object?>{
            'type': 'telemetry',
            'session': 1,
            'game': 'fh6',
          }),
        ),
        isNull,
      );
      expect(
        parseGameStateMessage(
          jsonEncode(<String, Object?>{
            'type': 'game_state',
            'session': 1,
            'game': 6,
          }),
        ),
        isNull,
      );
    });
  });

  group('GameRegistry', () {
    test('maps bridge ids case-insensitively and tolerates unknown ids', () {
      expect(GameRegistry.fromBridgeId('fh6'), Game.fh6);
      expect(GameRegistry.fromBridgeId('SEKIRO'), Game.sekiro);
      expect(GameRegistry.fromBridgeId('  fh6  '), Game.fh6);
      expect(GameRegistry.fromBridgeId(''), isNull);
      expect(GameRegistry.fromBridgeId(null), isNull);
      expect(GameRegistry.fromBridgeId('unknown'), isNull);
      expect(GameRegistry.bridgeIdFor(Game.sekiro), 'sekiro');
      expect(GameRegistry.displayNameForBridgeId('fh6'), 'Forza Horizon 6');
      expect(GameRegistry.displayNameForBridgeId('new-game'), 'new-game');
      expect(GameRegistry.displayNameForBridgeId(' '), isNull);
    });
  });

  group('GameStateClient', () {
    test(
      'streams session-matched game_state datagrams and ignores noise',
      () async {
        final client = await GameStateClient.bind(port: 0, sessionId: 42);
        addTearDown(client.close);
        expect(client.port, greaterThan(0));

        final sender = await RawDatagramSocket.bind(
          InternetAddress.loopbackIPv4,
          0,
        );
        addTearDown(sender.close);

        final received = client.messages.first.timeout(
          const Duration(seconds: 2),
        );

        void send(String payload) {
          sender.send(
            utf8.encode(payload),
            InternetAddress.loopbackIPv4,
            client.port,
          );
        }

        // Wrong paired session, malformed datagram, foreign message type.
        send(
          jsonEncode(<String, Object?>{
            'type': 'game_state',
            'session': 7,
            'game': 'fh6',
          }),
        );
        send('{not json');
        send(
          jsonEncode(<String, Object?>{
            'type': 'telemetry',
            'session': 42,
            'game': 'fh6',
          }),
        );
        // Matching update.
        send(
          jsonEncode(<String, Object?>{
            'type': 'game_state',
            'session': 42,
            'game': 'sekiro',
            'name': 'Sekiro: Shadows Die Twice',
          }),
        );

        final message = await received;
        expect(message.game, Game.sekiro);
        expect(message.gameId, 'sekiro');
        expect(message.sessionId, 42);
        expect(message.displayName, 'Sekiro: Shadows Die Twice');
      },
    );

    test('rejects invalid ports', () async {
      expect(() => GameStateClient.bind(port: -1), throwsArgumentError);
      expect(() => GameStateClient.bind(port: 65536), throwsArgumentError);
    });
  });
}
