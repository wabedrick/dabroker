import 'package:broker_app/data/models/property.dart';
import 'package:broker_app/features/inquiries/widgets/site_visit_card.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const property = Property(id: 'listing', title: 'House');

  test('a proposed viewing remains pending until explicitly confirmed', () {
    String? status(String text) =>
        SiteVisitData.tryParse('[SITE VISIT REQUEST]\nStatus: $text')?.status;
    expect(status('Pending Confirmation'), 'pending');
    expect(status('Confirmed'), 'confirmed');
    expect(status('Cancelled'), 'declined');
  });

  test('listings without a usable contact have no WhatsApp destination', () {
    expect(property.whatsAppNumber, isNull);
    for (final value in ['', '0700000000', 'call the owner', '123+456789']) {
      expect(property.copyWith(metadata: {'phone': value}).whatsAppNumber, isNull);
    }
  });

  test('uses the first usable international contact from this listing', () {
    expect(property.copyWith(metadata: {
      'whatsapp': '+256 (700) 123-456', 'phone': '254712345678',
    }).whatsAppNumber, '256700123456');
    expect(property.copyWith(metadata: {
      'whatsapp': '', 'contact_phone': 254712345678,
    }).whatsAppNumber, '254712345678');
  });
}
