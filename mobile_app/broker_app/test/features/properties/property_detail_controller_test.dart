import 'dart:async';

import 'package:broker_app/data/models/inquiry.dart';
import 'package:broker_app/data/models/property.dart';
import 'package:broker_app/features/inquiries/repositories/inquiry_repository.dart';
import 'package:broker_app/features/properties/providers/property_detail_controller.dart';
import 'package:broker_app/features/properties/repositories/listing_report_repository.dart';
import 'package:broker_app/features/properties/repositories/property_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _Properties extends Mock implements PropertyRepository {}

class _Inquiries extends Mock implements InquiryRepository {}

class _Reports extends Mock implements ListingReportRepository {}

void main() {
  late _Properties properties;
  late _Inquiries inquiries;
  late _Reports reports;

  const listing = Property(id: 'p1', title: 'Villa');

  PropertyDetailController controller({Property? initial}) =>
      PropertyDetailController(
        'p1',
        properties,
        inquiries,
        reports,
        initial: initial,
      );

  setUp(() {
    properties = _Properties();
    inquiries = _Inquiries();
    reports = _Reports();
  });

  test('keeps the listing it was given while a refresh fails', () async {
    when(
      () => properties.fetchPropertyDetail('p1'),
    ).thenThrow(Exception('offline'));
    final detail = controller(initial: listing);
    expect(detail.state.property, listing);
    expect(detail.state.loading, isTrue);

    await detail.load();

    expect(detail.state.property, listing);
    expect(detail.state.loading, isFalse);
    expect(detail.state.error, isA<Exception>());
  });

  test('an availability change supersedes a slower load', () async {
    final slow = Completer<Property>();
    when(
      () => properties.fetchPropertyDetail('p1'),
    ).thenAnswer((_) => slow.future);
    when(
      () => properties.updateProperty('p1', {'is_available': false}),
    ).thenAnswer((_) async => listing.copyWith(isAvailable: false));
    final detail = controller(initial: listing);

    final loading = detail.load();
    await detail.setAvailability(false);
    slow.complete(listing.copyWith(title: 'Stale'));
    await loading;

    expect(detail.state.property?.isAvailable, isFalse);
    expect(detail.state.property?.title, 'Villa');
    expect(detail.state.loading, isFalse);
  });

  test('a viewing request joins the open conversation', () async {
    when(() => inquiries.getOwnerInquiries()).thenAnswer(
      (_) async => [
        const Inquiry(
          publicId: 'other',
          status: 'open',
          property: InquiryProperty(id: 'p2'),
        ),
        const Inquiry(
          publicId: 'chat-1',
          status: 'open',
          property: InquiryProperty(id: 'p1'),
        ),
      ],
    );
    when(
      () => inquiries.sendMessage('chat-1', 'Visit?'),
    ).thenAnswer((_) async => throw UnimplementedError());
    final detail = controller();

    await expectLater(
      detail.requestViewing('Visit?'),
      throwsUnimplementedError,
    );
    verify(() => inquiries.sendMessage('chat-1', 'Visit?')).called(1);
    verifyNever(
      () => properties.contactOwner(
        propertyId: any(named: 'propertyId'),
        message: any(named: 'message'),
      ),
    );
  });

  test('a viewing request starts a conversation when none exists', () async {
    when(() => inquiries.getOwnerInquiries()).thenAnswer((_) async => []);
    when(
      () => properties.contactOwner(propertyId: 'p1', message: 'Visit?'),
    ).thenAnswer((_) async {});

    expect(await controller().requestViewing('Visit?'), isNull);
    verify(
      () => properties.contactOwner(propertyId: 'p1', message: 'Visit?'),
    ).called(1);
  });

  test('only one contact runs at a time and the flag always clears', () async {
    final detail = controller();
    final gate = Completer<void>();

    final first = detail.whileContacting(() => gate.future.then((_) => 1));
    expect(detail.state.contacting, isTrue);
    expect(await detail.whileContacting(() async => 2), isNull);
    gate.complete();
    expect(await first, 1);
    expect(detail.state.contacting, isFalse);

    await expectLater(
      detail.whileContacting<void>(() async => throw StateError('send')),
      throwsStateError,
    );
    expect(detail.state.contacting, isFalse);
  });

  test('saving updates the shown listing', () {
    final detail = controller(initial: listing);
    detail.markSaved(true);
    expect(detail.state.property?.isFavorited, isTrue);
  });
}
