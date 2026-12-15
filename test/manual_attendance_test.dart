import 'dart:convert';
import 'package:attendify/screens/manual_attendance_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets(
    'teachers select a past class date, load its marks and save that date',
    (tester) async {
      SharedPreferences.setMockInitialValues({
        'token': 'test-token',
        'user': jsonEncode({'id': 'teacher-1'}),
      });
      dotenv.loadFromString(envString: 'API_BASE_URL=http://example.test/api');
      final target = DateTime.now().subtract(const Duration(days: 2));
      final date =
          '${target.year}-${target.month.toString().padLeft(2, '0')}-${target.day.toString().padLeft(2, '0')}';
      final requested = <String>[];
      Map<String, dynamic>? saved;
      await http.runWithClient(
        () async {
          await tester.pumpWidget(
            const MaterialApp(
              home: ManualAttendanceScreen(
                subjectId: 's1',
                subjectName: 'Mathematics',
              ),
            ),
          );
          await tester.pumpAndSettle();
          await tester.tap(find.textContaining('Attendance date:'));
          await tester.pumpAndSettle();
          await tester.tap(find.byTooltip('Enter date'));
          await tester.pumpAndSettle();
          await tester.enterText(
            find.byType(TextField),
            '${target.month}/${target.day}/${target.year}',
          );
          await tester.tap(find.text('OK').last);
          await tester.pumpAndSettle();
          expect(find.text('Attendance date: $date'), findsOneWidget);
          expect(requested.any((url) => url.contains('date=$date')), isTrue);
          expect(find.text('Present'), findsOneWidget);
          await tester.tap(find.text('Submit Attendance'));
          await tester.pumpAndSettle();
          expect(saved?['date'], date);
          expect(saved?['attendance'], [
            {'student_id': 'student-1', 'present': true},
          ]);
        },
        () => MockClient((request) async {
          requested.add(request.url.toString());
          if (request.url.path.endsWith('/rules')) {
            return http.Response(
              jsonEncode({'revision': 1, 'start_date': '1900-01-01'}),
              200,
            );
          }
          if (request.method == 'POST') {
            saved = jsonDecode(request.body) as Map<String, dynamic>;
            return http.Response('{}', 200);
          }
          if (request.url.path.endsWith('/graph')) {
            return http.Response(
              jsonEncode([
                {'date': date, 'attendance_percentage': 0},
              ]),
              200,
            );
          }
          if (request.url.path.contains('/students/')) {
            return http.Response(
              jsonEncode([
                {'id': 'student-1', 'name': 'Student', 'roll': '001'},
              ]),
              200,
            );
          }
          return http.Response(
            jsonEncode([
              {
                'studentId': 'student-1',
                'present': request.url.queryParameters['date'] == date,
              },
            ]),
            200,
          );
        }),
      );
    },
  );
}
