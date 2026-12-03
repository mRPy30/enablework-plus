import 'dart:async';
import 'dart:ui' as ui;

import 'package:enablework_plus/widgets/company_avatar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> show(WidgetTester t, String? url) => t.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Center(child: CompanyAvatar(logoUrl: url)),
      ),
    ),
  );

  testWidgets(
    'absent, blank and invalid URLs show the same circular building icon',
    (t) async {
      for (final url in [null, ' ', 'not an image URL']) {
        await show(t, url);
        expect(find.byIcon(Icons.business_rounded), findsOneWidget);
        expect(find.byType(Image), findsNothing);
        expect(find.byType(ClipOval), findsOneWidget);
        expect(t.getSize(find.byType(CompanyAvatar)), const Size.square(40));
      }
    },
  );

  testWidgets('failed logo requests retain the building icon and dimensions', (
    t,
  ) async {
    const url = 'https://example.invalid/missing.png';
    final pending = Completer<ImageInfo>();
    final cache = PaintingBinding.instance.imageCache;
    final key = await const NetworkImage(url)
        .obtainKey(ImageConfiguration.empty);
    cache.putIfAbsent(key, () => OneFrameImageStreamCompleter(pending.future));
    addTearDown(() => cache.evict(key));
    await show(t, url);
    pending.completeError(StateError('Invalid company image'));
    await t.pumpAndSettle();
    expect(find.byIcon(Icons.business_rounded), findsOneWidget);
    expect(t.getSize(find.byType(CompanyAvatar)), const Size.square(40));
    expect(t.takeException(), isNull);
  });

  testWidgets(
    'a decoded company logo replaces the fallback without shifting the layout',
    (t) async {
      const url = 'https://example.invalid/company.png';
      final recorder = ui.PictureRecorder();
      ui.Canvas(recorder).drawColor(Colors.blue, ui.BlendMode.src);
      final picture = recorder.endRecording();
      final bitmap = picture.toImageSync(8, 4);
      picture.dispose();
      final key = await const NetworkImage(url)
          .obtainKey(ImageConfiguration.empty);
      final cache = PaintingBinding.instance.imageCache;
      cache.putIfAbsent(
        key,
        () => OneFrameImageStreamCompleter(
          Future.value(ImageInfo(image: bitmap)),
        ),
      );
      addTearDown(() => cache.evict(key));
      await show(t, url);
      await t.pumpAndSettle();
      expect(t.widget<RawImage>(find.byType(RawImage)).image, isNotNull);
      expect(find.byIcon(Icons.business_rounded), findsNothing);
      expect(t.getSize(find.byType(CompanyAvatar)), const Size.square(40));
    },
  );
}
