import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:attendify/screens/manual_attendance_screen.dart';
import 'package:attendify/services/attendance_draft_store.dart';
import 'package:attendify/services/attendance_service.dart';
import 'package:attendify/widgets/recorded_class_date_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

const roster = [
  {'id': 'student-1', 'name': 'Student One', 'roll': '001'},
];
const screen = MaterialApp(
  home: ManualAttendanceScreen(subjectId: 'CS2', subjectName: 'Mathematics'),
);

void main() {
  var account = 0;
  setUp(() {
    SharedPreferences.setMockInitialValues({
      'token': 'test-token',
      'user': jsonEncode({'id': 'teacher-test-${++account}'}),
    });
    dotenv.loadFromString(envString: 'API_BASE_URL=http://example.test/api');
  });

  testWidgets(
    'failed attendance survives reopening offline and clears on confirmed submission',
    (tester) async {
      var online = true;
      var submissionFails = true;
      Map<String, dynamic>? submitted;
      await http.runWithClient(
        () async {
          await tester.pumpWidget(screen);
          await tester.pumpAndSettle();
          await tester.tap(find.text('Mark All Present'));
          await tester.pumpAndSettle();
          final drafts = await AttendanceDraftStore.forSubject('CS2');
          expect(drafts.latest()?.marks['student-1'], true);
          await tester.tap(find.text('Submit Attendance'));
          await tester.pumpAndSettle();
          expect(drafts.latest()?.marks['student-1'], true);
          expect(find.textContaining('Your marks are kept'), findsOneWidget);
          await tester.pumpWidget(const SizedBox());
          await tester.pumpAndSettle();
          online = false;
          await tester.pumpWidget(screen);
          await tester.pumpAndSettle();
          expect(
            find.textContaining('Draft saved on this device'),
            findsOneWidget,
          );
          await tester.scrollUntilVisible(
            find.text('Student One'),
            200,
            scrollable: find.byType(Scrollable).first,
          );
          expect(find.text('Present'), findsOneWidget);
          online = true;
          submissionFails = false;
          await tester.tap(find.text('Submit Attendance'));
          await tester.pumpAndSettle();
          expect(submitted?['attendance'], [
            {'student_id': 'student-1', 'present': true},
          ]);
          expect(submitted?['termRevision'], 1);
          expect(drafts.latest(), null);
        },
        () => MockClient((request) async {
          if (!online) throw Exception('Offline');
          if (request.url.path.endsWith('/rules')) {
            return http.Response(
              jsonEncode({'revision': 1, 'start_date': '1900-01-01'}),
              200,
            );
          }
          if (request.method == 'POST') {
            submitted = jsonDecode(request.body);
            return http.Response(
              submissionFails ? '{"error":"Server unavailable"}' : '{}',
              submissionFails ? 503 : 200,
            );
          }
          if (request.url.path.contains('/students/')) {
            return http.Response(jsonEncode(roster), 200);
          }
          return http.Response('[]', 200);
        }),
      );
    },
  );

  testWidgets('earlier-semester drafts are kept separate from the new cohort', (
    tester,
  ) async {
    final store = await AttendanceDraftStore.forSubject('CS2');
    await store.save(
      date: classDateKey(DateTime.now()),
      revision: 1,
      startDate: '1900-01-01',
      roster: roster,
      marks: {'student-1': true},
    );
    await http.runWithClient(
      () async {
        await tester.pumpWidget(screen);
        await tester.pumpAndSettle();
        expect(find.textContaining('earlier semester'), findsOneWidget);
        await tester.scrollUntilVisible(
          find.text('Student One'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('Absent'), findsOneWidget);
        expect(store.latest(revision: 1)?.marks['student-1'], true);
      },
      () => MockClient((request) async {
        if (request.url.path.endsWith('/rules')) {
          return http.Response('{"revision":2,"start_date":"1900-01-01"}', 200);
        }
        if (request.url.path.contains('/students/')) {
          return http.Response(jsonEncode(roster), 200);
        }
        return http.Response('[]', 200);
      }),
    );
  });

  test(
    'drafts are isolated by teacher and subject, and older acknowledgements cannot erase newer edits',
    () async {
      final original = await AttendanceDraftStore.forSubject('CS2');
      final old = await original.save(
        date: '2026-12-15',
        revision: 1,
        startDate: '2026-12-01',
        roster: roster,
        marks: {'student-1': true},
      );
      final newer = await original.save(
        date: '2026-12-15',
        revision: 1,
        startDate: '2026-12-01',
        roster: roster,
        marks: {'student-1': false},
      );
      await original.clear(old);
      expect(original.latest()?.id, newer.id);
      expect((await AttendanceDraftStore.forSubject('CS3')).latest(), null);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('user', jsonEncode({'id': 'teacher-2'}));
      expect((await AttendanceDraftStore.forSubject('CS2')).latest(), null);
    },
  );

  test(
    'invalid dates and stale cycles never issue attendance submission requests',
    () async {
      var posts = 0;
      await http.runWithClient(
        () async {
          await expectLater(
            AttendanceService.markManualAttendance(
              'CS2',
              [
                {'student_id': 'student-1', 'present': true},
              ],
              date: '2026-11-30',
              termRevision: 1,
            ),
            throwsException,
          );
          await expectLater(
            AttendanceService.markManualAttendance(
              'CS2',
              [
                {'student_id': 'student-1', 'present': true},
              ],
              date: '2026-12-15',
              termRevision: 0,
            ),
            throwsException,
          );
          expect(posts, 0);
        },
        () => MockClient((request) async {
          if (request.method == 'POST') {
            posts++;
          }
          return http.Response('{"revision":1,"start_date":"2026-12-01"}', 200);
        }),
      );
    },
  );

  testWidgets('the date picker disables days before the semester starts', (
    tester,
  ) async {
    final now = DateTime.now();
    final first = DateTime(now.year, now.month, 10);
    // Choose a completed month so both sides of the boundary are visible.
    final month = DateTime(first.year, first.month - 1, 10);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: RecordedClassDatePicker(
            initialDate: month,
            firstDate: month,
            recordedDates: const {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final before = find.byKey(
      ValueKey(
        'class-day-${classDateKey(month.subtract(const Duration(days: 1)))}',
      ),
    );
    expect(tester.widget<TextButton>(before).onPressed, null);
    final firstAllowed = find.byKey(
      ValueKey('class-day-${classDateKey(month)}'),
    );
    expect(tester.widget<TextButton>(firstAllowed).onPressed, isNotNull);
  });

  testWidgets(
    'draft feedback fits a small phone and landscape with larger text',
    (tester) async {
      const reviewDirectory = String.fromEnvironment(
        'ATTENDANCE_REVIEW_DIRECTORY',
      );
      const reviewFont = String.fromEnvironment('ATTENDANCE_REVIEW_FONT');
      if (reviewFont.isNotEmpty) {
        await tester.runAsync(() async {
          final bytes = await File(reviewFont).readAsBytes();
          final font = FontLoader('Roboto')
            ..addFont(Future.value(ByteData.sublistView(bytes)));
          await font.load();
        });
      }
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final store = await AttendanceDraftStore.forSubject('CS2');
      await store.save(
        date: classDateKey(DateTime.now()),
        revision: 1,
        startDate: '1900-01-01',
        roster: roster,
        marks: {'student-1': true},
      );
      await http.runWithClient(
        () async {
          for (final size in [const Size(375, 812), const Size(812, 375)]) {
            tester.view.physicalSize = size;
            final boundary = GlobalKey();
            await tester.pumpWidget(
              RepaintBoundary(
                key: boundary,
                child: MaterialApp(
                  debugShowCheckedModeBanner: false,
                  builder: (context, child) => MediaQuery(
                    data: MediaQuery.of(
                      context,
                    ).copyWith(textScaler: TextScaler.linear(1.6)),
                    child: child!,
                  ),
                  home: const ManualAttendanceScreen(
                    subjectId: 'CS2',
                    subjectName: 'Mathematics',
                  ),
                ),
              ),
            );
            await tester.pumpAndSettle();
            await tester.scrollUntilVisible(
              find.textContaining('Draft saved on this device'),
              150,
              scrollable: find.byType(Scrollable).first,
            );
            await tester.pumpAndSettle();
            expect(find.text('Submit Attendance'), findsOneWidget);
            expect(tester.takeException(), null);
            if (reviewDirectory.isNotEmpty) {
              await tester.runAsync(() async {
                final render =
                    boundary.currentContext!.findRenderObject()!
                        as RenderRepaintBoundary;
                final image = await render.toImage();
                final bytes = await image.toByteData(
                  format: ui.ImageByteFormat.png,
                );
                await File(
                  '$reviewDirectory/attendance-mobile-${size.width.toInt()}.png',
                ).writeAsBytes(bytes!.buffer.asUint8List());
                image.dispose();
              });
            }
          }
        },
        () => MockClient((request) async {
          if (request.url.path.endsWith('/rules')) {
            return http.Response(
              '{"revision":1,"start_date":"1900-01-01"}',
              200,
            );
          }
          if (request.url.path.contains('/students/')) {
            return http.Response(jsonEncode(roster), 200);
          }
          return http.Response('[]', 200);
        }),
      );
    },
  );
}
