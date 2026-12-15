import 'package:flutter/material.dart';

String classDateKey(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

Future<DateTime?> showRecordedClassDatePicker({
  required BuildContext context,
  required DateTime initialDate,
  required Set<String> recordedDates,
  String? highlightsError,
  DateTime? firstDate,
}) {
  return showDialog<DateTime>(
    context: context,
    builder: (_) => RecordedClassDatePicker(
      initialDate: initialDate,
      recordedDates: recordedDates,
      highlightsError: highlightsError,
      firstDate: firstDate,
    ),
  );
}

class RecordedClassDatePicker extends StatefulWidget {
  final DateTime initialDate;
  final Set<String> recordedDates;
  final String? highlightsError;
  final DateTime? firstDate;
  const RecordedClassDatePicker({
    super.key,
    required this.initialDate,
    required this.recordedDates,
    this.highlightsError,
    this.firstDate,
  });
  @override
  State<RecordedClassDatePicker> createState() =>
      _RecordedClassDatePickerState();
}

class _RecordedClassDatePickerState extends State<RecordedClassDatePicker> {
  late DateTime selected;
  late DateTime month;
  @override
  void initState() {
    super.initState();
    selected = DateUtils.dateOnly(widget.initialDate);
    if (widget.firstDate != null && selected.isBefore(widget.firstDate!)) {
      selected = DateUtils.dateOnly(widget.firstDate!);
    }
    month = DateTime(selected.year, selected.month);
  }

  Future<void> enterDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: selected,
      firstDate: widget.firstDate ?? DateTime(1900),
      lastDate: DateTime.now(),
      initialEntryMode: DatePickerEntryMode.inputOnly,
    );
    if (picked != null && mounted) Navigator.of(context).pop(picked);
  }

  @override
  Widget build(BuildContext context) {
    final local = MaterialLocalizations.of(context);
    final colors = Theme.of(context).colorScheme;
    final today = DateUtils.dateOnly(DateTime.now());
    final startOffset = (month.weekday % 7 - local.firstDayOfWeekIndex + 7) % 7;
    final days = DateUtils.getDaysInMonth(month.year, month.month);
    final weeks = ((startOffset + days) / 7).ceil();
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 24),
      child: SizedBox(
        width: 360,
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Attendance date',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Enter date',
                      onPressed: enterDate,
                      icon: const Icon(Icons.edit_calendar_outlined),
                    ),
                  ],
                ),
                Row(
                  children: [
                    IconButton(
                      tooltip: 'Previous month',
                      onPressed:
                          month.isAfter(
                            DateTime(
                              (widget.firstDate ?? DateTime(1900)).year,
                              (widget.firstDate ?? DateTime(1900)).month,
                            ),
                          )
                          ? () => setState(
                              () =>
                                  month = DateTime(month.year, month.month - 1),
                            )
                          : null,
                      icon: const Icon(Icons.chevron_left),
                    ),
                    Expanded(
                      child: TextButton(
                        onPressed: enterDate,
                        child: Text(
                          local.formatMonthYear(month),
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Next month',
                      onPressed:
                          month.isBefore(DateTime(today.year, today.month))
                          ? () => setState(
                              () =>
                                  month = DateTime(month.year, month.month + 1),
                            )
                          : null,
                      icon: const Icon(Icons.chevron_right),
                    ),
                  ],
                ),
                Row(
                  children: List.generate(
                    7,
                    (index) => Expanded(
                      child: Center(
                        child: Text(
                          local.narrowWeekdays[(index +
                                  local.firstDayOfWeekIndex) %
                              7],
                          style: TextStyle(color: colors.onSurfaceVariant),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                GridView.count(
                  crossAxisCount: 7,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  childAspectRatio: 0.95,
                  children: List.generate(weeks * 7, (index) {
                    final day = index - startOffset + 1;
                    if (day < 1 || day > days) return const SizedBox.shrink();
                    final date = DateTime(month.year, month.month, day);
                    final recorded = widget.recordedDates.contains(
                      classDateKey(date),
                    );
                    final isSelected = DateUtils.isSameDay(date, selected);
                    final enabled =
                        !date.isAfter(today) &&
                        (widget.firstDate == null ||
                            !date.isBefore(
                              DateUtils.dateOnly(widget.firstDate!),
                            ));
                    return Padding(
                      padding: EdgeInsets.zero,
                      child: Semantics(
                        label:
                            '${local.formatFullDate(date)}${recorded ? ', class recorded' : ''}',
                        button: true,
                        selected: isSelected,
                        enabled: enabled,
                        child: ExcludeSemantics(
                          child: TextButton(
                            key: ValueKey('class-day-${classDateKey(date)}'),
                            onPressed: enabled
                                ? () => setState(() => selected = date)
                                : null,
                            style: TextButton.styleFrom(
                              padding: EdgeInsets.zero,
                              minimumSize: const Size(40, 44),
                              backgroundColor: isSelected
                                  ? colors.primary
                                  : recorded
                                  ? colors.primaryContainer
                                  : null,
                              foregroundColor: isSelected
                                  ? colors.onPrimary
                                  : colors.onSurface,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  '$day',
                                  style: TextStyle(
                                    fontWeight: recorded
                                        ? FontWeight.bold
                                        : FontWeight.normal,
                                  ),
                                ),
                                if (recorded)
                                  Container(
                                    key: ValueKey(
                                      'recorded-class-${classDateKey(date)}',
                                    ),
                                    width: 4,
                                    height: 4,
                                    margin: const EdgeInsets.only(top: 2),
                                    decoration: BoxDecoration(
                                      color: isSelected
                                          ? colors.onPrimary
                                          : colors.primary,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  }),
                ),
                const SizedBox(height: 12),
                if (widget.highlightsError != null)
                  Text(
                    'Class-date highlights are unavailable. You can still choose a date.',
                    style: TextStyle(color: colors.error, fontSize: 12),
                  )
                else
                  Row(
                    children: [
                      Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          color: colors.primary,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text(
                          'Marked dates have recorded attendance.',
                          style: TextStyle(fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: Text(local.cancelButtonLabel),
                    ),
                    TextButton(
                      onPressed: () => Navigator.of(context).pop(selected),
                      child: Text(local.okButtonLabel),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
