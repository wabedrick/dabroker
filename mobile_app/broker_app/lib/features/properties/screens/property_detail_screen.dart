import 'package:broker_app/core/providers/app_providers.dart';
import 'package:broker_app/core/utils/image_helper.dart';
import 'package:broker_app/core/utils/money_format.dart';
import 'package:broker_app/core/widgets/skeleton_box.dart';
import 'package:broker_app/data/models/property.dart';
import 'package:broker_app/data/models/room.dart';
import 'package:broker_app/data/models/property_price_history.dart';
import 'package:broker_app/features/properties/providers/property_list_provider.dart';
import 'package:broker_app/features/inquiries/repositories/inquiry_repository.dart';
import 'package:broker_app/features/inquiries/screens/chat_screen.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:broker_app/features/auth/screens/login_screen.dart';
import 'package:broker_app/features/properties/screens/add_property_screen.dart';
import 'package:broker_app/features/properties/screens/compare_properties_screen.dart';
import 'package:broker_app/features/properties/widgets/property_detail_widgets.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:broker_app/features/marketplace/screens/property_boost_screen.dart';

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
  final _pageController = PageController();
  int _currentPage = 0;
  Property? _property;
  bool _isLoading = true;
  String? _error;
  bool _isFavoriteUpdating = false;
  bool _isContacting = false;
  bool _isOverviewExpanded = false;

  @override
  void initState() {
    super.initState();
    _pageController.addListener(_handlePageChanged);
    _property = widget.initialProperty;
    _isLoading = _property == null;
    _fetchProperty();
  }

  @override
  void dispose() {
    _pageController
      ..removeListener(_handlePageChanged)
      ..dispose();
    super.dispose();
  }

  void _handlePageChanged() {
    final page = _pageController.page?.round() ?? 0;
    if (page != _currentPage) {
      setState(() => _currentPage = page);
    }
  }

  Future<void> _reportMarketplaceProperty(String propertyId, bool signedIn) async {
    if (!signedIn) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Sign in to submit a free property report.')),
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
      await ref.read(dioClientProvider).dio.post(
        '/properties/$propertyId/reports',
        data: {'reason': reason},
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Report received for review.')),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not submit the report. Please retry.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    if (_property == null && _isLoading) {
      return const Scaffold(body: PropertyDetailSkeleton());
    }

    final property = _property;
    if (property == null) {
      return Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.error_outline, size: 48, color: colorScheme.error),
                const SizedBox(height: 12),
                Text(
                  _error ?? 'Unable to load property details',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyLarge,
                ),
                const SizedBox(height: 16),
                ElevatedButton(
                  onPressed: _fetchProperty,
                  child: const Text('Retry'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final location = _formatLocation(property.city, property.state);
    final price = '${_formatPrice(property.price, property.currency)}${property.category == 'rent' && property.price != null ? ' / month' : ''}';
    final user = ref.watch(authStateProvider).user;
    final isOwner = user != null && property.owner?.id == user.id;
    final keyFacts = _extractKeyFacts(property);

    return Scaffold(
      appBar: AppBar(
        title: Hero(
          tag: 'property_title_${property.id}',
          child: Material(
            type: MaterialType.transparency,
            child: Text(
              property.title,
              style: const TextStyle(
                fontFamily: 'DM Serif Display',
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ),
        actions: [
          if (!isOwner)
            IconButton(
              tooltip: 'Report property',
              icon: const Icon(Icons.flag_outlined),
              onPressed: () => _reportMarketplaceProperty(property.id, user != null),
            ),
          if (isOwner) ...[
            IconButton(tooltip: 'Included property boost', icon: const Icon(Icons.trending_up),
              onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => PropertyBoostScreen(propertyId: property.id)))),
            Switch(
              value: property.isAvailable ?? true,
              onChanged: _toggleAvailability,
              activeTrackColor: colorScheme.primary,
            ),
            IconButton(
              icon: const Icon(Icons.edit),
              onPressed: () async {
                await Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => AddPropertyScreen(property: property),
                  ),
                );
                _fetchProperty();
              },
            ),
            IconButton(
              icon: Icon(Icons.delete, color: colorScheme.error),
              onPressed: () => _confirmDelete(context, property.id),
            ),
          ],
        ],
      ),
      body: Stack(
        children: [
          SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _GallerySection(
                  controller: _pageController,
                  currentIndex: _currentPage,
                  media: property.gallery,
                  propertyId: property.id,
                ),
                Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        price,
                        style: Theme.of(context).textTheme.displaySmall
                            ?.copyWith(
                              color: colorScheme.primary,
                              fontWeight: FontWeight.bold,
                            ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          if (property.identityChecks?.physicallyInspected == true)
                            const Chip(label: Text('Physically inspected')),
                          if (property.identityChecks?.identityVerified == true)
                            const Chip(label: Text('Listing manager identity verified')),
                          if (property.identityChecks?.organizationVerified == true)
                            const Chip(label: Text('Owning organization verified')),
                          if (property.verifiedAt != null)
                            const Chip(
                              label: Text('Ownership evidence reviewed'),
                              visualDensity: VisualDensity.compact,
                            ),
                          if (property.updatedAt != null)
                            Chip(
                              label: Text(
                                'Updated ${_formatTimeAgo(property.updatedAt!)}',
                              ),
                              visualDensity: VisualDensity.compact,
                            ),
                        ],
                      ),
                      if (location != null) ...[
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Icon(
                              Icons.location_on_outlined,
                              size: 18,
                              color: colorScheme.onSurfaceVariant,
                            ),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                location,
                                style: Theme.of(context).textTheme.bodyLarge
                                    ?.copyWith(
                                      color: colorScheme.onSurfaceVariant,
                                    ),
                              ),
                            ),
                          ],
                        ),
                      ],
                      if (property.address?.isNotEmpty ?? false) ...[
                        const SizedBox(height: 6),
                        Text(
                          property.address!,
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(color: colorScheme.onSurfaceVariant),
                        ),
                      ],

                      const SizedBox(height: 16),
                      _DecisionSnapshotCard(property: property),

                      if (property.rooms?.isNotEmpty ?? false) ...[
                        const SizedBox(height: 24),
                        _RoomsSection(rooms: property.rooms!, currency: property.currency ?? 'USD'),
                      ],

                      if (keyFacts.facts.isNotEmpty) ...[
                        const SizedBox(height: 20),
                        Text(
                          'Key facts',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 12,
                          runSpacing: 12,
                          children: keyFacts.facts
                              .map(
                                (f) =>
                                    _InfoChip(label: f.label, value: f.value),
                              )
                              .toList(),
                        ),
                      ],
                      const SizedBox(height: 16),
                      Wrap(
                        spacing: 12,
                        runSpacing: 12,
                        children: [
                          if (property.type != null)
                            _InfoChip(
                              label: 'Type',
                              value: property.type == 'bank_property'
                                  ? 'Bank Property'
                                  : property.type![0].toUpperCase() +
                                      property.type!.substring(1),
                            ),
                          if (property.category != null)
                            _InfoChip(
                              label: 'Listing Type',
                              value: property.category == 'rent'
                                  ? 'For Rent'
                                  : 'For Sale',
                            ),
                          if (property.size != null &&
                              property.sizeUnit != null)
                            _InfoChip(
                              label: 'Size',
                              value:
                                  '${formatNumber(property.size, fractionDigits: 0)} ${property.sizeUnit}',
                            ),
                          if (property.type?.toLowerCase() != 'land' &&
                              property.houseAge != null)
                            _InfoChip(
                              label: 'Built',
                              value: '${property.houseAge} yrs',
                            ),
                          if (property.status != null)
                            _InfoChip(label: 'Status', value: property.status!),
                        ],
                      ),
                      const SizedBox(height: 24),
                      if (property.owner != null)
                        _OwnerCard(
                          owner: property.owner!,
                          onContact: _handleContactOwner,
                          onWhatsApp: property.whatsAppNumber == null ? null : _handleWhatsAppConnect,
                        ),
                      if (property.description?.isNotEmpty ?? false) ...[
                        const SizedBox(height: 32),
                        Text(
                          'Overview',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          property.description!,
                          maxLines: _isOverviewExpanded ? null : 6,
                          overflow: _isOverviewExpanded
                              ? null
                              : TextOverflow.ellipsis,
                          style: Theme.of(
                            context,
                          ).textTheme.bodyLarge?.copyWith(height: 1.5),
                        ),
                        const SizedBox(height: 8),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton(
                            onPressed: () {
                              setState(() {
                                _isOverviewExpanded = !_isOverviewExpanded;
                              });
                            },
                            child: Text(
                              _isOverviewExpanded ? 'Show less' : 'Read more',
                            ),
                          ),
                        ),
                      ],
                      if (property.amenities?.isNotEmpty ?? false) ...[
                        const SizedBox(height: 32),
                        Text(
                          'Amenities',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: _formatAmenities(property.amenities!)
                              .map(
                                (amenity) => Chip(
                                  label: Text(amenity),
                                  visualDensity: VisualDensity.compact,
                                ),
                              )
                              .toList(),
                        ),
                      ],
                      if (property.metadata?.isNotEmpty ?? false) ...[
                        const SizedBox(height: 32),
                        Text(
                          'Details',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const SizedBox(height: 12),
                        ..._sortedMetadata(
                          property.metadata!,
                          excludeNormalizedKeys:
                              keyFacts.consumedNormalizedKeys,
                        ).map(
                          (entry) => Padding(
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  flex: 2,
                                  child: Text(
                                    _formatMetadataKey(entry.key),
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodyMedium
                                        ?.copyWith(
                                          color: colorScheme.onSurfaceVariant,
                                        ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  flex: 3,
                                  child: Text(
                                    _formatMetadataValue(entry.value),
                                    style: Theme.of(
                                      context,
                                    ).textTheme.bodyMedium,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],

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
                          onTap: (selected) {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => PropertyDetailScreen(
                                  propertyId: selected.id,
                                  initialProperty: selected,
                                ),
                              ),
                            );
                          },
                          onCompare: (selected) {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => ComparePropertiesScreen(
                                  left: property,
                                  right: selected,
                                ),
                              ),
                            );
                          },
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (_isLoading)
            Positioned.fill(
              child: Container(
                color: colorScheme.scrim.withAlpha((0.05 * 255).round()),
                child: const PropertyDetailSkeleton(),
              ),
            ),
        ],
      ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: Theme.of(context).scaffoldBackgroundColor,
          border: Border(
            top: BorderSide(color: Theme.of(context).colorScheme.outlineVariant.withAlpha((0.5 * 255).round())),
          ),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16).copyWith(
          bottom: 16 + MediaQuery.of(context).padding.bottom,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  price,
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                ),
                InkWell(
                  onTap: () {},
                  child: Text(
                    'Total price',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                          decoration: TextDecoration.underline,
                        ),
                  ),
                ),
              ],
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 44,
                  height: 48,
                  child: OutlinedButton(
                    onPressed: _isFavoriteUpdating ? null : _handleToggleFavorite,
                    style: OutlinedButton.styleFrom(
                      padding: EdgeInsets.zero,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: _isFavoriteUpdating
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Icon(
                            property.isFavorited == true
                                ? Icons.favorite
                                : Icons.favorite_border,
                            color: property.isFavorited == true
                                ? colorScheme.error
                                : colorScheme.onSurface,
                          ),
                  ),
                ),
                const SizedBox(width: 8),
                if (property.whatsAppNumber != null) Tooltip(
                  message: 'Contact the owner on WhatsApp',
                  child: SizedBox(
                    width: 44,
                    height: 48,
                    child: OutlinedButton(
                      onPressed: _handleWhatsAppConnect,
                      style: OutlinedButton.styleFrom(
                        padding: EdgeInsets.zero,
                        side: const BorderSide(color: Color(0xFF25D366)),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: const Icon(
                        Icons.chat_bubble_outline_rounded,
                        color: Color(0xFF25D366),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  height: 48,
                  child: ElevatedButton.icon(
                    onPressed: _isContacting ? null : _handleScheduleSiteVisit,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: colorScheme.primary,
                      foregroundColor: colorScheme.onPrimary,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                    ),
                    icon: _isContacting
                        ? SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: colorScheme.onPrimary,
                            ),
                          )
                        : const Icon(Icons.calendar_month_outlined, size: 18),
                    label: const Text(
                      'Visit',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                SizedBox(
                  height: 48,
                  child: OutlinedButton(
                    onPressed: _isContacting ? null : _handleContactOwner,
                    style: OutlinedButton.styleFrom(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                    ),
                    child: const Text('Contact', style: TextStyle(fontSize: 14)),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _fetchProperty() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final repository = ref.read(propertyRepositoryProvider);
      final property = await repository.fetchPropertyDetail(widget.propertyId);
      if (!mounted) return;
      setState(() {
        _property = property;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString();
      });
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _handleToggleFavorite() async {
    final property = _property;
    if (property == null) return;

    final authState = ref.read(authStateProvider);
    if (!authState.isAuthenticated) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Sign in to save favorites'),
          action: SnackBarAction(
            label: 'Sign in',
            onPressed: () {
              Navigator.of(
                context,
              ).push(MaterialPageRoute(builder: (_) => const LoginScreen()));
            },
          ),
        ),
      );
      return;
    }

    final target = !(property.isFavorited ?? false);
    final previous = property.isFavorited ?? false;
    
    HapticFeedback.mediumImpact();

    // Optimistic update: make the UI instant.
    setState(() {
      _property = property.copyWith(isFavorited: target);
      _isFavoriteUpdating = true;
    });
    ref
        .read(propertyListProvider.notifier)
        .updateFavoriteStatus(property.id, target);

    try {
      final confirmed = await ref
          .read(propertyRepositoryProvider)
          .toggleFavorite(propertyId: property.id, favorite: target);
      if (!mounted) return;

      setState(() {
        _property = (_property ?? property).copyWith(isFavorited: confirmed);
      });
      ref
          .read(propertyListProvider.notifier)
          .updateFavoriteStatus(property.id, confirmed);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            confirmed ? 'Added to favorites' : 'Removed from favorites',
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;

      // Roll back optimistic update.
      setState(() {
        _property = (_property ?? property).copyWith(isFavorited: previous);
      });
      ref
          .read(propertyListProvider.notifier)
          .updateFavoriteStatus(property.id, previous);

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error.toString()),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isFavoriteUpdating = false;
        });
      }
    }
  }

  Future<void> _handleContactOwner() async {
    final property = _property;
    if (property == null) return;

    setState(() {
      _isContacting = true;
    });

    try {
      // Check for existing inquiry with this property owner
      final inquiries = await ref
          .read(inquiryRepositoryProvider)
          .getOwnerInquiries();

      // Find inquiry for this property, if one already exists.
      final matchingInquiries = inquiries
          .where((inquiry) => inquiry.property?.id == property.id)
          .toList();
      final existingInquiry = matchingInquiries.isEmpty
          ? null
          : matchingInquiries.first;

      if (existingInquiry != null) {
        // Existing inquiry found, navigate to chat
        if (!mounted) return;
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => ChatScreen(
              inquiryId: existingInquiry.publicId,
              title: 'Chat: ${property.title}',
            ),
          ),
        );
        setState(() {
          _isContacting = false;
        });
        return;
      }

      // No existing inquiry, show contact sheet
      if (!mounted) return;
      final message = await showModalBottomSheet<String>(
        context: context,
        isScrollControlled: true,
        builder: (context) => _ContactOwnerSheet(propertyTitle: property.title),
      );

      if (message == null || message.trim().isEmpty) {
        setState(() {
          _isContacting = false;
        });
        return;
      }

      // Create new inquiry
      await ref
          .read(propertyRepositoryProvider)
          .contactOwner(propertyId: property.id, message: message.trim());

      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Inquiry sent to owner')));
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error.toString()),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isContacting = false;
        });
      }
    }
  }

  Future<void> _handleScheduleSiteVisit() async {
    final property = _property;
    if (property == null) return;

    final authState = ref.read(authStateProvider);
    if (!authState.isAuthenticated) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Please sign in to schedule an on-site visit'),
          action: SnackBarAction(
            label: 'Sign in',
            onPressed: () {
              Navigator.of(
                context,
              ).push(MaterialPageRoute(builder: (_) => const LoginScreen()));
            },
          ),
        ),
      );
      return;
    }

    final message = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _ScheduleSiteVisitSheet(property: property),
    );

    if (message == null || message.trim().isEmpty) return;

    setState(() {
      _isContacting = true;
    });

    try {
      final inquiries = await ref
          .read(inquiryRepositoryProvider)
          .getOwnerInquiries();
      final matching = inquiries
          .where((i) => i.property?.id == property.id)
          .toList();
      final existing = matching.isEmpty ? null : matching.first;

      if (existing != null) {
        await ref
            .read(inquiryRepositoryProvider)
            .sendMessage(existing.publicId, message);
        if (!mounted) return;
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => ChatScreen(
              inquiryId: existing.publicId,
              title: 'Chat: ${property.title}',
            ),
          ),
        );
      } else {
        await ref
            .read(propertyRepositoryProvider)
            .contactOwner(propertyId: property.id, message: message);
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Viewing request sent to the owner.'),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.toString()),
            backgroundColor: Theme.of(context).colorScheme.error,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isContacting = false;
        });
      }
    }
  }

  Future<void> _handleWhatsAppConnect() async {
    final property = _property;
    if (property == null) return;

    HapticFeedback.selectionClick();

    final phone = property.whatsAppNumber;
    if (phone == null) return;

    final priceStr = property.price != null
        ? formatMoney(property.price, property.currency, fractionDigits: 0)
        : '';
    final text =
        'Hello! I am interested in "${property.title}" (Ref: ${property.id}) on DaBroker${priceStr.isNotEmpty ? ' for $priceStr' : ''}. Is it available for a viewing?';

    final uri = Uri.parse(
      'https://wa.me/$phone?text=${Uri.encodeComponent(text)}',
    );
    try {
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Unable to open WhatsApp on this device.'),
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not launch WhatsApp: $e')),
        );
      }
    }
  }

  Future<void> _toggleAvailability(bool value) async {
    if (_property == null) return;

    try {
      final updatedProperty = await ref
          .read(propertyRepositoryProvider)
          .updateProperty(_property!.id, {'is_available': value});

      setState(() {
        _property = updatedProperty;
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              value
                  ? 'Property is now available'
                  : 'Property is now unavailable',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to update availability: $e')),
        );
      }
    }
  }

  Future<void> _confirmDelete(BuildContext context, String propertyId) async {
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

    if (confirmed == true) {
      // Capture navigator & messenger before the async gap to avoid using
      // the passed BuildContext after awaiting.
      // ignore: use_build_context_synchronously
      final navigator = Navigator.of(context);
      // ignore: use_build_context_synchronously
      final messenger = ScaffoldMessenger.of(context);

      try {
        await ref
            .read(propertyListProvider.notifier)
            .deleteProperty(propertyId);
        if (!mounted) return;
        navigator.pop(); // Return to list
        messenger.showSnackBar(
          const SnackBar(content: Text('Property deleted successfully')),
        );
      } catch (e) {
        if (!mounted) return;
        messenger.showSnackBar(
          SnackBar(content: Text('Failed to delete property: $e')),
        );
      }
    }
  }

  String? _formatLocation(String? city, String? state) {
    if ((city?.isEmpty ?? true) && (state?.isEmpty ?? true)) return null;
    if (city != null && state != null) return '$city, $state';
    return city ?? state;
  }

  String _formatPrice(double? price, String? currency) {
    if (price == null) return 'Contact for price';
    final code = (currency ?? 'USD').toUpperCase();
    final number = NumberFormat.compact();
    return '$code ${number.format(price)}';
  }

  List<String> _formatAmenities(List<String> raw) {
    final normalized = raw
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .map(_titleCase)
        .toSet()
        .toList();
    normalized.sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return normalized;
  }

  List<MapEntry<String, dynamic>> _sortedMetadata(
    Map<String, dynamic>? raw, {
    Set<String> excludeNormalizedKeys = const {},
  }) {
    if (raw == null || raw.isEmpty) return const [];

    final entries = raw.entries
        .where((e) => e.key.trim().isNotEmpty)
        .where((e) => !_shouldHideMetadataKey(e.key))
        .where((e) => _isUsefulMetadataValue(e.value))
        .where(
          (e) => !excludeNormalizedKeys.contains(_normalizeMetadataKey(e.key)),
        )
        .toList();
    entries.sort((a, b) {
      return _formatMetadataKey(
        a.key,
      ).toLowerCase().compareTo(_formatMetadataKey(b.key).toLowerCase());
    });
    return entries;
  }

  _KeyFactsResult _extractKeyFacts(Property property) {
    final metadata = property.metadata ?? const <String, dynamic>{};

    String? findValue(List<String> matchers) {
      for (final entry in metadata.entries) {
        final normalizedKey = _normalizeMetadataKey(entry.key);
        for (final matcher in matchers) {
          if (normalizedKey == matcher) {
            final value = _formatMetadataValue(entry.value);
            if (value != '-' && value.trim().isNotEmpty) return value;
          }
        }
      }
      return null;
    }

    String? findValueByContains(List<String> needles) {
      for (final entry in metadata.entries) {
        final normalizedKey = _normalizeMetadataKey(entry.key);
        for (final needle in needles) {
          if (normalizedKey.contains(needle)) {
            final value = _formatMetadataValue(entry.value);
            if (value != '-' && value.trim().isNotEmpty) return value;
          }
        }
      }
      return null;
    }

    String? findKeyNormalized(List<String> matchers, {bool contains = false}) {
      for (final entry in metadata.entries) {
        final normalizedKey = _normalizeMetadataKey(entry.key);
        for (final matcher in matchers) {
          final matches = contains
              ? normalizedKey.contains(matcher)
              : normalizedKey == matcher;
          if (matches) return normalizedKey;
        }
      }
      return null;
    }

    final facts = <_KeyFact>[];
    final consumed = <String>{};

    void add(String label, String? value, {String? consumedKey}) {
      if (value == null) return;
      final trimmed = value.trim();
      if (trimmed.isEmpty || trimmed == '-') return;
      facts.add(_KeyFact(label: label, value: trimmed));
      if (consumedKey != null) consumed.add(consumedKey);
    }

    final bedsKey = findKeyNormalized(const [
      'bedrooms',
      'beds',
      'bed_rooms',
      'bedroom_count',
    ]);
    add(
      'Beds',
      findValue(const ['bedrooms', 'beds', 'bed_rooms', 'bedroom_count']),
      consumedKey: bedsKey,
    );

    final bathsKey = findKeyNormalized(const [
      'bathrooms',
      'baths',
      'bath_rooms',
      'bathroom_count',
    ]);
    add(
      'Baths',
      findValue(const ['bathrooms', 'baths', 'bath_rooms', 'bathroom_count']),
      consumedKey: bathsKey,
    );

    final parkingKey = findKeyNormalized(const [
      'parking',
      'parking_spaces',
      'garage',
      'garage_spaces',
    ]);
    add(
      'Parking',
      findValue(const ['parking', 'parking_spaces', 'garage', 'garage_spaces']),
      consumedKey: parkingKey,
    );

    final floorKey = findKeyNormalized(const [
      'floor',
      'floor_number',
      'level',
    ]);
    add(
      'Floor',
      findValue(const ['floor', 'floor_number', 'level']),
      consumedKey: floorKey,
    );

    final furnishedKey = findKeyNormalized(const [
      'furnished',
      'furnishing',
      'furnish_status',
    ], contains: false);
    add(
      'Furnishing',
      findValue(const ['furnished', 'furnishing', 'furnish_status']) ??
          findValueByContains(const ['furnish']),
      consumedKey:
          furnishedKey ?? findKeyNormalized(const ['furnish'], contains: true),
    );

    final petKey = findKeyNormalized(const [
      'pet_friendly',
      'pets_allowed',
      'pets',
    ], contains: false);
    add(
      'Pets',
      findValue(const ['pet_friendly', 'pets_allowed', 'pets']) ??
          findValueByContains(const ['pet']),
      consumedKey: petKey ?? findKeyNormalized(const ['pet'], contains: true),
    );

    final hoaKey = findKeyNormalized(const [
      'hoa_fee',
      'association_fee',
      'maintenance_fee',
    ], contains: false);
    add(
      'Fees',
      findValue(const ['hoa_fee', 'association_fee', 'maintenance_fee']) ??
          findValueByContains(const ['hoa', 'fee', 'maintenance']),
      consumedKey:
          hoaKey ??
          findKeyNormalized(const [
            'hoa',
            'association',
            'maintenance',
          ], contains: true),
    );

    final lotKey = findKeyNormalized(const [
      'lot_size',
      'land_size',
      'plot_size',
    ], contains: false);
    add(
      'Lot',
      findValue(const ['lot_size', 'land_size', 'plot_size']) ??
          findValueByContains(const ['lot', 'land', 'plot']),
      consumedKey:
          lotKey ??
          findKeyNormalized(const ['lot', 'land', 'plot'], contains: true),
    );

    // Keep the section compact.
    final cappedFacts = facts.take(8).toList();
    return _KeyFactsResult(
      facts: cappedFacts,
      consumedNormalizedKeys: consumed,
    );
  }

  String _normalizeMetadataKey(String raw) {
    return raw
        .trim()
        .toLowerCase()
        .replaceAll('-', '_')
        .replaceAll(RegExp(r'\s+'), '_');
  }

  bool _shouldHideMetadataKey(String rawKey) {
    final key = _normalizeMetadataKey(rawKey);
    if (key.isEmpty) return true;
    if (key.startsWith('_')) return true;
    if (key.contains('internal')) return true;
    if (key == 'pivot') return true;
    if (key == 'deleted_at') return true;
    return false;
  }

  bool _isUsefulMetadataValue(Object? value) {
    if (value == null) return false;
    if (value is String) {
      final trimmed = value.trim();
      if (trimmed.isEmpty) return false;
      if (trimmed.toLowerCase() == 'null') return false;
      return true;
    }
    if (value is Iterable) return value.isNotEmpty;
    if (value is Map) return value.isNotEmpty;
    return true;
  }

  String _formatMetadataKey(String raw) {
    final cleaned = raw.replaceAll('_', ' ').replaceAll('-', ' ').trim();
    return _titleCase(cleaned);
  }

  String _formatMetadataValue(Object? value) {
    if (value == null) return '-';
    if (value is bool) return value ? 'Yes' : 'No';
    if (value is num) {
      if (value is int) return value.toString();
      final number = NumberFormat('#,##0.##', 'en_US');
      return number.format(value);
    }
    if (value is String) {
      final trimmed = value.trim();
      if (trimmed.isEmpty) return '-';
      final parsed = DateTime.tryParse(trimmed);
      if (parsed != null) {
        return DateFormat.yMMMd().format(parsed);
      }
      return trimmed;
    }
    return value.toString();
  }

  String _titleCase(String value) {
    final words = value
        .split(RegExp(r'\s+'))
        .map((w) => w.trim())
        .where((w) => w.isNotEmpty)
        .toList();
    return words
        .map((w) => w[0].toUpperCase() + w.substring(1).toLowerCase())
        .join(' ');
  }

  String _formatTimeAgo(DateTime value) {
    final now = DateTime.now();
    final diff = now.difference(value);

    if (diff.inMinutes < 1) return 'just now';
    if (diff.inHours < 1) return '${diff.inMinutes}m ago';
    if (diff.inDays < 1) return '${diff.inHours}h ago';
    if (diff.inDays < 30) return '${diff.inDays}d ago';

    final months = (diff.inDays / 30).floor();
    if (months < 12) return '${months}mo ago';

    final years = (diff.inDays / 365).floor();
    return '${years}y ago';
  }
}

class _GallerySection extends StatelessWidget {
  const _GallerySection({
    required this.controller,
    required this.currentIndex,
    required this.media,
    required this.propertyId,
  });

  final PageController controller;
  final int currentIndex;
  final List<PropertyMedia>? media;
  final String propertyId;

  @override
  Widget build(BuildContext context) {
    final images = media ?? const [];

    if (images.isEmpty) {
      final colorScheme = Theme.of(context).colorScheme;
      return AspectRatio(
        aspectRatio: 16 / 9,
        child: Container(
          color: colorScheme.primary.withAlpha((0.08 * 255).round()),
          child: const Center(child: Icon(Icons.home_outlined, size: 64)),
        ),
      );
    }

    return Stack(
      alignment: Alignment.bottomCenter,
      children: [
        Hero(
          tag: 'property_image_$propertyId',
          child: AspectRatio(
            aspectRatio: 16 / 9,
            child: PageView.builder(
            controller: controller,
            itemCount: images.length,
            itemBuilder: (_, index) {
              final item = images[index];
              final url = ImageHelper.fixUrl(item.previewUrl ?? item.url ?? '');
              return CachedNetworkImage(
                imageUrl: url,
                fit: BoxFit.cover,
                memCacheWidth: 1080, // Optimize memory usage for detail view
                placeholder: (_, __) => Container(
                  color: Theme.of(
                    context,
                  ).colorScheme.primary.withAlpha((0.08 * 255).round()),
                  child: const Center(
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
                errorWidget: (_, __, ___) => Container(
                  color: Theme.of(
                    context,
                  ).colorScheme.primary.withAlpha((0.08 * 255).round()),
                  child: const Center(
                    child: Icon(Icons.broken_image_outlined, size: 48),
                  ),
                ),
              );
            },
          ),
          ),
        ),
        if (images.length > 1)
          Positioned(
            right: 16,
            bottom: 16,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.black.withAlpha(150),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.grid_view, size: 14, color: Colors.white),
                  const SizedBox(width: 6),
                  Text(
                    '1/${images.length}', // Display all photos count
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _DecisionSnapshotCard extends StatelessWidget {
  const _DecisionSnapshotCard({required this.property});

  final Property property;

  @override
  Widget build(BuildContext context) {
    final surface = Theme.of(context).colorScheme.surfaceContainerHighest;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    final price = property.price;
    final size = property.size;
    final unit = property.sizeUnit ?? 'unit';
    final currency = (property.currency ?? 'USD').toUpperCase();
    final number = NumberFormat.compact();

    String fmtMoney(double? value) {
      if (value == null) return '-';
      return '$currency ${number.format(value)}';
    }

    String fmtUnitPrice() {
      if (price == null || size == null || size <= 0) return '-';
      return '$currency ${number.format(price / size)}/$unit';
    }

    final history = (property.priceHistory ?? const <dynamic>[])
        .whereType<PropertyPriceHistory>()
        .toList();
    history.sort((a, b) {
      final aDate = a.changedAt ?? DateTime.fromMillisecondsSinceEpoch(0);
      final bDate = b.changedAt ?? DateTime.fromMillisecondsSinceEpoch(0);
      return bDate.compareTo(aDate);
    });

    String fmtLastMove() {
      if (history.isEmpty) return '-';
      final latest = history.first;
      final diff = (latest.newPrice ?? 0) - (latest.oldPrice ?? 0);
      final sign = diff > 0 ? '+' : '';
      final date = latest.changedAt != null
          ? DateFormat.yMMMd().format(latest.changedAt!)
          : null;
      final amount = '$sign$currency ${number.format(diff.abs())}';
      return date == null ? amount : '$amount · $date';
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Decision snapshot',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: muted),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _SnapshotItem(
                  label: 'Unit price',
                  value: fmtUnitPrice(),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _SnapshotItem(
                  label: 'Last price move',
                  value: fmtLastMove(),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _SnapshotItem(
                  label: 'Listed',
                  value: property.createdAt != null
                      ? DateFormat.yMMMd().format(property.createdAt!)
                      : '-',
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _SnapshotItem(
                  label: 'Price',
                  value: fmtMoney(property.price),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SnapshotItem extends StatelessWidget {
  const _SnapshotItem({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(color: muted),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(
            context,
          ).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
        ),
      ],
    );
  }
}

class _KeyFact {
  const _KeyFact({required this.label, required this.value});

  final String label;
  final String value;
}

class _KeyFactsResult {
  const _KeyFactsResult({
    required this.facts,
    required this.consumedNormalizedKeys,
  });

  final List<_KeyFact> facts;
  final Set<String> consumedNormalizedKeys;
}

class _InfoChip extends StatelessWidget {
  const _InfoChip({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final surface = Theme.of(context).colorScheme.surfaceContainerHighest;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: muted),
          ),
          Text(
            value,
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}

class PropertyDetailSkeleton extends StatelessWidget {
  const PropertyDetailSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        children: const [
          SkeletonBox(width: double.infinity, height: 220, borderRadius: 0),
          SizedBox(height: 24),
          SkeletonBox(width: 180, height: 24),
          SizedBox(height: 12),
          SkeletonBox(width: 140, height: 16),
          SizedBox(height: 24),
          SkeletonBox(width: double.infinity, height: 100),
          SizedBox(height: 24),
          SkeletonBox(width: double.infinity, height: 160),
        ],
      ),
    );
  }
}

class _ContactOwnerSheet extends StatefulWidget {
  const _ContactOwnerSheet({required this.propertyTitle});

  final String propertyTitle;

  @override
  State<_ContactOwnerSheet> createState() => _ContactOwnerSheetState();
}

class _ContactOwnerSheetState extends State<_ContactOwnerSheet> {
  final _messageController = TextEditingController();
  final _formKey = GlobalKey<FormState>();

  @override
  void dispose() {
    _messageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
        left: 20,
        right: 20,
        top: 24,
      ),
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Contact Owner',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            Text(
              'Send a quick note about "${widget.propertyTitle}"',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _messageController,
              maxLines: 5,
              decoration: const InputDecoration(
                hintText: 'Tell the owner what interests you... ',
              ),
              validator: (value) {
                if (value == null || value.trim().isEmpty) {
                  return 'Please enter a message';
                }
                return null;
              },
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () {
                  if (!_formKey.currentState!.validate()) return;
                  Navigator.of(context).pop(_messageController.text.trim());
                },
                child: const Text('Send'),
              ),
            ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
  }
}

class _ScheduleSiteVisitSheet extends StatefulWidget {
  final Property property;

  const _ScheduleSiteVisitSheet({required this.property});

  @override
  State<_ScheduleSiteVisitSheet> createState() =>
      _ScheduleSiteVisitSheetState();
}

class _ScheduleSiteVisitSheetState extends State<_ScheduleSiteVisitSheet> {
  late DateTime _selectedDate;
  String _selectedSlot = 'Morning (09:00 AM - 12:00 PM)';
  final _noteController = TextEditingController();

  final List<String> _slots = const [
    'Morning (09:00 AM - 12:00 PM)',
    'Afternoon (12:00 PM - 04:00 PM)',
    'Evening (04:00 PM - 07:00 PM)',
  ];

  @override
  void initState() {
    super.initState();
    _selectedDate = DateTime.now().add(const Duration(days: 1));
  }

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 60)),
    );
    if (picked != null) {
      setState(() {
        _selectedDate = picked;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final dateStr = DateFormat('EEEE, MMM d, yyyy').format(_selectedDate);

    return Container(
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 16,
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: colorScheme.outlineVariant,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Request a free viewing',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Choose a date and time to propose to the owner of "${widget.property.title}".',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 20),

            // Date Selection Card
            Text(
              'Preferred viewing date',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            InkWell(
              onTap: _pickDate,
              borderRadius: BorderRadius.circular(12),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                decoration: BoxDecoration(
                  border: Border.all(color: colorScheme.outlineVariant),
                  borderRadius: BorderRadius.circular(12),
                  color: colorScheme.surfaceContainerHighest.withAlpha(50),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.calendar_month_rounded,
                          color: colorScheme.primary,
                          size: 20,
                        ),
                        const SizedBox(width: 12),
                        Text(
                          dateStr,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                    Text(
                      'Change',
                      style: TextStyle(
                        color: colorScheme.primary,
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),

            // Time Slot
            Text(
              'Preferred Time Slot',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Column(
              children: _slots.map((slot) {
                final isSelected = _selectedSlot == slot;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: InkWell(
                    onTap: () {
                      setState(() {
                        _selectedSlot = slot;
                      });
                    },
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? colorScheme.primaryContainer.withAlpha(100)
                            : colorScheme.surface,
                        border: Border.all(
                          color: isSelected
                              ? colorScheme.primary
                              : colorScheme.outlineVariant,
                          width: isSelected ? 1.5 : 1.0,
                        ),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            isSelected
                                ? Icons.check_circle_rounded
                                : Icons.radio_button_unchecked,
                            color: isSelected
                                ? colorScheme.primary
                                : colorScheme.outline,
                            size: 20,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              slot,
                              style: TextStyle(
                                fontWeight: isSelected
                                    ? FontWeight.bold
                                    : FontWeight.normal,
                                color: isSelected
                                    ? colorScheme.onSurface
                                    : colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),

            const SizedBox(height: 16),

            // Notes field
            Text(
              'Special Requests / Notes (Optional)',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _noteController,
              maxLines: 3,
              decoration: InputDecoration(
                hintText:
                    'e.g. Would like to verify boundary beacons and land title copy...',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),

            const SizedBox(height: 24),

            // Submit Button
            SizedBox(
              height: 52,
              child: ElevatedButton.icon(
                onPressed: () {
                  HapticFeedback.mediumImpact();
                  final noteText = _noteController.text.trim();
                  final notePart = noteText.isNotEmpty ? '\nNote: $noteText' : '';
                  final message =
                      '📅 [SITE VISIT REQUEST]\nProperty: ${widget.property.title}\nDate: $dateStr\nTime: $_selectedSlot$notePart\nStatus: Pending Confirmation';
                  Navigator.of(context).pop(message);
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: colorScheme.primary,
                  foregroundColor: colorScheme.onPrimary,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                icon: const Icon(Icons.send_rounded, size: 18),
                label: const Text(
                  'Send viewing request',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OwnerCard extends StatelessWidget {
  const _OwnerCard({
    required this.owner,
    this.onContact,
    this.onWhatsApp,
  });

  final PropertyUserSummary owner;
  final VoidCallback? onContact;
  final VoidCallback? onWhatsApp;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colorScheme.outlineVariant),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 28,
            backgroundColor: colorScheme.primary.withAlpha((0.1 * 255).round()),
            child: Text(
              owner.name?.isNotEmpty == true ? owner.name![0].toUpperCase() : '?',
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(color: colorScheme.primary),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  owner.name ?? 'Unknown',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                if (owner.preferredRole != null)
                  Text(
                    owner.formattedRole,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
          if (onWhatsApp != null)
            IconButton(
              tooltip: 'Chat on WhatsApp',
              onPressed: onWhatsApp,
              icon: const Icon(
                Icons.chat_bubble_outline_rounded,
                color: Color(0xFF25D366),
              ),
            ),
          if (onContact != null)
            IconButton(
              tooltip: 'Message in App',
              onPressed: onContact,
              icon: const Icon(Icons.chat_bubble_outline),
            ),
        ],
      ),
    );
  }
}

class _RoomsSection extends StatelessWidget {
  final List<Room> rooms;
  final String currency;

  const _RoomsSection({required this.rooms, required this.currency});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Rooms Available',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 12),
        ...rooms.map((room) => Card(
          elevation: 0,
          margin: const EdgeInsets.only(bottom: 8),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(
              color: Theme.of(context).colorScheme.outlineVariant,
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      room.name,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                    ),
                    Text(
                      '$currency ${NumberFormat.compact().format(room.price)}',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: Theme.of(context).colorScheme.primary,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Icon(
                      room.isAvailable ? Icons.check_circle : Icons.cancel,
                      size: 16,
                      color: room.isAvailable ? Colors.green : Colors.red,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      room.isAvailable ? 'Available' : 'Occupied',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: room.isAvailable ? Colors.green : Colors.red,
                      ),
                    ),
                  ],
                ),
                if (room.features.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: room.features.map((f) => Chip(
                      label: Text(f),
                      visualDensity: VisualDensity.compact,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    )).toList(),
                  ),
                ],
                if (room.description?.isNotEmpty ?? false) ...[
                  const SizedBox(height: 8),
                  Text(
                    room.description!,
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ],
              ],
            ),
          ),
        )),
      ],
    );
  }
}
