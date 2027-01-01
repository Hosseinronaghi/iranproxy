import 'package:flutter_test/flutter_test.dart';
import 'package:iranproxy/main.dart';
import 'package:iranproxy/vault.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  for (final lite in [true, false]) {
    testWidgets(
      'portable first unlock and explicit migration ${lite ? 'Lite' : 'Full'}',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(720, 480);
        addTearDown(tester.view.reset);
        final submissions = <(String, bool)>[];
        Future<void> run(bool first) async {
          await tester.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: PortableForm(
                  key: ValueKey(first),
                  fa: lite,
                  lite: lite,
                  creating: first,
                  onSubmit: (p, copy) async {
                    submissions.add((p, copy));
                    if (!first) throw PortableFailure.invalid;
                  },
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
        }

        await run(true);
        final pass = find.byKey(const ValueKey('portable-password'));
        final repeat = find.byKey(const ValueKey('portable-repeat'));
        final copy = find.byKey(const ValueKey('portable-copy'));
        final submit = find.byKey(const ValueKey('portable-open'));
        Future<void> tap(Finder f) async {
          await tester.ensureVisible(f);
          await tester.pumpAndSettle();
          await tester.tap(f);
          await tester.pumpAndSettle();
        }

        expect(tester.widget<CheckboxListTile>(copy).value, false);
        await tester.enterText(pass, 'short');
        await tap(submit);
        expect(submissions, isEmpty);
        await tester.enterText(pass, 'test password 1');
        await tester.enterText(repeat, 'test password 2');
        await tap(submit);
        expect(submissions, isEmpty);
        await tester.enterText(repeat, 'test password 1');
        await tap(copy);
        await tap(submit);
        expect(submissions, [('test password 1', true)]);
        await run(false);
        expect(copy, findsNothing);
        expect(repeat, findsNothing);
        await tester.enterText(pass, 'wrong password');
        await tap(submit);
        expect(submissions.last, ('wrong password', false));
        expect(
          find.textContaining(lite ? 'رمز درست نیست' : 'Wrong password'),
          findsOneWidget,
        );
        expect(tester.widget<TextField>(pass).obscureText, true);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }
}
