import 'package:flutter_test/flutter_test.dart';
import 'package:zeta/utils/date_time_utils.dart';

void main() {
  group('DateTimeUtils.formatTaskTime', () {
    test('omits zero minutes and normalizes spacing and period', () {
      expect(DateTimeUtils.formatTaskTime('01:00PM'), '1 PM');
      expect(DateTimeUtils.formatTaskTime('11:00 PM'), '11 PM');
      expect(DateTimeUtils.formatTaskTime('01:30pm'), '1:30 PM');
    });

    test('keeps unrecognized time strings unchanged apart from trimming', () {
      expect(DateTimeUtils.formatTaskTime('  13:00  '), '13:00');
    });
  });

  test('task-list dates use compact time for due-today tasks', () {
    expect(
      DateTimeUtils.formatTaskListDate(
        dueDate: 'Today',
        hasTime: true,
        dueTime: '01:00PM',
      ),
      '1 PM',
    );
  });
}
