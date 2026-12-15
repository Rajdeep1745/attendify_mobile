import 'dart:convert';
import 'dart:async';

import '../services/attendance_draft_store.dart';

import 'package:flutter/material.dart';

import '../services/attendance_service.dart';
import '../widgets/app_loading_view.dart';
import '../widgets/recorded_class_date_picker.dart';

class ManualAttendanceScreen extends StatefulWidget {
  final String subjectId;
  final String subjectName;

  const ManualAttendanceScreen({
    super.key,
    required this.subjectId,
    required this.subjectName,
  });

  @override
  State<ManualAttendanceScreen> createState() => _ManualAttendanceScreenState();
}

class _ManualAttendanceScreenState extends State<ManualAttendanceScreen> {
  List students = [];
  DateTime selectedDate = DateTime.now();
  String get date => classDateKey(selectedDate);

  Map<String, bool> attendanceMap = {};

  bool isLoading = true;
  bool isSubmitting = false;
  String? loadError;
  Set<String> recordedClassDates = {};
  String? classDatesError;

  AttendanceDraftStore? _drafts;
  Map<String, dynamic>? _rules;
  bool _restoredDate = false;
  bool _hasDraft = false;
  String? _draftNotice;
  String? _storageError;
  int _loadVersion = 0;

  String? get _boundaryError {
    final start = _rules?['start_date'] as String?;
    if (start == null) {
      return 'The admin must save the semester start month before attendance can be submitted.';
    }
    if (date.compareTo(start) < 0) return 'Attendance cannot be before $start.';
    return null;
  }

  bool get _canEdit =>
      !isLoading && !isSubmitting && _rules != null && _boundaryError == null;

  @override
  void initState() {
    super.initState();
    fetchStudents();
  }

  Future<void> fetchStudents() async {
    final version = ++_loadVersion;
    final loadingTimer = MinimumLoadingTimer();
    setState(() {
      isLoading = true;
      loadError = null;
    });
    try {
      _drafts ??= await AttendanceDraftStore.forSubject(widget.subjectId);
      if (!mounted || version != _loadVersion) return;
      final latest = _drafts!.latest(date: _restoredDate ? date : null);
      if (!_restoredDate) {
        _restoredDate = true;
        if (latest != null) selectedDate = DateTime.parse(latest.date);
      }
      Map<String, dynamic> rules;
      String? notice;
      try {
        rules = await AttendanceService.getRules(widget.subjectId);
      } catch (_) {
        if (latest == null) rethrow;
        rules = {'revision': latest.revision, 'start_date': latest.startDate};
        notice =
            'Connection unavailable. Your local draft is restored; retry when connected.';
      }
      final draft = _drafts!.latest(
        date: date,
        revision: rules['revision'] as int,
      );
      List data;
      try {
        data = await AttendanceService.fetchStudents(widget.subjectId);
      } catch (_) {
        if (draft == null) rethrow;
        data = draft.roster;
        notice = 'Using the locally saved roster. Reconnect before submitting.';
      }
      List daily = [];
      if (draft == null &&
          rules['start_date'] != null &&
          date.compareTo(rules['start_date']) >= 0) {
        daily = await AttendanceService.getDailyAttendance(
          widget.subjectId,
          date,
        );
      }
      Set<String> classDates = {};
      String? datesError;
      try {
        classDates = await AttendanceService.getRecordedClassDates(
          widget.subjectId,
        );
      } catch (_) {
        datesError = 'Recorded class dates could not load.';
      }
      if (latest != null && latest.revision != rules['revision']) {
        notice =
            'A saved draft belongs to an earlier semester and has not been applied to this cohort.';
      }
      await loadingTimer.wait();
      if (!mounted || version != _loadVersion) return;
      final existing = {
        for (final row in daily)
          row['studentId'].toString(): row['present'] == true,
      };
      setState(() {
        students = data;
        _rules = rules;
        _hasDraft = draft != null;
        _draftNotice = notice;
        recordedClassDates = classDates;
        classDatesError = datesError;
        attendanceMap = {
          for (final student in data)
            student['id'].toString(): draft != null
                ? draft.marks[student['id'].toString()] == true
                : existing[student['id'].toString()] ?? false,
        };
        isLoading = false;
      });
    } catch (error) {
      await loadingTimer.wait();
      if (!mounted || version != _loadVersion) return;
      setState(() {
        isLoading = false;
        loadError =
            'Could not load attendance. ${error.toString().replaceFirst('Exception: ', '')}';
      });
    }
  }

  Future<AttendanceDraft?> _persistDraft() async {
    try {
      final draft = await _drafts!.save(
        date: date,
        revision: _rules!['revision'] as int,
        startDate: _rules!['start_date'] as String?,
        roster: students,
        marks: attendanceMap,
      );
      if (mounted) {
        setState(() {
          _hasDraft = true;
          _storageError = null;
        });
      }
      return draft;
    } catch (_) {
      if (mounted) {
        setState(
          () => _storageError =
              'Local storage is unavailable. Keep this screen open until attendance is submitted.',
        );
      }
      return null;
    }
  }

  void _updateMarks(Map<String, bool> marks) {
    if (!_canEdit) return;
    setState(() => attendanceMap = marks);
    unawaited(_persistDraft());
  }

  Future<void> pickAttendanceDate() async {
    if (isLoading || isSubmitting) return;
    final firstDate = DateTime.tryParse(
      _rules?['start_date']?.toString() ?? '',
    );
    if (firstDate == null || firstDate.isAfter(DateTime.now())) return;
    final picked = await showRecordedClassDatePicker(
      context: context,
      initialDate: selectedDate,
      firstDate: firstDate,
      recordedDates: recordedClassDates,
      highlightsError: classDatesError,
    );
    if (picked == null || !mounted) return;
    setState(() => selectedDate = picked);
    await fetchStudents();
  }

  Future<void> submitAttendance() async {
    if (!_canEdit || students.isEmpty) return;
    setState(() => isSubmitting = true);
    try {
      final draft = await _persistDraft();
      final records = students
          .map(
            (student) => <String, dynamic>{
              'student_id': student['id'].toString(),
              'present': attendanceMap[student['id'].toString()] == true,
            },
          )
          .toList();
      await AttendanceService.markManualAttendance(
        widget.subjectId,
        records,
        date: date,
        termRevision: _rules!['revision'] as int,
      );
      // Only a successful server acknowledgement may clear a pending draft.
      if (draft != null) {
        try {
          await _drafts!.clear(draft);
        } catch (_) {
          if (mounted) {
            setState(
              () => _storageError =
                  'Attendance was submitted, but the local draft could not be cleared.',
            );
          }
        }
      }
      if (!mounted) return;
      setState(() => _hasDraft = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Attendance submitted successfully')),
      );
      Navigator.pop(context, true);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '$error Your marks are kept; retry without taking attendance again.',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => isSubmitting = false);
    }
  }

  ImageProvider? _avatarProvider(dynamic avatar) {
    if (avatar == null) {
      return null;
    }

    final value = avatar.toString().trim();

    if (value.isEmpty) {
      return null;
    }

    if (value.startsWith("http://") || value.startsWith("https://")) {
      return NetworkImage(value);
    }

    try {
      final base64Value = value.contains(",") ? value.split(",").last : value;

      return MemoryImage(base64Decode(base64Value));
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xffF6F7FB),

      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: Colors.black,
        elevation: 0,
        surfaceTintColor: Colors.white,
        titleSpacing: 0,
        title: Text(
          "Manual Attendance",
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
        ),
      ),

      body: Stack(
        children: [
          if (isLoading)
            const AppLoadingView(message: 'Loading student attendance…')
          else if (loadError != null)
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(loadError!),
                  TextButton(
                    onPressed: fetchStudents,
                    child: const Text('Retry'),
                  ),
                ],
              ),
            )
          else
            Column(
              children: [
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
                    children: [
                      _subjectHeader(),
                      const SizedBox(height: 16),
                      OutlinedButton.icon(
                        onPressed: isSubmitting || isLoading
                            ? null
                            : pickAttendanceDate,
                        icon: const Icon(Icons.calendar_month_outlined),
                        label: Text('Attendance date: $date'),
                      ),
                      const Padding(
                        padding: EdgeInsets.only(top: 8),
                        child: Text(
                          'Choose a past date to record or edit that class attendance.',
                        ),
                      ),

                      if (_hasDraft)
                        _notice(
                          'Draft saved on this device. It will remain until submission succeeds.',
                        ),
                      if (_draftNotice != null)
                        _notice(_draftNotice!, retry: true),
                      if (_storageError != null) _notice(_storageError!),
                      if (_boundaryError != null) _notice(_boundaryError!),
                      const SizedBox(height: 18),

                      _bulkActions(),

                      const SizedBox(height: 22),

                      _sectionHeader(),

                      const SizedBox(height: 10),

                      if (students.isEmpty)
                        _emptyState()
                      else
                        ...students.map(_studentCard),
                    ],
                  ),
                ),

                _submitButton(),
              ],
            ),
          if (isSubmitting)
            const Positioned.fill(
              child: AppLoadingView(
                message: 'Saving attendance and refreshing…',
                overlay: true,
              ),
            ),
        ],
      ),
    );
  }

  // =========================================================
  // SUBJECT HEADER
  // =========================================================

  Widget _subjectHeader() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xff5B45D9), Color(0xff8068F2)],
        ),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: Colors.deepPurple.withValues(alpha: 0.20),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(16),
            ),
            child: const Icon(
              Icons.fact_check_rounded,
              color: Colors.white,
              size: 27,
            ),
          ),

          const SizedBox(width: 14),

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  "Mark Attendance",
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),

                const SizedBox(height: 4),

                Text(
                  widget.subjectName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // =========================================================
  // BULK ACTIONS
  // =========================================================

  Widget _bulkActions() {
    return Row(
      children: [
        Expanded(
          child: _actionButton(
            title: "Mark All Present",
            icon: Icons.check_circle_outline_rounded,
            color: Colors.green,
            background: const Color(0xffE8F8EE),
            onTap: _markAllPresent,
          ),
        ),

        const SizedBox(width: 12),

        Expanded(
          child: _actionButton(
            title: "Mark All Absent",
            icon: Icons.cancel_outlined,
            color: Colors.red,
            background: const Color(0xffffeeee),
            onTap: _markAllAbsent,
          ),
        ),
      ],
    );
  }

  Widget _actionButton({
    required String title,
    required IconData icon,
    required Color color,
    required Color background,
    required VoidCallback onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: _canEdit ? onTap : null,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: Colors.grey.shade100),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.025),
              blurRadius: 12,
              offset: const Offset(0, 5),
            ),
          ],
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: background,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: color, size: 19),
            ),

            const SizedBox(width: 8),

            Flexible(
              child: Text(
                title,
                maxLines: 2,
                textAlign: TextAlign.center,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: color,
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _markAllPresent() => _updateMarks({
    for (final student in students) student['id'].toString(): true,
  });

  void _markAllAbsent() => _updateMarks({
    for (final student in students) student['id'].toString(): false,
  });

  // =========================================================
  // STUDENTS
  // =========================================================

  Widget _sectionHeader() {
    return const Text(
      "Students",
      style: TextStyle(
        fontSize: 19,
        fontWeight: FontWeight.bold,
        letterSpacing: -0.2,
      ),
    );
  }

  Widget _studentCard(dynamic student) {
    final id = student['id'].toString();

    final isPresent = attendanceMap[id] ?? false;

    final avatarProvider = _avatarProvider(student['avatar']);

    final accent = isPresent ? Colors.green : Colors.red;

    final background = isPresent
        ? const Color(0xffF3FBF5)
        : const Color(0xffFFF5F5);

    return GestureDetector(
      onTap: _canEdit
          ? () => _updateMarks({...attendanceMap, id: !isPresent})
          : null,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isPresent
                ? const Color(0xffD9F1DE)
                : const Color(0xffffdddd),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.025),
              blurRadius: 12,
              offset: const Offset(0, 5),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 5,
              height: 55,
              decoration: BoxDecoration(
                color: accent,
                borderRadius: BorderRadius.circular(10),
              ),
            ),

            const SizedBox(width: 12),

            CircleAvatar(
              radius: 25,
              backgroundColor: background,
              backgroundImage: avatarProvider,
              child: avatarProvider == null
                  ? Icon(Icons.person_rounded, color: accent)
                  : null,
            ),

            const SizedBox(width: 12),

            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    student['name']?.toString() ?? "Student",
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                    ),
                  ),

                  const SizedBox(height: 4),

                  Text(
                    "Roll: ${student['roll'] ?? '-'}",
                    style: TextStyle(
                      color: Colors.grey.shade500,
                      fontSize: 11.5,
                    ),
                  ),
                ],
              ),
            ),

            AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: accent,
                      shape: BoxShape.circle,
                    ),
                  ),

                  const SizedBox(width: 6),

                  Text(
                    isPresent ? "Present" : "Absent",
                    style: TextStyle(
                      color: accent,
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _notice(String text, {bool retry = false}) => Semantics(
    liveRegion: true,
    child: Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xffEEEAFE),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(text),
          if (retry)
            TextButton(
              onPressed: isSubmitting ? null : fetchStudents,
              child: const Text('Retry connection'),
            ),
        ],
      ),
    ),
  );

  // =========================================================
  // EMPTY
  // =========================================================

  Widget _emptyState() {
    return Container(
      padding: const EdgeInsets.all(25),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        children: [
          Container(
            width: 60,
            height: 60,
            decoration: BoxDecoration(
              color: const Color(0xffEEEAFE),
              borderRadius: BorderRadius.circular(18),
            ),
            child: const Icon(
              Icons.groups_outlined,
              color: Colors.deepPurple,
              size: 30,
            ),
          ),

          const SizedBox(height: 13),

          const Text(
            "No students found",
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
          ),
        ],
      ),
    );
  }

  // =========================================================
  // SUBMIT
  // =========================================================

  Widget _submitButton() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 18,
            offset: const Offset(0, -5),
          ),
        ],
      ),
      child: SizedBox(
        width: double.infinity,
        height: 56,
        child: ElevatedButton(
          onPressed: _canEdit && students.isNotEmpty ? submitAttendance : null,
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.deepPurple,
            disabledBackgroundColor: Colors.deepPurple.withValues(alpha: 0.55),
            foregroundColor: Colors.white,
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
            ),
          ),
          child: isSubmitting
              ? const Text('Saving…')
              : const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.check_circle_rounded, size: 21),
                    SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        "Submit Attendance",
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}
