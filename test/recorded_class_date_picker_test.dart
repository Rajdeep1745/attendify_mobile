import 'package:attendify/widgets/recorded_class_date_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'recorded dates have markers and semantics while other dates remain selectable',
    (tester) async {
      final semantics = tester.ensureSemantics();
      try {
        DateTime? selected;
        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () async {
                    selected = await showRecordedClassDatePicker(
                      context: context,
                      initialDate: DateTime(2025, 6, 15),
                      recordedDates: {'2025-06-03'},
                    );
                  },
                  child: const Text('Pick date'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Pick date'));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('recorded-class-2025-06-03')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('recorded-class-2025-06-04')),
          findsNothing,
        );
        expect(find.bySemanticsLabel(RegExp('class recorded')), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('class-day-2025-06-04')));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('OK'));
        await tester.tap(find.text('OK'));
        await tester.pumpAndSettle();
        expect(selected, DateTime(2025, 6, 4));
      } finally {
        semantics.dispose();
      }
    },
  );

  testWidgets('highlight failures do not block entering a class date', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: RecordedClassDatePicker(
          initialDate: DateTime(2025, 6, 15),
          recordedDates: const {},
          highlightsError: 'Offline',
        ),
      ),
    );
    expect(find.textContaining('highlights are unavailable'), findsOneWidget);
    expect(
      tester
          .widget<TextButton>(
            find.byKey(const ValueKey('class-day-2025-06-04')),
          )
          .onPressed,
      isNotNull,
    );
  });
}
