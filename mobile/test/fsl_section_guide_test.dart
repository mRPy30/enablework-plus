import 'dart:convert';

import 'package:enablework_plus/screens/fsl_section_guide.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('each guide shows its steps and points to a bundled sign', (
    tester,
  ) async {
    final catalog = jsonDecode(
      await rootBundle.loadString('assets/fsl/catalog.json'),
    ) as List;
    for (final sign in catalog) {
      for (final prefix in ['', 'guide-']) {
        final path = 'assets/fsl/$prefix${sign["id"]}.mp4';
        expect(
          (await rootBundle.load(path)).lengthInBytes,
          greaterThan(0),
          reason: path,
        );
      }
    }
    for (final section in GuideSection.values) {
      expect(
        catalog.where((item) => item['label'] == section.sign),
        hasLength(1),
      );
      await tester.pumpWidget(
        MaterialApp(home: Scaffold(body: FslSectionGuide(section))),
      );
      await tester.tap(find.text('FSL guide'));
      await tester.pumpAndSettle();
      expect(
        find.bySemanticsLabel('Step 1. ${section.firstStep}'),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel('Step 2. ${section.nextStep}'),
        findsOneWidget,
      );
      expect(find.text(section.sign), findsOneWidget);
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
    }
  });
}
