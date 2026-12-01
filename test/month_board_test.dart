import 'package:flutter_test/flutter_test.dart';
import 'package:goreecloud_calendar/caldav.dart';
import 'package:goreecloud_calendar/month_board.dart';

CalendarEvent e(String uid, int start, int end) => CalendarEvent(
    Uri.parse('https://example.test/$uid.ics'),
    '"v1"',
    CalendarEvent.build(
        uid: uid,
        title: uid,
        start: DateTime(2026, 12, start),
        end: DateTime(2026, 12, end),
        allDay: true));
void main() {
  test('all-day exclusive end and spans use contiguous cells', () {
    final board = layoutWeek([e('trip', 1, 4)], DateTime(2026, 11, 29));
    expect(board.bars.single.first, 2);
    expect(board.bars.single.last, 4);
    expect(board.counts, [0, 0, 1, 1, 1, 0, 0]);
  });
  test('overlapping events use distinct lanes and overflow is counted', () {
    final board = layoutWeek(
        [e('a', 1, 3), e('b', 1, 4), e('c', 1, 2), e('d', 1, 2)],
        DateTime(2026, 11, 29));
    expect(board.bars.length, 3);
    expect(board.bars.map((x) => x.lane).toSet().length, 3);
    expect(board.counts[2], 4);
    expect(board.hidden[2], 1);
  });
  test('cross-week bars clip to week edges', () {
    final board = layoutWeek([e('trip', 1, 13)], DateTime(2026, 12, 6));
    expect(board.bars.single.first, 0);
    expect(board.bars.single.last, 6);
  });
}
