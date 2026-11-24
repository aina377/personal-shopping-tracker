import 'package:flutter/cupertino.dart'
    show
        CupertinoDatePicker,
        CupertinoDatePickerMode,
        CupertinoTheme,
        CupertinoThemeData,
        CupertinoTextThemeData;
import 'package:flutter/material.dart';

import '../utils/expense_format.dart';

/// Returns the current local time. Screens take one so tests can replace it
/// with a fixed time; the app always uses [DateTime.now].
typedef Clock = DateTime Function();

/// Purchase date and optional time, shared by Add Expense, Edit Expense
/// (UCD006, UCD009) and the Scan Receipt review (UCD007).
///
/// The date can never be in the future. The time is optional and is switched
/// on and off with the icon inside the Time box:
///
/// * Time off ("Time not recorded"): the add-time icon, or a tap anywhere on
///   the box, opens the wheel picker on the last chosen time or the current
///   time. Done turns the time on; Cancel leaves it off.
/// * Time on (for example "7:23 PM"): the remove-time icon turns it off at
///   once, so the expense is saved without a time instead of an invented
///   00:00. A tap on the rest of the box opens the wheel picker.
class PurchaseDateTimeField extends StatefulWidget {
  const PurchaseDateTimeField({
    required this.date,
    required this.time,
    required this.onDateChanged,
    required this.onTimeChanged,
    this.enabled = true,
    this.clock = DateTime.now,
    super.key,
  });

  /// Only the year, month and day are used.
  final DateTime date;

  /// Null when no time is recorded.
  final TimeOfDay? time;
  final ValueChanged<DateTime> onDateChanged;
  final ValueChanged<TimeOfDay?> onTimeChanged;
  final bool enabled;
  final Clock clock;

  static const Color _primary = Color(0xFF547A65);
  static const Color _border = Color(0xFFE0E5DE);

  /// Tooltips, also read out by screen readers.
  static const String addTimeLabel = 'Add time';
  static const String removeTimeLabel = 'Remove time';

  /// True when [day] at [time] is later than [now].
  static bool isFuture(DateTime day, TimeOfDay time, {required DateTime now}) {
    return combine(day, time).isAfter(now);
  }

  /// [day] at [time], or midnight of [day] when [time] is null.
  static DateTime combine(DateTime day, TimeOfDay? time) {
    return time == null
        ? DateTime(day.year, day.month, day.day)
        : DateTime(day.year, day.month, day.day, time.hour, time.minute);
  }

  static String formatDate(DateTime date) => formatExpenseDate(date);

  /// 12-hour time with AM/PM, for example "7:23 PM".
  static String formatTime(TimeOfDay time) =>
      formatClock12(time.hour, time.minute);

  @override
  State<PurchaseDateTimeField> createState() => _PurchaseDateTimeFieldState();
}

class _PurchaseDateTimeFieldState extends State<PurchaseDateTimeField> {
  /// The last time shown in the box, so turning the time back on starts
  /// from it instead of jumping to now.
  TimeOfDay? _lastTime;

  @override
  void initState() {
    super.initState();
    _lastTime = widget.time;
  }

  @override
  void didUpdateWidget(PurchaseDateTimeField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.time != null) _lastTime = widget.time;
  }

  Future<void> _pickDate() async {
    final now = widget.clock();
    final today = DateTime(now.year, now.month, now.day);
    final current = DateTime(
      widget.date.year,
      widget.date.month,
      widget.date.day,
    );
    final picked = await showDatePicker(
      context: context,
      // Opens on the date shown in the box.
      initialDate: current.isAfter(today) ? today : current,
      currentDate: today,
      firstDate: DateTime(now.year - 5),
      // A purchase cannot be recorded in the future.
      lastDate: today,
      helpText: 'Purchase date',
    );
    if (picked == null) return;

    widget.onDateChanged(picked);

    // Moving to today can turn the chosen time into a future time.
    final selectedTime = widget.time;
    final latest = widget.clock();
    if (selectedTime != null &&
        PurchaseDateTimeField.isFuture(picked, selectedTime, now: latest)) {
      widget.onTimeChanged(TimeOfDay.fromDateTime(latest));
    }
  }

  /// Opens the wheel picker. With the time off, it starts on the last chosen
  /// time (or now) and only turns the time on when Done is pressed.
  Future<void> _pickTime() async {
    final now = widget.clock();
    final day = widget.date;
    var start = widget.time ?? _lastTime ?? TimeOfDay.fromDateTime(now);
    if (PurchaseDateTimeField.isFuture(day, start, now: now)) {
      start = TimeOfDay.fromDateTime(now);
    }

    final picked = await showModalBottomSheet<TimeOfDay>(
      context: context,
      useSafeArea: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) => _TimeWheelSheet(
        initial: DateTime(
          day.year,
          day.month,
          day.day,
          start.hour,
          start.minute,
        ),
      ),
    );
    if (picked == null || !mounted) return;

    if (PurchaseDateTimeField.isFuture(day, picked, now: widget.clock())) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('The purchase time cannot be in the future.'),
        ),
      );
      return;
    }
    _lastTime = picked;
    widget.onTimeChanged(picked);
  }

  void _removeTime() {
    if (widget.time != null) _lastTime = widget.time;
    widget.onTimeChanged(null);
  }

  @override
  Widget build(BuildContext context) {
    final selectedTime = widget.time;
    final hasTime = selectedTime != null;

    return Row(
      children: [
        Expanded(
          child: _PickerTile(
            leading: const _TileIcon(icon: Icons.calendar_today_outlined),
            label: 'Date',
            value: PurchaseDateTimeField.formatDate(widget.date),
            enabled: widget.enabled,
            onTap: _pickDate,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _PickerTile(
            leading: IconButton(
              // The icon is the on / off switch for the time; there is no
              // separate text button.
              tooltip: hasTime
                  ? PurchaseDateTimeField.removeTimeLabel
                  : PurchaseDateTimeField.addTimeLabel,
              onPressed: widget.enabled
                  ? (hasTime ? _removeTime : _pickTime)
                  : null,
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              color: PurchaseDateTimeField._primary,
              icon: Icon(
                hasTime ? Icons.timer_off_outlined : Icons.alarm_add_outlined,
                size: 22,
              ),
            ),
            label: 'Time',
            value: hasTime
                ? PurchaseDateTimeField.formatTime(selectedTime)
                : timeNotRecordedLabel,
            muted: !hasTime,
            enabled: widget.enabled,
            onTap: _pickTime,
          ),
        ),
      ],
    );
  }
}

/// A plain icon sized like the time toggle, so both boxes line up.
class _TileIcon extends StatelessWidget {
  const _TileIcon({required this.icon});

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 48,
      height: 48,
      child: Icon(icon, size: 20, color: PurchaseDateTimeField._primary),
    );
  }
}

class _PickerTile extends StatelessWidget {
  const _PickerTile({
    required this.leading,
    required this.label,
    required this.value,
    required this.onTap,
    required this.enabled,
    this.muted = false,
  });

  final Widget leading;
  final String label;
  final String value;
  final VoidCallback onTap;
  final bool enabled;
  final bool muted;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.fromLTRB(2, 6, 10, 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: PurchaseDateTimeField._border),
          ),
          child: Row(
            children: [
              leading,
              const SizedBox(width: 4),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: const TextStyle(color: Colors.grey, fontSize: 12),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      value,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: muted ? Colors.grey : null,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Modal sheet with hour, minute and AM/PM wheels (12-hour clock) and Cancel /
/// Done buttons. Pops the chosen [TimeOfDay], or null when cancelled.
class _TimeWheelSheet extends StatefulWidget {
  const _TimeWheelSheet({required this.initial});

  final DateTime initial;

  @override
  State<_TimeWheelSheet> createState() => _TimeWheelSheetState();
}

class _TimeWheelSheetState extends State<_TimeWheelSheet> {
  late DateTime _selected = widget.initial;

  @override
  Widget build(BuildContext context) {
    const primary = PurchaseDateTimeField._primary;

    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
            child: Row(
              children: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  style: TextButton.styleFrom(
                    foregroundColor: Colors.grey[700],
                  ),
                  child: const Text('Cancel'),
                ),
                const Expanded(
                  child: Text(
                    'Purchase time',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                  ),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(
                    context,
                    TimeOfDay(hour: _selected.hour, minute: _selected.minute),
                  ),
                  style: TextButton.styleFrom(foregroundColor: primary),
                  child: const Text(
                    'Done',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
          ),
          SizedBox(
            height: 216,
            child: CupertinoTheme(
              data: const CupertinoThemeData(
                brightness: Brightness.light,
                primaryColor: primary,
                textTheme: CupertinoTextThemeData(
                  dateTimePickerTextStyle: TextStyle(
                    color: Color(0xFF1F2A24),
                    fontSize: 22,
                  ),
                ),
              ),
              child: CupertinoDatePicker(
                mode: CupertinoDatePickerMode.time,
                use24hFormat: false,
                initialDateTime: widget.initial,
                backgroundColor: Colors.white,
                onDateTimeChanged: (value) => _selected = value,
              ),
            ),
          ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }
}
