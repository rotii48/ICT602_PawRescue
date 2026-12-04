import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ict602_pawrescue/main.dart';

void main() {
  testWidgets('Preview opens and filters the rescue map', (tester) async {
    await tester.pumpWidget(const MyApp());
    expect(find.text('Welcome to Paw Rescue'), findsOneWidget);
    await tester.tap(find.text('Explore the preview'));
    await tester.pumpAndSettle();
    expect(find.text('Welcome, guest'), findsOneWidget);
    await tester.tap(find.text('Map'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ChoiceChip, 'Lost pet'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Injured stray, New'), findsNothing);
    await tester.tap(find.byTooltip('Lost pet, Rescue in progress'));
    await tester.pumpAndSettle();
    expect(find.textContaining('blue collar'), findsOneWidget);
  });

  testWidgets('A completed report becomes a visible session draft', (tester) async {
    await tester.pumpWidget(const MyApp());
    await tester.tap(find.text('Explore the preview'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Start a report'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Animal type'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cat').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Case category'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Abandoned pet').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), 'Cat waiting near the market');
    final save = find.widgetWithText(FilledButton, 'Save draft');
    await tester.ensureVisible(save);
    await tester.pumpAndSettle();
    await tester.tap(save.hitTestable());
    await tester.pumpAndSettle();
    expect(find.text('1 report draft'), findsOneWidget);
    expect(find.text('Cat · Draft'), findsOneWidget);
  });
}
