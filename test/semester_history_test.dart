import 'package:attendify/screens/semester_history_tab.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('passed students can filter archived totals by semester', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SemesterHistoryTab(
            loader: () async => {
              'status': 'passed',
              'program': 'BCA',
              'history': [
                {
                  'semester': 1,
                  'subject_name': 'Mathematics',
                  'total_classes': 20,
                  'attended_classes': 15,
                  'percentage': '75.0',
                },
                {
                  'semester': 2,
                  'subject_name': 'Computing',
                  'total_classes': 10,
                  'attended_classes': 10,
                  'percentage': '100.0',
                },
              ],
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Passed'), findsOneWidget);
    expect(find.text('Mathematics'), findsOneWidget);
    await tester.tap(find.byType(DropdownButtonFormField<int>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Semester 2').last);
    await tester.pumpAndSettle();
    expect(find.text('Computing'), findsOneWidget);
    expect(find.text('Mathematics'), findsNothing);
  });

  testWidgets('failed history requests offer a retry', (tester) async {
    var attempts = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SemesterHistoryTab(
            loader: () async {
              if (attempts++ == 0) throw Exception('Offline');
              return {'status': 'passed', 'program': 'BCA', 'history': []};
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Unable to load semester history.'), findsOneWidget);
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('No archived attendance is available.'), findsOneWidget);
  });
}
