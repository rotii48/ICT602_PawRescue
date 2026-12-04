import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ict602_pawrescue/main.dart';

void main() {
  testWidgets('Profile opens About, launches the repository and returns', (
    tester,
  ) async {
    const repository = 'https://github.com/rotii48/ICT602_PawRescue';
    const channel = MethodChannel('plugins.flutter.io/url_launcher');
    final calls = <MethodCall>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
      call,
    ) async {
      calls.add(call);
      return calls.length == 1;
    });

    await tester.pumpWidget(const MyApp());
    await tester.tap(find.text('Explore the preview'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Profile'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'About Us'));
    await tester.pumpAndSettle();

    expect(find.text('Paw Rescue'), findsOneWidget);
    final link = find.text(repository);
    await tester.scrollUntilVisible(
      find.text('© 2026 Paw Rescue project team.'),
      160,
    );
    await tester.pumpAndSettle();
    await tester.tap(link.hitTestable());
    await tester.pumpAndSettle();
    expect(calls.single.method, 'launch');
    expect(calls.single.arguments['url'], repository);

    await tester.tap(link);
    await tester.pumpAndSettle();
    expect(find.text('Could not open GitHub. Please try again.'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Guest profile'), findsOneWidget);
  });

  testWidgets('About pairs every portrait with its name and matric number', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(360, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const MaterialApp(home: AboutScreen()));
    final intro = find.widgetWithText(Card, 'Paw Rescue');
    expect(find.descendant(of: intro, matching: find.text('Our mission')), findsOneWidget);
    final team = find.widgetWithText(Card, 'Meet our developers');
    for (final (name, matric, photo) in [
      ('NURIN IRDINA BINTI MOHAMAD FARIZAL', '2024234118', 'nurin.png'),
      ('SARAH NABILAH BINTI ABD WAHAB', '2024651438', 'sarah.png'),
      ('SYAIRA QISTINA BINTI HUSNI THAMRIN', '2024410596', 'syaira.png'),
      ('UMI KHADIJAH BINTI ABU MUSA', '2024433286', 'umi.jpg'),
    ]) {
      final row = find.descendant(of: team, matching: find.widgetWithText(Row, name));
      await tester.scrollUntilVisible(row, 160);
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: row, matching: find.text('No. Matrik: $matric')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: row,
          matching: find.image(AssetImage('assets/developers/$photo')),
        ),
        findsOneWidget,
      );
    }
  });
}
