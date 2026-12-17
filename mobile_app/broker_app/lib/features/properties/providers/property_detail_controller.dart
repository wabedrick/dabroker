import 'package:broker_app/data/models/property.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:broker_app/features/inquiries/repositories/inquiry_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../repositories/listing_report_repository.dart';
import '../repositories/property_repository.dart';
import 'property_list_provider.dart';
import 'property_discovery_providers.dart';

class PropertyDetailState {
  const PropertyDetailState({
    this.property,
    this.loading = false,
    this.error,
    this.contacting = false,
  });

  /// The last listing received, kept while a refresh runs or fails.
  final Property? property;
  final bool loading;

  /// Why the last load failed, if it did.
  final Object? error;

  /// A message to the owner is being prepared or sent.
  final bool contacting;

  PropertyDetailState copyWith({
    Property? property,
    bool? loading,
    Object? error,
    bool clearError = false,
    bool? contacting,
  }) => PropertyDetailState(
    property: property ?? this.property,
    loading: loading ?? this.loading,
    error: clearError ? null : error ?? this.error,
    contacting: contacting ?? this.contacting,
  );
}

/// Loads one property and runs the page's commands: availability, owner
/// messages, viewing requests and reports. Navigation, dialogs and snack
/// bars stay in the screen; failures are rethrown for it to show.
class PropertyDetailController extends StateNotifier<PropertyDetailState> {
  PropertyDetailController(
    this.propertyId,
    this._properties,
    this._inquiries,
    this._reports, {
    Property? initial,
  }) : super(PropertyDetailState(property: initial, loading: true));

  final String propertyId;
  final PropertyRepository _properties;
  final InquiryRepository _inquiries;
  final ListingReportRepository _reports;
  int _generation = 0;

  Future<void> load() async {
    if (!mounted) return;
    final generation = ++_generation;
    state = state.copyWith(loading: true, clearError: true);
    try {
      final property = await _properties.fetchPropertyDetail(propertyId);
      if (!mounted || generation != _generation) return;
      state = state.copyWith(property: property, loading: false);
    } catch (error) {
      if (!mounted || generation != _generation) return;
      state = state.copyWith(error: error, loading: false);
    }
  }

  /// Records the saved-listings toggle so the page agrees with it.
  void markSaved(bool saved) {
    final property = state.property;
    if (property == null || !mounted) return;
    state = state.copyWith(property: property.copyWith(isFavorited: saved));
  }

  /// Publishes or withdraws the listing. The server's copy replaces the page
  /// and supersedes any load still in flight.
  Future<void> setAvailability(bool available) async {
    final updated = await _properties.updateProperty(propertyId, {
      'is_available': available,
    });
    if (!mounted) return;
    _generation++;
    state = state.copyWith(property: updated, loading: false, clearError: true);
  }

  /// Runs [body] while marking the page as contacting the owner. Returns
  /// null without running it when a contact is already in progress, so a
  /// second tap cannot send a second message.
  Future<T?> whileContacting<T>(Future<T> Function() body) async {
    if (state.contacting) return null;
    state = state.copyWith(contacting: true);
    try {
      return await body();
    } finally {
      if (mounted) state = state.copyWith(contacting: false);
    }
  }

  /// The id of the conversation already open about this property, if any.
  Future<String?> existingConversation() async {
    final inquiries = await _inquiries.getOwnerInquiries();
    for (final inquiry in inquiries) {
      if (inquiry.property?.id == propertyId) return inquiry.publicId;
    }
    return null;
  }

  /// Starts a new conversation with the owner.
  Future<void> contactOwner(String message) =>
      _properties.contactOwner(propertyId: propertyId, message: message);

  /// Sends a viewing request. Appends it to the existing conversation when
  /// there is one and returns its id; otherwise starts a new conversation
  /// and returns null.
  Future<String?> requestViewing(String message) async {
    final conversation = await existingConversation();
    if (conversation == null) {
      await contactOwner(message);
    } else {
      await _inquiries.sendMessage(conversation, message);
    }
    return conversation;
  }

  Future<void> report(String reason) => _reports.report(propertyId, reason);
}

/// Keyed by the property id and the listing the caller already had, which is
/// shown while the full record loads.
typedef PropertyDetailKey = ({String id, Property? initial});

final propertyDetailProvider = StateNotifierProvider.autoDispose
    .family<PropertyDetailController, PropertyDetailState, PropertyDetailKey>((
      ref,
      key,
    ) {
      // A different account may see different fields and actions.
      ref.watch(authStateProvider.select((state) => state.user?.id));
      final controller = PropertyDetailController(
        key.id,
        ref.watch(propertyRepositoryProvider),
        ref.watch(inquiryRepositoryProvider),
        ref.watch(listingReportRepositoryProvider),
        initial: key.initial,
      );
      controller.load();
      return controller;
    });
