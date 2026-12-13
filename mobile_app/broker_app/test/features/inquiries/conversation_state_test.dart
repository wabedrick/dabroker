import 'dart:async';
import 'package:broker_app/data/models/inquiry.dart';
import 'package:broker_app/data/models/inquiry_message.dart';
import 'package:broker_app/features/inquiries/models/inquiry_page.dart';
import 'package:broker_app/features/inquiries/providers/conversation_provider.dart';
import 'package:broker_app/features/inquiries/providers/owner_inquiry_provider.dart';
import 'package:broker_app/features/inquiries/repositories/inquiry_repository.dart';
import 'package:flutter_test/flutter_test.dart';

class Repository extends Fake implements InquiryRepository {
  final reads = <Completer<Inquiry>>[];
  final sends =
      <({String id, String text, Completer<InquiryMessage> result})>[];
  final pages = <({int page, Completer<InquiryPage> result})>[];
  String? booking;
  @override
  Future<Inquiry> getInquiry(String id) {
    final result = Completer<Inquiry>();
    reads.add(result);
    return result.future;
  }

  @override
  Future<Inquiry> getBookingInquiry(String id) {
    booking = id;
    return getInquiry(id);
  }

  @override
  Future<InquiryMessage> sendMessage(String id, String text) {
    final result = Completer<InquiryMessage>();
    sends.add((id: id, text: text, result: result));
    return result.future;
  }

  @override
  Future<InquiryPage> getInquiryPage(int page, int? userId) {
    final result = Completer<InquiryPage>();
    pages.add((page: page, result: result));
    return result.future;
  }
}

InquiryMessage message(String id, [String text = 'Hello']) => InquiryMessage(
  publicId: id,
  senderId: 1,
  message: text,
  createdAt: DateTime.utc(2026, 12, 13, 10),
);
Inquiry inquiry([List<InquiryMessage> messages = const []]) =>
    Inquiry(publicId: 'inquiry', status: 'open', messages: messages);
Future<void> drain() => Future<void>.delayed(Duration.zero);

void main() {
  late Repository repository;
  setUp(() => repository = Repository());
  test(
    'same-second replies preserve order instead of sorting random public IDs',
    () async {
      final feed = ConversationNotifier(repository, (
        bookingId: null,
        inquiryId: 'inquiry',
      ));
      addTearDown(feed.dispose);
      repository.reads.single.complete(inquiry([message('z-existing')]));
      await drain();
      final sending = feed.send('Newest reply');
      repository.sends.single.result.complete(
        message('a-receipt', 'Newest reply'),
      );
      expect(await sending, true);
      expect(feed.state.entries.first.message.publicId, 'a-receipt');
    },
  );
  ConversationNotifier notifier() {
    final result = ConversationNotifier(repository, (
      bookingId: null,
      inquiryId: 'inquiry',
    ));
    addTearDown(() {
      if (result.mounted) result.dispose();
    });
    return result;
  }

  test(
    'send appends an immutable receipt without changing the fetched history',
    () async {
      final feed = notifier();
      final original = inquiry([message('a')]);
      repository.reads.single.complete(original);
      await drain();
      final sending = feed.send('  New reply  ');
      expect(repository.sends.single.text, 'New reply');
      repository.sends.single.result.complete(message('b', 'New reply'));
      expect(await sending, true);
      expect(original.messages, hasLength(1));
      expect(feed.state.inquiry!.messages, hasLength(2));
      expect(
        () => feed.state.inquiry!.messages.add(message('c')),
        throwsUnsupportedError,
      );
    },
  );
  test(
    'sending is single flight and rejects empty or oversized messages',
    () async {
      final feed = notifier();
      expect(await feed.send('Hello'), false);
      repository.reads.single.complete(inquiry());
      await drain();
      expect(await feed.send('  '), false);
      expect(await feed.send('x' * 1001), false);
      final first = feed.send('Hello');
      expect(await feed.send('Hello'), false);
      await feed.refresh();
      expect(repository.reads.length, 1);
      repository.sends.single.result.complete(message('a'));
      expect(await first, true);
    },
  );
  test(
    'late poll cannot undo a receipt and stale next read cannot erase it',
    () async {
      final feed = notifier();
      repository.reads.single.complete(inquiry());
      await drain();
      final poll = feed.refresh();
      await feed.refresh();
      expect(repository.reads.length, 2);
      final sending = feed.send('New reply');
      repository.sends.single.result.complete(message('new'));
      expect(await sending, true);
      repository.reads[1].complete(inquiry());
      await poll;
      expect(feed.state.entries.single.message.publicId, 'new');
      final next = feed.refresh();
      repository.reads.last.complete(inquiry());
      await next;
      expect(feed.state.entries.single.message.publicId, 'new');
    },
  );
  test(
    'failed polling keeps messages and a successful retry clears its error',
    () async {
      final feed = notifier();
      repository.reads.single.complete(inquiry([message('a')]));
      await drain();
      final poll = feed.refresh();
      repository.reads.last.completeError(Exception('offline'));
      await poll;
      expect(feed.state.failed, true);
      expect(feed.state.entries, hasLength(1));
      final retry = feed.refresh();
      repository.reads.last.complete(inquiry([message('a')]));
      await retry;
      expect(feed.state.failed, false);
    },
  );
  test(
    'unconfirmed send never retries automatically and permits manual retry',
    () async {
      final feed = notifier();
      repository.reads.single.complete(inquiry());
      await drain();
      final sending = feed.send('Keep my draft');
      repository.sends.single.result.completeError(Exception('timeout'));
      expect(await sending, false);
      expect(feed.state.deliveryUnconfirmed, true);
      expect(repository.sends, hasLength(1));
      final retry = feed.send('Keep my draft');
      repository.sends.last.result.complete(message('ok'));
      expect(await retry, true);
      expect(feed.state.deliveryUnconfirmed, false);
    },
  );
  test('booking conversations use their existing booking endpoint', () async {
    final feed = ConversationNotifier(repository, (
      bookingId: 'booking-1',
      inquiryId: null,
    ));
    addTearDown(feed.dispose);
    expect(repository.booking, 'booking-1');
    repository.reads.single.complete(inquiry());
    await drain();
    expect(feed.state.loading, false);
  });
  test('disposed reads and writes do not publish results', () async {
    final feed = notifier();
    repository.reads.single.complete(inquiry());
    await drain();
    final sending = feed.send('Hello');
    feed.dispose();
    repository.sends.single.result.complete(message('late'));
    expect(await sending, false);
    final other = ConversationNotifier(repository, (
      bookingId: null,
      inquiryId: 'other',
    ));
    other.dispose();
    repository.reads.last.complete(inquiry());
    await drain();
  });
  test('signed out conversation never calls the API', () {
    final feed = ConversationNotifier(repository, (
      bookingId: null,
      inquiryId: 'inquiry',
    ), enabled: false);
    addTearDown(feed.dispose);
    expect(repository.reads, isEmpty);
    expect(feed.state.failed, true);
  });
  InquiryPreview preview(String id) =>
      InquiryPreview(Inquiry(publicId: id, status: 'open'), {}, 1);
  test(
    'inbox retries the same failed page and deduplicates overlapping rows',
    () async {
      final feed = OwnerInquiryListNotifier(repository, 1);
      addTearDown(feed.dispose);
      repository.pages.single.result.complete(
        InquiryPage([preview('a')], 1, 2),
      );
      await drain();
      final more = feed.loadInquiries(more: true);
      await feed.loadInquiries(more: true);
      expect(repository.pages.length, 2);
      repository.pages.last.result.completeError(Exception('offline'));
      await more;
      expect(feed.state.items.single.inquiry.publicId, 'a');
      final retry = feed.loadInquiries(more: true);
      expect(repository.pages.last.page, 2);
      repository.pages.last.result.complete(
        InquiryPage([preview('a'), preview('b')], 2, 2),
      );
      await retry;
      expect(feed.state.items.length, 2);
      expect(feed.state.hasMore, false);
    },
  );
  test(
    'inbox refresh supersedes old pages and retains rows on failure',
    () async {
      final feed = OwnerInquiryListNotifier(repository, 1);
      addTearDown(feed.dispose);
      repository.pages.single.result.complete(
        InquiryPage([preview('a')], 1, 2),
      );
      await drain();
      final more = feed.loadInquiries(more: true);
      final refresh = feed.loadInquiries();
      repository.pages[1].result.complete(InquiryPage([preview('old')], 2, 2));
      await more;
      repository.pages[2].result.completeError(Exception('offline'));
      await refresh;
      expect(feed.state.items.single.inquiry.publicId, 'a');
      expect(feed.state.hasMore, false);
    },
  );
  test(
    'preview labels initial messages and only trusts explicit unread metadata',
    () {
      final item = InquiryPreview(inquiry(), {
        'message': 'Viewing please',
        'read_at': null,
      }, 1);
      expect(item.preview, 'Initial inquiry: Viewing please');
      expect(item.unread, true);
      expect(InquiryPreview(inquiry(), {}, 1).unread, false);
    },
  );
}
