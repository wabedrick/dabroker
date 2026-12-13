import 'package:broker_app/data/models/inquiry.dart';
import 'package:broker_app/data/models/inquiry_message.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:broker_app/features/inquiries/repositories/inquiry_repository.dart';
import 'package:broker_app/features/inquiries/widgets/site_visit_card.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

typedef ConversationKey = ({String? bookingId, String? inquiryId});
final conversationProvider = StateNotifierProvider.autoDispose
    .family<ConversationNotifier, ConversationState, ConversationKey>((
      ref,
      key,
    ) {
      final userId = ref.watch(authStateProvider.select((s) => s.user?.id));
      return ConversationNotifier(
        ref.watch(inquiryRepositoryProvider),
        key,
        enabled: userId != null,
      );
    });

class ConversationEntry {
  ConversationEntry(this.message)
    : visit = SiteVisitData.tryParse(message.message),
      time = DateFormat('MMM d, h:mm a').format(message.createdAt.toLocal());
  final InquiryMessage message;
  final SiteVisitData? visit;
  final String time;
}

class ConversationState {
  const ConversationState({
    this.inquiry,
    this.entries = const [],
    this.loading = true,
    this.sending = false,
    this.failed = false,
    this.deliveryUnconfirmed = false,
  });
  final Inquiry? inquiry;
  final List<ConversationEntry> entries;
  final bool loading, sending, failed, deliveryUnconfirmed;
}

class ConversationNotifier extends StateNotifier<ConversationState> {
  ConversationNotifier(this._repository, this.key, {this.enabled = true})
    : super(const ConversationState()) {
    refresh();
  }
  final InquiryRepository _repository;
  final ConversationKey key;
  final bool enabled;
  bool _reading = false;
  int _generation = 0;

  Future<void> refresh() async {
    if (!mounted || _reading || state.sending) return;
    if (!enabled) {
      state = const ConversationState(loading: false, failed: true);
      return;
    }
    _reading = true;
    if (state.inquiry == null && !state.loading) {
      state = const ConversationState();
    }
    final generation = ++_generation;
    try {
      final inquiry = key.bookingId != null
          ? await _repository.getBookingInquiry(key.bookingId!)
          : await _repository.getInquiry(key.inquiryId!);
      if (!mounted || generation != _generation) return;
      final messages = _merge(state.inquiry?.messages ?? [], inquiry.messages);
      if (!state.loading &&
          !state.failed &&
          _sameMessages(state.inquiry?.messages ?? [], messages)) {
        return;
      }
      state = ConversationState(
        inquiry: inquiry.copyWith(messages: messages),
        entries: _entries(messages),
        loading: false,
        deliveryUnconfirmed: state.deliveryUnconfirmed,
      );
    } catch (_) {
      if (mounted && generation == _generation) {
        state = ConversationState(
          inquiry: state.inquiry,
          entries: state.entries,
          loading: false,
          failed: true,
          deliveryUnconfirmed: state.deliveryUnconfirmed,
        );
      }
    } finally {
      if (generation == _generation) _reading = false;
    }
  }

  /// Acknowledged messages survive stale reads. Histories have no delete API.
  List<InquiryMessage> _merge(
    List<InquiryMessage> old,
    List<InquiryMessage> incoming,
  ) {
    final messages = {
      for (final item in old) item.publicId: item,
      for (final item in incoming) item.publicId: item,
    }.values.indexed.toList();
    messages.sort((a, b) {
      final date = a.$2.createdAt.compareTo(b.$2.createdAt);
      // Public UUIDs carry no chronology; preserve snapshot and receipt order.
      return date == 0 ? a.$1.compareTo(b.$1) : date;
    });
    return List.unmodifiable(messages.map((entry) => entry.$2));
  }

  bool _sameMessages(List<InquiryMessage> a, List<InquiryMessage> b) =>
      a.length == b.length &&
      [
        for (var i = 0; i < a.length; i++)
          a[i].publicId == b[i].publicId &&
              a[i].message == b[i].message &&
              a[i].senderId == b[i].senderId &&
              a[i].createdAt == b[i].createdAt,
      ].every((same) => same);
  List<ConversationEntry> _entries(List<InquiryMessage> messages) =>
      List.unmodifiable(messages.reversed.map(ConversationEntry.new));

  Future<bool> send(String raw) async {
    final text = raw.trim();
    if (!mounted ||
        state.sending ||
        state.inquiry == null ||
        text.isEmpty ||
        text.runes.length > 1000) {
      return false;
    }
    ++_generation;
    _reading = false;
    state = ConversationState(
      inquiry: state.inquiry,
      entries: state.entries,
      loading: false,
      sending: true,
    );
    try {
      final message = await _repository.sendMessage(
        state.inquiry!.publicId,
        text,
      );
      if (!mounted) return false;
      if (message.publicId.isEmpty) {
        throw const FormatException('Missing message receipt');
      }
      final messages = _merge(state.inquiry!.messages, [message]);
      state = ConversationState(
        inquiry: state.inquiry!.copyWith(messages: messages),
        entries: _entries(messages),
        loading: false,
      );
      return true;
    } catch (_) {
      if (mounted) {
        state = ConversationState(
          inquiry: state.inquiry,
          entries: state.entries,
          loading: false,
          deliveryUnconfirmed: true,
        );
      }
      return false;
    }
  }
}
