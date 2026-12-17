import 'package:broker_app/app/routes.dart';
import 'package:broker_app/core/maps/listing_location_map.dart';
import 'package:broker_app/core/maps/map_support.dart';
import 'package:broker_app/core/utils/api_error_handler.dart';
import 'package:broker_app/core/utils/image_helper.dart';
import 'package:broker_app/core/utils/money_format.dart';
import 'package:broker_app/core/widgets/app_feedback.dart';
import 'package:broker_app/core/widgets/listing_detail_gallery.dart';
import 'package:broker_app/core/widgets/listing_detail_widgets.dart';
import 'package:broker_app/data/models/property.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:broker_app/features/auth/screens/login_screen.dart';
import 'package:broker_app/features/properties/models/property_detail_facts.dart';
import 'package:broker_app/features/properties/providers/property_detail_controller.dart';
import 'package:broker_app/features/properties/providers/property_list_provider.dart';
import 'package:broker_app/features/properties/widgets/property_contact_bar.dart';
import 'package:broker_app/features/properties/widgets/property_detail_sections.dart';
import 'package:broker_app/features/properties/widgets/property_detail_widgets.dart';
import 'package:broker_app/features/properties/widgets/property_inquiry_sheets.dart';
import 'package:broker_app/features/saved_listings/providers/saved_listing_providers.dart';
import 'package:broker_app/features/saved_listings/widgets/saved_listing_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

class PropertyDetailScreen extends ConsumerStatefulWidget {
  const PropertyDetailScreen({
    super.key,
    required this.propertyId,
    this.initialProperty,
  });

  final String propertyId;
  final Property? initialProperty;

  @override
  ConsumerState<PropertyDetailScreen> createState() =>
      _PropertyDetailScreenState();
}

class _PropertyDetailScreenState extends ConsumerState<PropertyDetailScreen> {
  PropertyDetailKey get _key =>
      (id: widget.propertyId, initial: widget.initialProperty);

  PropertyDetailController get _controller =>
      ref.read(propertyDetailProvider(_key).notifier);

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(propertyDetailProvider(_key));
    final property = state.property;

    if (property == null && state.loading) {
      return Scaffold(
        appBar: AppBar(title: const Text('Property details')),
        body: const PropertyDetailSkeleton(),
      );
    }
    if (property == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Property details')),
        body: _LoadFailure(
          message: state.error?.toString() ?? 'Unable to load property details',
          onRetry: _controller.load,
        ),
      );
    }

    final user = ref.watch(authStateProvider.select((state) => state.user));
    final isOwner = user != null && property.owner?.id == user.id;
    final facts = PropertyDetailFacts.of(property, isOwner: isOwner);
    final amenities = facts.amenities;
    final details = facts.details;
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Property details'),
        actions: [
          SavedListingButton(
            kind: 'properties',
            id: property.id,
            initialValue: property.isFavorited == true,
          ),
          _PropertyMenu(
            facts: facts,
            onSelected: (action) => _manageProperty(action, property),
          ),
        ],
      ),
      body: Stack(
        children: [
          SingleChildScrollView(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 800),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ListingDetailGallery(
                      heroTag: 'property_image_${property.id}',
                      images:
                          property.gallery
                              ?.map(
                                (image) => ImageHelper.fixUrl(
                                  image.url ?? image.previewUrl ?? '',
                                ),
                              )
                              .where((url) => url.isNotEmpty)
                              .toList() ??
                          [],
                    ),
                    Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          ListingDetailHeader(
                            title: property.title,
                            category: facts.category,
                            location: facts.location,
                            price: facts.price,
                            caption: facts.priceCaption,
                            badges: facts.badges,
                          ),
                          if (property.address?.isNotEmpty == true)
                            Padding(
                              padding: const EdgeInsets.only(top: 8),
                              child: Text(
                                property.address!,
                                style: textTheme.bodyMedium?.copyWith(
                                  color: Theme.of(
                                    context,
                                  ).colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                          if (property.updatedAt != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 12),
                              child: Text(
                                'Updated ${formatTimeAgo(property.updatedAt!)}',
                                style: textTheme.bodySmall,
                              ),
                            ),
                          if (state.error != null)
                            TextButton.icon(
                              onPressed: _controller.load,
                              icon: const Icon(Icons.refresh),
                              label: const Text(
                                'Could not refresh details. Retry',
                              ),
                            ),
                          const SizedBox(height: 16),
                          if (facts.pricing case final pricing
                              when pricing.isNotEmpty)
                            ListingDetailSection(
                              title: 'Pricing & history',
                              child: ListingDetailFacts(facts: pricing),
                            ),
                          if (property.rooms?.isNotEmpty ?? false) ...[
                            const SizedBox(height: 24),
                            PropertyRoomsSection(
                              rooms: property.rooms!,
                              currency: property.currency ?? 'USD',
                            ),
                          ],
                          ListingDetailSection(
                            title: 'At a glance',
                            child: ListingDetailFacts(facts: facts.glance),
                          ),
                          const SizedBox(height: 24),
                          if (property.owner != null)
                            PropertyOwnerCard(
                              owner: property.owner!,
                              onContact: _contactOwner,
                              onWhatsApp: property.whatsAppNumber == null
                                  ? null
                                  : _openWhatsApp,
                            ),
                          if (property.description?.isNotEmpty ?? false) ...[
                            const SizedBox(height: 32),
                            PropertyOverview(
                              description: property.description!,
                            ),
                          ],
                          if (amenities.isNotEmpty) ...[
                            const SizedBox(height: 32),
                            Text('Amenities', style: textTheme.titleLarge),
                            const SizedBox(height: 12),
                            ListingFeatureList(features: amenities),
                          ],
                          if (details.isNotEmpty) ...[
                            const SizedBox(height: 32),
                            PropertyDetailsTable(rows: details),
                          ],
                          if (validMapCoordinates(
                            property.latitude,
                            property.longitude,
                          ))
                            ListingDetailSection(
                              title: 'Location',
                              child: ListingLocationMap(
                                latitude: property.latitude,
                                longitude: property.longitude,
                                title: property.title,
                              ),
                            ),
                          _AuctionsSection(
                            propertyId: property.id,
                            isOwner: isOwner,
                            onSchedule: facts.canScheduleAuction
                                ? () => _manageProperty('auction', property)
                                : null,
                          ),
                          VirtualTourSection(
                            videoUrl: property.videoUrl,
                            virtualTourUrl: property.virtualTourUrl,
                          ),
                          if (property.nearbyPlaces?.isNotEmpty ?? false)
                            NearbyPlacesSection(places: property.nearbyPlaces!),
                          if (property.priceHistory?.isNotEmpty ?? false)
                            PriceHistorySection(
                              history: property.priceHistory!,
                              currency: property.currency ?? '',
                            ),
                          if (property.similarProperties?.isNotEmpty ?? false)
                            SimilarPropertiesSection(
                              properties: property.similarProperties!,
                              onTap: (selected) => context.push(
                                AppRoutes.property(selected.id),
                                extra: selected,
                              ),
                              onCompare: (selected) => context.push(
                                AppRoutes.compare(property.id, selected.id),
                                extra: (property, selected),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (state.loading)
            const Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: LinearProgressIndicator(
                semanticsLabel: 'Refreshing details',
              ),
            ),
        ],
      ),
      bottomNavigationBar: Consumer(
        builder: (context, ref, _) {
          final savedState = ref.watch(
            savedListingProvider((kind: 'properties', id: property.id)),
          );
          return PropertyContactBar(
            price: facts.price,
            priceLabel: facts.priceCaption,
            isFavorite: savedState.saved ?? property.isFavorited == true,
            isSaving: savedState.busy,
            isContacting: state.contacting,
            onFavorite: _toggleSaved,
            onWhatsApp: property.whatsAppNumber == null ? null : _openWhatsApp,
            onVisit: _requestViewing,
            onContact: _contactOwner,
          );
        },
      ),
    );
  }

  Property? get _property => ref.read(propertyDetailProvider(_key)).property;

  void _showSnack(SnackBar snack) {
    if (mounted) ScaffoldMessenger.of(context).showAppSnackBar(snack);
  }

  void _showError(Object error) => _showSnack(
    AppSnackBar.error(content: Text(ApiErrorHandler.getErrorMessage(error))),
  );

  /// Returns false and offers sign-in when nobody is signed in.
  bool _requireSignIn(String reason) {
    if (ref.read(authStateProvider).isAuthenticated) return true;
    _showSnack(
      AppSnackBar.info(
        content: Text(reason),
        action: SnackBarAction(
          label: 'Sign in',
          onPressed: () => Navigator.of(
            context,
          ).push(MaterialPageRoute(builder: (_) => const LoginScreen())),
        ),
      ),
    );
    return false;
  }

  Future<void> _manageProperty(String action, Property property) async {
    switch (action) {
      case 'auction':
        await context.push(AppRoutes.newAuction(property.id), extra: property);
      case 'boost':
        await context.push(AppRoutes.propertyBoost(property.id));
      case 'availability':
        await _setAvailability(!(property.isAvailable ?? true));
      case 'edit':
        await context.push(
          AppRoutes.editProperty(property.id),
          extra: property,
        );
        if (mounted) await _controller.load();
      case 'delete':
        await _confirmDelete(property.id);
      case 'report':
        await _report();
    }
  }

  Future<void> _toggleSaved() async {
    final property = _property;
    if (property == null || !_requireSignIn('Sign in to save this listing.')) {
      return;
    }
    final key = (kind: 'properties', id: property.id);
    if (ref.read(savedListingProvider(key)).busy) return;
    try {
      final saved = await ref
          .read(savedListingProvider(key).notifier)
          .toggle(property.isFavorited == true);
      if (!mounted) return;
      _controller.markSaved(saved);
      _showSnack(
        AppSnackBar.success(
          content: Text(
            saved ? 'Listing saved.' : 'Listing removed from saved listings.',
          ),
        ),
      );
    } catch (_) {
      _showSnack(
        AppSnackBar.error(
          content: const Text('Could not update saved listings. Please retry.'),
        ),
      );
    }
  }

  /// Opens the existing conversation, or asks for a first message.
  Future<void> _contactOwner() async {
    final property = _property;
    if (property == null) return;
    try {
      await _controller.whileContacting(() async {
        final conversation = await _controller.existingConversation();
        if (!mounted) return;
        if (conversation != null) {
          context.push(
            AppRoutes.chat(conversation, title: 'Chat: ${property.title}'),
          );
          return;
        }
        final message = await showModalBottomSheet<String>(
          context: context,
          isScrollControlled: true,
          builder: (_) => ContactOwnerSheet(propertyTitle: property.title),
        );
        if (!mounted || message == null || message.trim().isEmpty) return;
        await _controller.contactOwner(message.trim());
        _showSnack(
          AppSnackBar.success(
            content: const Text('Message sent to the owner.'),
          ),
        );
      });
    } catch (error) {
      _showError(error);
    }
  }

  Future<void> _requestViewing() async {
    final property = _property;
    if (property == null || !_requireSignIn('Sign in to request a viewing.')) {
      return;
    }
    final message = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => ViewingRequestSheet(property: property),
    );
    if (!mounted || message == null || message.trim().isEmpty) return;
    try {
      await _controller.whileContacting(() async {
        final conversation = await _controller.requestViewing(message);
        if (!mounted) return;
        if (conversation != null) {
          context.push(
            AppRoutes.chat(conversation, title: 'Chat: ${property.title}'),
          );
        } else {
          _showSnack(
            AppSnackBar.success(
              content: const Text('Viewing request sent to the owner.'),
            ),
          );
        }
      });
    } catch (error) {
      _showError(error);
    }
  }

  Future<void> _openWhatsApp() async {
    final property = _property;
    final phone = property?.whatsAppNumber;
    HapticFeedback.selectionClick();
    if (property == null || phone == null) return;

    final price = property.price != null
        ? formatMoney(property.price, property.currency, fractionDigits: 0)
        : '';
    final text =
        'Hello! I am interested in "${property.title}" (Ref: ${property.id}) on DaBroker${price.isNotEmpty ? ' for $price' : ''}. Is it available for a viewing?';
    final uri = Uri.parse(
      'https://wa.me/$phone?text=${Uri.encodeComponent(text)}',
    );
    try {
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      } else {
        _showSnack(
          AppSnackBar.warning(
            content: const Text('Unable to open WhatsApp on this device.'),
          ),
        );
      }
    } catch (error) {
      _showError(error);
    }
  }

  Future<void> _setAvailability(bool available) async {
    try {
      await _controller.setAvailability(available);
      _showSnack(
        AppSnackBar.success(
          content: Text(
            available
                ? 'Property is now available'
                : 'Property is now unavailable',
          ),
        ),
      );
    } catch (error) {
      _showError(error);
    }
  }

  Future<void> _confirmDelete(String propertyId) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Property'),
        content: const Text(
          'Are you sure you want to delete this property? This action cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.error,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final navigator = Navigator.of(context);
    try {
      await ref.read(propertyListProvider.notifier).deleteProperty(propertyId);
      if (!mounted) return;
      navigator.pop(); // Return to the list.
      _showSnack(AppSnackBar.success(content: const Text('Property deleted.')));
    } catch (error) {
      _showError(error);
    }
  }

  Future<void> _report() async {
    if (ref.read(authStateProvider).user == null) {
      _showSnack(
        AppSnackBar.info(
          content: const Text('Sign in to submit a free property report.'),
        ),
      );
      return;
    }
    final reason = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Report property'),
        children: [
          for (final entry in const {
            'ownership': 'Suspected ownership fraud',
            'duplicate': 'Duplicate property',
            'misleading': 'Misleading listing',
            'other': 'Other concern',
          }.entries)
            SimpleDialogOption(
              onPressed: () => Navigator.of(context).pop(entry.key),
              child: Text(entry.value),
            ),
        ],
      ),
    );
    if (!mounted || reason == null) return;
    try {
      await _controller.report(reason);
      _showSnack(
        AppSnackBar.success(content: const Text('Report received for review.')),
      );
    } catch (_) {
      _showSnack(
        AppSnackBar.error(
          content: const Text('Could not submit the report. Please retry.'),
        ),
      );
    }
  }
}

class _LoadFailure extends StatelessWidget {
  const _LoadFailure({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.error_outline,
              size: 48,
              color: Theme.of(context).colorScheme.error,
            ),
            const SizedBox(height: 12),
            Text(
              message,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyLarge,
            ),
            const SizedBox(height: 16),
            ElevatedButton(onPressed: onRetry, child: const Text('Retry')),
          ],
        ),
      ),
    );
  }
}

/// Owner management actions, or a report option for everyone else.
class _PropertyMenu extends StatelessWidget {
  const _PropertyMenu({required this.facts, required this.onSelected});

  final PropertyDetailFacts facts;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    final property = facts.property;
    return PopupMenuButton<String>(
      tooltip: facts.isOwner ? 'Manage property' : 'Property options',
      onSelected: onSelected,
      itemBuilder: (_) => [
        if (facts.isOwner) ...[
          PopupMenuItem(
            value: 'auction',
            enabled: facts.canScheduleAuction,
            child: const Text('Schedule auction'),
          ),
          const PopupMenuItem(
            value: 'boost',
            child: Text('Included property boost'),
          ),
          PopupMenuItem(
            value: 'availability',
            child: Text(
              property.isAvailable == false
                  ? 'Mark available'
                  : 'Mark unavailable',
            ),
          ),
          const PopupMenuItem(value: 'edit', child: Text('Edit property')),
          const PopupMenuItem(value: 'delete', child: Text('Delete property')),
        ] else
          const PopupMenuItem(value: 'report', child: Text('Report property')),
      ],
    );
  }
}

class _AuctionsSection extends StatelessWidget {
  const _AuctionsSection({
    required this.propertyId,
    required this.isOwner,
    required this.onSchedule,
  });

  final String propertyId;
  final bool isOwner;

  /// Null while the listing cannot be auctioned.
  final VoidCallback? onSchedule;

  @override
  Widget build(BuildContext context) {
    return ListingDetailSection(
      title: 'Auctions',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'View upcoming, live and past auctions for this property.',
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () =>
                context.push(AppRoutes.propertyAuctions(propertyId)),
            icon: const Icon(Icons.gavel_outlined),
            label: const Text('View property auctions'),
          ),
          if (isOwner)
            FilledButton(
              onPressed: onSchedule,
              child: const Text('Schedule auction'),
            ),
        ],
      ),
    );
  }
}
