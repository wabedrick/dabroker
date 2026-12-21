import 'package:broker_app/features/bookings/widgets/booking_decision_dialog.dart';
import 'package:broker_app/features/notifications/models/notification_item.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('decline requires a reason and trims it', (tester) async {
    String? reason;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                reason = await askBookingReason(
                  context,
                  'Decline reservation?',
                );
              },
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), '   ');
    await tester.tap(find.text('Decline'));
    await tester.pumpAndSettle();
    expect(find.text('Enter a reason'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField), ' Repairs ');
    await tester.tap(find.text('Decline'));
    await tester.pumpAndSettle();
    expect(reason, 'Repairs');
  });

  test('chat uses the conversation title and device time', () {
    final item = NotificationItem.fromJson({
      'conversation_title': 'Lake House',
      'created_at': '2026-12-22T21:30:00Z',
    }, NotificationCategory.inquiries);
    expect(item.title, 'Chat: Lake House');
    expect(item.createdAt.isUtc, isFalse);
    expect(item.createdAt.toUtc(), DateTime.utc(2026, 12, 22, 21, 30));
  });
}
