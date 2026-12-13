import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:broker_app/features/inquiries/models/inquiry_page.dart';
import 'package:broker_app/features/inquiries/repositories/inquiry_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final ownerInquiryListProvider =
    StateNotifierProvider.autoDispose<
      OwnerInquiryListNotifier,
      InquiryInboxState
    >((ref) {
      final userId = ref.watch(authStateProvider.select((s) => s.user?.id));
      return OwnerInquiryListNotifier(
        ref.watch(inquiryRepositoryProvider),
        userId,
      );
    });

class InquiryInboxState {
  const InquiryInboxState({
    this.items = const [],
    this.loading = true,
    this.refreshing = false,
    this.loadingMore = false,
    this.failed = false,
    this.page = 0,
    this.lastPage = 1,
  });
  final List<InquiryPreview> items;
  final bool loading, refreshing, loadingMore, failed;
  final int page, lastPage;
  bool get hasMore => page > 0 && page < lastPage;
}

class OwnerInquiryListNotifier extends StateNotifier<InquiryInboxState> {
  OwnerInquiryListNotifier(this._repository, this._userId)
    : super(const InquiryInboxState()) {
    loadInquiries();
  }
  final InquiryRepository _repository;
  final int? _userId;
  int _generation = 0;

  Future<void> loadInquiries({bool more = false}) async {
    if (!mounted ||
        (more && (!state.hasMore || state.loadingMore || state.refreshing))) {
      return;
    }
    if (_userId == null) {
      state = const InquiryInboxState(loading: false);
      return;
    }
    final generation = more ? _generation : ++_generation;
    final requested = more ? state.page + 1 : 1;
    state = InquiryInboxState(
      items: state.items,
      page: more ? state.page : 0,
      lastPage: more ? state.lastPage : 1,
      loading: !more && state.items.isEmpty,
      refreshing: !more && state.items.isNotEmpty,
      loadingMore: more,
    );
    try {
      final page = await _repository.getInquiryPage(requested, _userId);
      if (!mounted || generation != _generation) return;
      if (page.page != requested) {
        throw const FormatException('Unexpected conversation page');
      }
      final items = {
        if (more)
          for (final item in state.items) item.inquiry.publicId: item,
        for (final item in page.items) item.inquiry.publicId: item,
      };
      state = InquiryInboxState(
        items: List.unmodifiable(items.values),
        loading: false,
        page: page.page,
        lastPage: page.lastPage,
      );
    } catch (_) {
      if (!mounted || generation != _generation) return;
      state = InquiryInboxState(
        items: state.items,
        loading: false,
        failed: true,
        page: more ? state.page : 0,
        lastPage: more ? state.lastPage : 1,
      );
    }
  }
}
