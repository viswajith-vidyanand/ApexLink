import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sim_racing_controller/features/drive/presentation/connection_dialog.dart';

void main() {
  testWidgets(
    'validates laptop address and session before returning settings',
    (tester) async {
      ConnectionSettings? result;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async =>
                  result = await showConnectionDialog(context),
              child: const Text('OPEN'),
            ),
          ),
        ),
      );

      await tester.tap(find.text('OPEN'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey<String>('host-field')),
        'bad host',
      );
      await tester.enterText(
        find.byKey(const ValueKey<String>('session-field')),
        '0',
      );
      await tester.tap(find.text('CONNECT'));
      await tester.pump();
      expect(find.text('Enter a valid laptop IPv4 address.'), findsOneWidget);
      expect(
        find.text('Enter a session from 1 to 4294967295.'),
        findsOneWidget,
      );
      expect(result, isNull);

      await tester.enterText(
        find.byKey(const ValueKey<String>('host-field')),
        '127.0.0.1',
      );
      await tester.enterText(
        find.byKey(const ValueKey<String>('session-field')),
        '42',
      );
      await tester.tap(find.text('CONNECT'));
      await tester.pumpAndSettle();

      expect(result, isNotNull);
      expect(result!.host, '127.0.0.1');
      expect(result!.sessionId, 42);
    },
  );

  testWidgets('shows a scan QR code action', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showConnectionDialog(context),
            child: const Text('OPEN'),
          ),
        ),
      ),
    );

    await tester.tap(find.text('OPEN'));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey<String>('scan-qr-button')),
      findsOneWidget,
    );
    expect(find.text('SCAN QR CODE'), findsOneWidget);
  });
}
