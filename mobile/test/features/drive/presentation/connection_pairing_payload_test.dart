import 'package:flutter_test/flutter_test.dart';
import 'package:sim_racing_controller/features/drive/presentation/connection_dialog.dart';

void main() {
  group('parseApexLinkPairingPayload', () {
    test('parses the desktop JSON pairing payload', () {
      final parsed = parseApexLinkPairingPayload(
        '{"app":"ApexLink","v":1,"host":"192.168.1.20","session":123456}',
      );

      expect(parsed, isNotNull);
      expect(parsed!.host, '192.168.1.20');
      expect(parsed.sessionId, 123456);
    });

    test('parses deep-link and pipe payloads', () {
      final fromLink = parseApexLinkPairingPayload(
        'apexlink://connect?host=10.0.0.5&session=777',
      );
      expect(fromLink?.host, '10.0.0.5');
      expect(fromLink?.sessionId, 777);

      final fromPipe = parseApexLinkPairingPayload('10.0.0.9|42');
      expect(fromPipe?.host, '10.0.0.9');
      expect(fromPipe?.sessionId, 42);
    });

    test('rejects foreign, malformed, and out-of-range payloads', () {
      expect(parseApexLinkPairingPayload('https://example.com'), isNull);
      expect(
        parseApexLinkPairingPayload(
          '{"app":"OtherApp","host":"192.168.1.20","session":1}',
        ),
        isNull,
      );
      expect(
        parseApexLinkPairingPayload(
          '{"app":"ApexLink","host":"999.1.1.1","session":1}',
        ),
        isNull,
      );
      expect(
        parseApexLinkPairingPayload(
          '{"app":"ApexLink","host":"192.168.1.20","session":0}',
        ),
        isNull,
      );
      expect(parseApexLinkPairingPayload(''), isNull);
    });
  });
}
