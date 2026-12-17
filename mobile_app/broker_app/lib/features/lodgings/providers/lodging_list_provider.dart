import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:broker_app/features/marketplace/providers/owner_listing_feed.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:broker_app/core/providers/app_providers.dart';
import 'package:broker_app/data/models/lodging.dart';
import 'package:broker_app/data/models/lodging_list_response.dart';
import 'package:broker_app/features/lodgings/repositories/lodging_repository.dart';

import '../models/lodging_browse_filters.dart';

import 'package:broker_app/features/lodgings/repositories/lodging_api_client.dart';

export '../models/lodging_browse_filters.dart' show LodgingBrowseFilters;

final lodgingApiClientProvider = Provider<LodgingApiClient>((ref) {
  final client = ref.watch(dioClientProvider);
  return LodgingApiClient(client.dio);
});

final lodgingRepositoryProvider = Provider<LodgingRepository>((ref) {
  final client = ref.watch(lodgingApiClientProvider);
  return LodgingRepository(client);
});

final lodgingListProvider =
    StateNotifierProvider<LodgingListNotifier, LodgingListState>((ref) {
      final repository = ref.watch(lodgingRepositoryProvider);
      return LodgingListNotifier(repository);
    });

final hostLodgingListProvider =
    StateNotifierProvider.autoDispose<
      OwnerListingFeed<Lodging>,
      OwnerListingState<Lodging>
    >((ref) {
      ref.watch(authStateProvider.select((s) => s.user?.id));
      final repository = ref.watch(lodgingRepositoryProvider);
      return OwnerListingFeed<Lodging>(
        fetch: (page) async {
          final response = await repository.fetchHostLodgings(
            page: page,
            perPage: 20,
          );
          return OwnerListingPage(
            response.data,
            response.meta.currentPage,
            response.meta.lastPage,
          );
        },
        idOf: (lodging) => lodging.id,
        deleteListing: repository.deleteLodging,
        onChanged: () {
          if (ref.exists(lodgingListProvider)) {
            ref.read(lodgingListProvider.notifier).refresh();
          }
        },
        updateAvailability: (id, value) =>
            repository.updateLodging(id, {'is_available': value}),
      );
    });

class LodgingListState {
  final List<Lodging> items;
  final bool isLoading;
  final bool isRefreshing;
  final bool hasMore;
  final int currentPage;
  final int? totalResults;
  final String? error;
  final int? failedPage;
  final String? typeFilter;
  final String? searchQuery;
  final double? latitude;
  final double? longitude;
  final double? radius;
  final double? north;
  final double? south;
  final double? east;
  final double? west;
  final String? sortBy;
  final double? minPrice;
  final double? maxPrice;
  final String? currency;
  final DateTime? checkIn;
  final DateTime? checkOut;
  final int guests;

  const LodgingListState({
    this.items = const [],
    this.isLoading = false,
    this.isRefreshing = false,
    this.hasMore = true,
    this.currentPage = 1,
    this.totalResults,
    this.error,
    this.failedPage,
    this.typeFilter,
    this.searchQuery,
    this.latitude,
    this.longitude,
    this.radius,
    this.north,
    this.south,
    this.east,
    this.west,
    this.sortBy,
    this.minPrice,
    this.maxPrice,
    this.currency = 'UGX',
    this.checkIn,
    this.checkOut,
    this.guests = 1,
  });

  LodgingBrowseFilters get browseFilters => (
    typeFilter: typeFilter,
    searchQuery: searchQuery,
    latitude: latitude,
    longitude: longitude,
    radius: radius,
    north: north,
    south: south,
    east: east,
    west: west,
    sortBy: sortBy,
    minPrice: minPrice,
    maxPrice: maxPrice,
    currency: currency,
    checkIn: checkIn,
    checkOut: checkOut,
    guests: guests,
  );

  LodgingListState copyWith({
    List<Lodging>? items,
    bool? isLoading,
    bool? isRefreshing,
    bool? hasMore,
    int? currentPage,
    int? totalResults,
    String? error,
    int? failedPage,
    String? typeFilter,
    String? searchQuery,
    double? latitude,
    double? longitude,
    double? radius,
    double? north,
    double? south,
    double? east,
    double? west,
    String? sortBy,
    double? minPrice,
    double? maxPrice,
    String? currency,
    DateTime? checkIn,
    DateTime? checkOut,
    int? guests,
    // Explicit clear flags — set to true to force the field to null
    bool clearSearchQuery = false,
    bool clearLatLng = false,
    bool clearBounds = false,
    bool clearSortBy = false,
    bool clearTypeFilter = false,
    bool clearMinPrice = false,
    bool clearMaxPrice = false,
    bool clearDates = false,
  }) {
    return LodgingListState(
      items: items ?? this.items,
      isLoading: isLoading ?? this.isLoading,
      isRefreshing: isRefreshing ?? this.isRefreshing,
      hasMore: hasMore ?? this.hasMore,
      currentPage: currentPage ?? this.currentPage,
      totalResults: totalResults ?? this.totalResults,
      error: error,
      failedPage: failedPage,
      typeFilter: clearTypeFilter ? null : (typeFilter ?? this.typeFilter),
      searchQuery: clearSearchQuery ? null : (searchQuery ?? this.searchQuery),
      latitude: clearLatLng ? null : (latitude ?? this.latitude),
      longitude: clearLatLng ? null : (longitude ?? this.longitude),
      radius: clearLatLng ? null : (radius ?? this.radius),
      north: clearBounds ? null : (north ?? this.north),
      south: clearBounds ? null : (south ?? this.south),
      east: clearBounds ? null : (east ?? this.east),
      west: clearBounds ? null : (west ?? this.west),
      sortBy: clearSortBy ? null : (sortBy ?? this.sortBy),
      minPrice: clearMinPrice ? null : (minPrice ?? this.minPrice),
      maxPrice: clearMaxPrice ? null : (maxPrice ?? this.maxPrice),
      currency: currency ?? this.currency,
      checkIn: clearDates ? null : (checkIn ?? this.checkIn),
      checkOut: clearDates ? null : (checkOut ?? this.checkOut),
      guests: guests ?? this.guests,
    );
  }
}

class LodgingListNotifier extends StateNotifier<LodgingListState> {
  LodgingListNotifier(this._repository) : super(const LodgingListState());

  final LodgingRepository _repository;
  static const int _perPage = 20;
  int _generation = 0;
  List<Lodging> _unique(Iterable<Lodging> items) =>
      {for (final item in items) item.id: item}.values.toList();

  Future<void> retry() {
    if (state.isLoading || state.isRefreshing) return Future<void>.value();
    return (state.failedPage ?? 1) > 1 ? loadMore() : refresh();
  }

  Future<LodgingListResponse> _fetch(int page, LodgingListState s) =>
      _repository.fetchLodgings(
        page: page,
        perPage: _perPage,
        type: s.typeFilter,
        search: s.searchQuery,
        latitude: s.latitude,
        longitude: s.longitude,
        radius: s.radius,
        north: s.north,
        south: s.south,
        east: s.east,
        west: s.west,
        sortBy: s.sortBy,
        minPrice: s.minPrice,
        maxPrice: s.maxPrice,
        currency: s.currency,
        checkIn: s.checkIn?.toIso8601String().substring(0, 10),
        checkOut: s.checkOut?.toIso8601String().substring(0, 10),
        guests: s.guests,
      );
  void resetFilters() => load(
    clearSearchQuery: true,
    clearLatLng: true,
    clearBounds: true,
    clearSortBy: true,
    clearTypeFilter: true,
    clearMinPrice: true,
    clearMaxPrice: true,
    clearDates: true,
    guests: 1,
    currency: 'UGX',
  );

  Future<void> load({
    String? type,
    String? search,
    double? latitude,
    double? longitude,
    double? radius,
    double? north,
    double? south,
    double? east,
    double? west,
    String? sortBy,
    double? minPrice,
    double? maxPrice,
    String? currency,
    DateTime? checkIn,
    DateTime? checkOut,
    int? guests,
    // Explicit clear flags mirrored from copyWith
    bool clearSearchQuery = false,
    bool clearLatLng = false,
    bool clearBounds = false,
    bool clearSortBy = false,
    bool clearTypeFilter = false,
    bool clearMinPrice = false,
    bool clearMaxPrice = false,
    bool clearDates = false,
  }) async {
    final generation = ++_generation;
    state = state.copyWith(
      items: const [],
      isLoading: true,
      isRefreshing: false,
      error: null,
      typeFilter: type,
      searchQuery: search,
      latitude: latitude,
      longitude: longitude,
      radius: radius,
      north: north,
      south: south,
      east: east,
      west: west,
      sortBy: sortBy,
      minPrice: minPrice,
      maxPrice: maxPrice,
      currency: currency,
      checkIn: checkIn,
      checkOut: checkOut,
      guests: guests,
      hasMore: true,
      currentPage: 1,
      clearSearchQuery: clearSearchQuery,
      clearLatLng: clearLatLng,
      clearBounds: clearBounds,
      clearSortBy: clearSortBy,
      clearTypeFilter: clearTypeFilter,
      clearMinPrice: clearMinPrice,
      clearMaxPrice: clearMaxPrice,
      clearDates: clearDates,
    );
    // Re-read state after copyWith so we use the cleared/updated values
    final s = state;
    try {
      final response = await _fetch(1, s);
      if (!mounted || generation != _generation) return;
      state = state.copyWith(
        items: _unique(response.data),
        isLoading: false,
        hasMore: response.meta.hasMore,
        currentPage: response.meta.currentPage,
        totalResults: response.meta.total,
      );
    } catch (e) {
      if (!mounted || generation != _generation) return;
      state = state.copyWith(
        isLoading: false,
        error: e.toString(),
        failedPage: 1,
      );
    }
  }

  Future<void> refresh() async {
    final generation = ++_generation;
    final s = state;
    state = state.copyWith(isRefreshing: true, isLoading: false, error: null);
    try {
      final response = await _fetch(1, s);
      if (!mounted || generation != _generation) return;
      state = state.copyWith(
        items: _unique(response.data),
        isRefreshing: false,
        hasMore: response.meta.hasMore,
        currentPage: response.meta.currentPage,
        totalResults: response.meta.total,
      );
    } catch (e) {
      if (!mounted || generation != _generation) return;
      state = state.copyWith(
        isRefreshing: false,
        error: e.toString(),
        failedPage: 1,
      );
    }
  }

  Future<void> loadMore() async {
    if (state.isLoading || state.isRefreshing || !state.hasMore) return;
    final generation = _generation;
    final s = state;

    state = state.copyWith(isLoading: true, error: null);
    try {
      final nextPage = state.currentPage + 1;
      final response = await _fetch(nextPage, s);
      if (!mounted || generation != _generation) return;

      state = state.copyWith(
        items: _unique([...state.items, ...response.data]),
        isLoading: false,
        hasMore: response.meta.hasMore,
        currentPage: response.meta.currentPage,
        totalResults: response.meta.total,
      );
    } catch (e) {
      if (!mounted || generation != _generation) return;
      state = state.copyWith(
        isLoading: false,
        error: e.toString(),
        failedPage: s.currentPage + 1,
      );
    }
  }

  void updateTypeFilter(String? type) {
    load(type: type, clearTypeFilter: type == null);
  }

  void updatePriceFilter(double? min, double? max, {String? currency}) {
    load(
      minPrice: min,
      maxPrice: max,
      currency: currency,
      clearMinPrice: min == null,
      clearMaxPrice: max == null,
    );
  }

  void updateSearchQuery(String query) {
    // Clear location filters when searching by text
    String? newSortBy = state.sortBy;
    if (newSortBy == 'nearest') newSortBy = null;

    load(
      type: state.typeFilter,
      search: query.isEmpty ? null : query,
      clearLatLng: true,
      clearBounds: true,
      clearSearchQuery: query.isEmpty,
      sortBy: newSortBy,
      clearSortBy: newSortBy == null,
    );
  }

  void updateLocationFilter(double lat, double lng, double radius) {
    load(
      type: state.typeFilter,
      search: null,
      latitude: lat,
      longitude: lng,
      radius: radius,
      clearSearchQuery: true,
      clearBounds: true,
      // Clear bounds when doing radius search
      north: null,
      south: null,
      east: null,
      west: null,
      sortBy: state.sortBy,
    );
  }

  void updateBoundsFilter(
    double north,
    double south,
    double east,
    double west,
  ) {
    load(
      type: state.typeFilter,
      search: null,
      north: north,
      south: south,
      east: east,
      west: west,
      clearSearchQuery: true,
      clearLatLng: true,
      // Clear radius search when doing bounds search
      latitude: null,
      longitude: null,
      radius: null,
      sortBy: state.sortBy == 'nearest' ? null : state.sortBy,
      clearSortBy: state.sortBy == 'nearest',
    );
  }

  void updateSortBy(String? sortBy) {
    load(
      type: state.typeFilter,
      search: state.searchQuery,
      latitude: state.latitude,
      longitude: state.longitude,
      radius: state.radius,
      north: state.north,
      south: state.south,
      east: state.east,
      west: state.west,
      sortBy: sortBy,
    );
  }

  void clearLocationFilter() {
    String? newSortBy = state.sortBy;
    if (newSortBy == 'nearest') newSortBy = null;
    load(
      type: state.typeFilter,
      search: state.searchQuery,
      sortBy: newSortBy,
      clearSortBy: newSortBy == null,
      // Explicitly clear all location/bounds fields
      clearLatLng: true,
      clearBounds: true,
    );
  }

  void updateDateFilter(DateTime? checkIn, DateTime? checkOut, int guests) {
    load(
      type: state.typeFilter,
      search: state.searchQuery,
      latitude: state.latitude,
      longitude: state.longitude,
      radius: state.radius,
      sortBy: state.sortBy,
      minPrice: state.minPrice,
      maxPrice: state.maxPrice,
      currency: state.currency,
      checkIn: checkIn,
      checkOut: checkOut,
      guests: guests,
      clearDates: checkIn == null,
    );
  }

  /// Applies a search sheet choice in one load: a map point searches
  /// within 50 km, text searches by name. Type and price filters stay.
  void applyStaySearch({
    required String query,
    required double? latitude,
    required double? longitude,
    required DateTime? checkIn,
    required DateTime? checkOut,
    required int guests,
  }) => load(
    search: latitude != null || query.isEmpty ? null : query,
    clearSearchQuery: latitude != null || query.isEmpty,
    latitude: latitude,
    longitude: longitude,
    radius: latitude == null ? null : 50,
    clearLatLng: latitude == null,
    clearBounds: true,
    clearSortBy: latitude == null && state.sortBy == 'nearest',
    checkIn: checkIn,
    checkOut: checkOut,
    clearDates: checkIn == null,
    guests: guests,
  );

  /// Drops the place, dates and party size searched for.
  void clearStaySearch() => load(
    clearSearchQuery: true,
    clearLatLng: true,
    clearBounds: true,
    clearDates: true,
    guests: 1,
    clearSortBy: state.sortBy == 'nearest',
  );

  /// Searches within 50 km of the device, nearest first.
  void searchNear(double latitude, double longitude) => load(
    latitude: latitude,
    longitude: longitude,
    radius: 50,
    sortBy: 'nearest',
    clearSearchQuery: true,
    clearBounds: true,
  );

  Future<void> deleteLodging(String id) async {
    await _repository.deleteLodging(id);
    state = state.copyWith(
      items: state.items.where((l) => l.id != id).toList(),
    );
  }
}
