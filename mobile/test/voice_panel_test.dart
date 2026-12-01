import 'dart:async';

import 'package:enablework_plus/widgets/voice_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const channel = MethodChannel('enablework_plus/voice_search');
  for (final outcome in ['cancel', 'final', 'permission', 'silent']) {
    testWidgets('voice panel handles $outcome with reduced motion', (
      tester,
    ) async {
      final messenger = tester.binding.defaultBinaryMessenger;
      final response = Completer<String?>();
      int? id;
      var cancelled = false;
      String? command;
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'listen') {
          id = call.arguments['id'] as int;
          return response.future;
        }
        if (call.method == 'cancel') {
          cancelled = true;
          response.complete(null);
        }
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      await tester.pumpWidget(
        MaterialApp(
          builder: (_, child) => MediaQuery(
            data: const MediaQueryData(
              size: Size(360, 640),
              disableAnimations: true,
              textScaler: TextScaler.linear(2),
            ),
            child: child!,
          ),
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () async {
                  command = await listenWithAssistant(context);
                },
                child: const Text('Voice command'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Voice command'));
      await tester.pumpAndSettle();
      expect(find.text('Speak now'), findsNothing);
      Future<void> event(String phase, [String? text]) async {
        await messenger.handlePlatformMessage(
          channel.name,
          channel.codec.encodeMethodCall(
            MethodCall('state', {'id': id, 'phase': phase, 'text': text}),
          ),
          (_) {},
        );
        await tester.pump();
      }

      await event('listening');
      expect(find.text('Speak now'), findsOneWidget);
      await event('speech', 'larger');
      expect(find.text('larger'), findsOneWidget);
      if (outcome == 'final') {
        await event('processing');
        expect(find.text('Processing speech'), findsOneWidget);
        response.complete('larger text');
      } else {
        if (outcome != 'cancel') {
          response.completeError(
            PlatformException(
              code: outcome == 'silent' ? 'NO_SPEECH' : 'VOICE_INPUT',
              message: 'Try again.',
            ),
          );
          await tester.pump();
          expect(
            find.text(
              outcome == 'silent'
                  ? 'No speech detected'
                  : 'Voice input unavailable',
            ),
            findsOneWidget,
          );
        }
        await tester.ensureVisible(find.text('Cancel'));
        await tester.tap(find.text('Cancel'));
      }
      await tester.pumpAndSettle();
      expect(find.text('EnableWork+ Voice'), findsNothing);
      expect(cancelled, outcome == 'cancel');
      expect(command, outcome == 'final' ? 'larger text' : null);
    });
  }
}
