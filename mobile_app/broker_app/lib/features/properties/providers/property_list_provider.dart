import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:broker_app/core/providers/app_providers.dart';
import 'package:broker_app/data/models/property.dart';

import '../models/property_query_params.dart';
import '../repositories/property_repository.dart';

import 'package:broker_app/features/properties/repositories/property_api_client.dart';

final propertyApiClientProvider = Provider<PropertyApiClient>((ref) {
  final client = ref.watch(dioClientProvider);
  return PropertyApiClient(client.dio);
});

final propertyRepositoryProvider = Provider<PropertyRepository>((ref) {
  final apiClient = ref.watch(propertyApiClientProvider);
  return PropertyRepository(apiClient);
});

final propertyListProvider =
    StateNotifierProvider<PropertyListNotifier, PropertyListState>((ref) {
      final repository = ref.watch(propertyRepositoryProvider);
      return PropertyListNotifier(repository);
    });

void refreshCachedPropertyResults(WidgetRef ref) {
  if (ref.exists(propertyListProvider)) {
    unawaited(ref.read(propertyListProvider.notifier).refresh());
  }
}

class PropertyListState {
  final List<Property> items;
  final bool isLoading;
  final bool isRefreshing;
  final bool hasMore;
  final int currentPage;
  final String? error;
  final PropertyQueryParams params;

  const PropertyListState({
    this.items = const [],
    this.isLoading = false,
    this.isRefreshing = false,
    this.hasMore = true,
    this.currentPage = 1,
    this.error,
    this.params = const PropertyQueryParams(category: 'rent'),
  });

  PropertyListState copyWith({
    List<Property>? items,
    bool? isLoading,
    bool? isRefreshing,
    bool? hasMore,
    int? currentPage,
    String? error,
    PropertyQueryParams? params,
  }) {
    return PropertyListState(
      items: items ?? this.items,
      isLoading: isLoading ?? this.isLoading,
      isRefreshing: isRefreshing ?? this.isRefreshing,
      hasMore: hasMore ?? this.hasMore,
      currentPage: currentPage ?? this.currentPage,
      error: error,
      params: params ?? this.params,
    );
  }
}

class PropertyListNotifier extends StateNotifier<PropertyListState> {
  PropertyListNotifier(this._repository) : super(const PropertyListState());

  final PropertyRepository _repository;
  static const int _perPage = 15;
  bool _initialized = false;
  int _generation = 0;

  Future<void> initialize({PropertyQueryParams? params}) async {
    if (_initialized && params == null) return;
    _initialized = true;
    await refresh(params: params ?? state.params);
  }

  Future<void> refresh({PropertyQueryParams? params}) async {
    final generation = ++_generation;
    state = state.copyWith(isRefreshing: true, isLoading: false, error: null);
    try {
      final response = await _repository.fetchProperties(
        page: 1,
        perPage: _perPage,
        params: params ?? state.params,
      );

      if (!mounted || generation != _generation) return;
      state = state.copyWith(
        items: response.data,
        isRefreshing: false,
        hasMore: response.meta.hasMore,
        currentPage: response.meta.currentPage,
        params: params ?? state.params,
      );
    } catch (error) {
      if (!mounted || generation != _generation) return;
      state = state.copyWith(isRefreshing: false, error: error.toString());
    }
  }

  Future<void> loadMore() async {
    if (state.isLoading || state.isRefreshing || !state.hasMore) return;
    final generation = _generation;

    state = state.copyWith(isLoading: true, error: null);
    try {
      final nextPage = state.currentPage + 1;
      final response = await _repository.fetchProperties(
        page: nextPage,
        perPage: _perPage,
        params: state.params,
      );

      if (!mounted || generation != _generation) return;
      state = state.copyWith(
        items: [...state.items, ...response.data],
        isLoading: false,
        hasMore: response.meta.hasMore,
        currentPage: response.meta.currentPage,
      );
    } catch (error) {
      if (!mounted || generation != _generation) return;
      state = state.copyWith(isLoading: false, error: error.toString());
    }
  }

  Future<void> updateFilters(PropertyQueryParams params) async {
    state = state.copyWith(params: params, items: [], error: null);
    await refresh(params: params);
  }

  Future<void> deleteProperty(String id) async {
    await _repository.deleteProperty(id);
    state = state.copyWith(
      items: state.items.where((p) => p.id != id).toList(),
    );
  }

  void updateFavoriteStatus(String propertyId, bool isFavorited) {
    final index = state.items.indexWhere(
      (property) => property.id == propertyId,
    );
    if (index < 0 || state.items[index].isFavorited == isFavorited) return;
    final updatedItems = List<Property>.of(state.items);
    updatedItems[index] = updatedItems[index].copyWith(
      isFavorited: isFavorited,
    );
    state = state.copyWith(items: updatedItems);
  }
}
