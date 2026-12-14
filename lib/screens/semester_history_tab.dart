import 'package:flutter/material.dart';
import '../services/semester_history_service.dart';

class SemesterHistoryTab extends StatefulWidget {
  final Future<Map<String, dynamic>> Function()? loader;

  const SemesterHistoryTab({super.key, this.loader});

  @override
  State<SemesterHistoryTab> createState() => _SemesterHistoryTabState();
}

class _SemesterHistoryTabState extends State<SemesterHistoryTab> {
  late Future<Map<String, dynamic>> _history;
  int? _semester;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    _history = (widget.loader ?? SemesterHistoryService.load)();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Map<String, dynamic>>(
      future: _history,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Unable to load semester history.'),
                TextButton(
                  onPressed: () => setState(_reload),
                  child: const Text('Retry'),
                ),
              ],
            ),
          );
        }
        final data = snapshot.data!;
        final records = List<Map<String, dynamic>>.from(data['history'] ?? []);
        final semesters =
            records.map((r) => r['semester'] as int).toSet().toList()..sort();
        final filtered = records
            .where((r) => _semester == null || r['semester'] == _semester)
            .toList();
        return RefreshIndicator(
          onRefresh: () async {
            setState(_reload);
            await _history;
          },
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(20),
            children: [
              const Align(
                alignment: Alignment.centerLeft,
                child: Chip(
                  avatar: Icon(Icons.school_outlined, size: 20),
                  label: Text('Passed'),
                ),
              ),
              Text(
                'Semester attendance history',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 8),
              Text(
                '${data['program']} · Attendance totals by semester and subject.',
              ),
              const SizedBox(height: 20),
              DropdownButtonFormField<int>(
                initialValue: _semester,
                decoration: const InputDecoration(
                  labelText: 'Semester',
                  border: OutlineInputBorder(),
                ),
                items: [
                  const DropdownMenuItem<int>(
                    value: null,
                    child: Text('All semesters'),
                  ),
                  ...semesters.map(
                    (s) =>
                        DropdownMenuItem(value: s, child: Text('Semester $s')),
                  ),
                ],
                onChanged: (value) => setState(() => _semester = value),
              ),
              const SizedBox(height: 16),
              if (filtered.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Text('No archived attendance is available.'),
                ),
              ...filtered.map(
                (row) => Card(
                  margin: const EdgeInsets.only(bottom: 12),
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Semester ${row['semester']}',
                          style: Theme.of(context).textTheme.labelLarge,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '${row['subject_name']}',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          '${row['attended_classes']} / ${row['total_classes']} classes · ${row['percentage']}%',
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
