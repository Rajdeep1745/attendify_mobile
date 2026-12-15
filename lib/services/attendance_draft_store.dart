import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../core/constants.dart';

class AttendanceDraft {
  final String key;
  final String id;
  final String date;
  final int revision;
  final String? startDate;
  final List<Map<String, dynamic>> roster;
  final Map<String, bool> marks;
  final int updatedAt;

  AttendanceDraft({
    required this.key,
    required this.id,
    required this.date,
    required this.revision,
    required this.startDate,
    required this.roster,
    required this.marks,
    required this.updatedAt,
  });
}

class AttendanceDraftStore {
  static final Map<String, Future<void>> _queues = {};
  static int _lastWrite = 0;
  final SharedPreferences _prefs;
  final String _prefix;
  AttendanceDraftStore._(this._prefs, this._prefix);

  static Future<AttendanceDraftStore> forSubject(String subjectId) async {
    final prefs = await SharedPreferences.getInstance();
    String? teacherId;
    try {
      final payload = prefs.getString('token')!.split('.')[1];
      teacherId = jsonDecode(
        utf8.decode(base64Url.decode(base64Url.normalize(payload))),
      )['id']?.toString();
    } catch (_) {
      try {
        teacherId = jsonDecode(
          prefs.getString('user') ?? '{}',
        )['id']?.toString();
      } catch (_) {
        /* No cached identity. */
      }
    }
    if (teacherId == null || teacherId.isEmpty) {
      throw StateError('Sign in again to recover attendance drafts.');
    }
    return AttendanceDraftStore._(
      prefs,
      'attendify.attendance.v1:${Uri.encodeComponent(jsonEncode([baseUrl, teacherId, subjectId]))}:',
    );
  }

  AttendanceDraft? latest({String? date, int? revision}) {
    final drafts = <AttendanceDraft>[];
    for (final key in _prefs.getKeys().where(
      (key) => key.startsWith(_prefix),
    )) {
      try {
        final data = jsonDecode(_prefs.getString(key)!);
        if (data['version'] != 1 ||
            data['revision'] is! int ||
            data['marks'] is! Map ||
            data['roster'] is! List) {
          continue;
        }
        if (date != null && data['date'] != date) continue;
        if (revision != null && data['revision'] != revision) continue;
        drafts.add(
          AttendanceDraft(
            key: key,
            id: data['id'],
            date: data['date'],
            revision: data['revision'],
            startDate: data['start_date'],
            roster: List<Map<String, dynamic>>.from(data['roster']),
            marks: Map<String, bool>.from(data['marks']),
            updatedAt: data['updatedAt'],
          ),
        );
      } catch (_) {
        // A corrupt entry must not prevent recovery of other drafts.
      }
    }
    drafts.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return drafts.firstOrNull;
  }

  Future<void> _enqueue(Future<void> Function() action) {
    final next = (_queues[_prefix] ?? Future<void>.value())
        .catchError((Object _) {})
        .then((_) => action());
    _queues[_prefix] = next;
    return next;
  }

  Future<AttendanceDraft> save({
    required String date,
    required int revision,
    required String? startDate,
    required List roster,
    required Map<String, bool> marks,
  }) async {
    // Distinguish rapid edits even when the clock has not advanced.
    final clock = DateTime.now().microsecondsSinceEpoch;
    final timestamp = clock > _lastWrite ? clock : _lastWrite + 1;
    _lastWrite = timestamp;
    final key = '$_prefix$revision:$date';
    final data = <String, dynamic>{
      'version': 1,
      'id': timestamp.toString(),
      'date': date,
      'revision': revision,
      'start_date': startDate,
      'updatedAt': timestamp,
      'roster': roster
          .map(
            (student) => <String, dynamic>{
              'id': student['id'].toString(),
              'name': student['name'],
              'roll': student['roll'],
            },
          )
          .toList(),
      'marks': Map<String, bool>.from(marks),
    };
    await _enqueue(() async {
      if (!await _prefs.setString(key, jsonEncode(data))) {
        throw StateError('Local draft storage failed.');
      }
    });
    return AttendanceDraft(
      key: key,
      id: data['id'],
      date: date,
      revision: revision,
      startDate: startDate,
      roster: List<Map<String, dynamic>>.from(data['roster']),
      marks: Map<String, bool>.from(data['marks']),
      updatedAt: timestamp,
    );
  }

  Future<void> clear(AttendanceDraft draft) => _enqueue(() async {
    final value = _prefs.getString(draft.key);
    if (value != null && jsonDecode(value)['id'] == draft.id) {
      if (!await _prefs.remove(draft.key)) {
        throw StateError('Could not clear the submitted draft.');
      }
    }
  });
}
