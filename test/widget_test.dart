import 'package:flutter_test/flutter_test.dart';
import 'package:goreecloud_calendar/main.dart';

void main() {
  testWidgets('login is the initial screen', (tester) async {
    await tester.pumpWidget(const CalendarApp());
    expect(find.text('Sign in'), findsOneWidget);
    expect(find.text('Password'), findsOneWidget);
  });
}
