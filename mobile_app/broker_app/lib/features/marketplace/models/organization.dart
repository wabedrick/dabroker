import 'listing_organization.dart';

/// An organization the account represents or works for.
class OrganizationSummary {
  const OrganizationSummary({
    required this.id,
    required this.name,
    required this.isRepresentative,
    required this.canList,
  });
  final String id;
  final String name;
  final bool isRepresentative;

  /// Whether this account may list properties for the organization.
  final bool canList;

  ListingOrganization get asListingOwner => (id: id, name: name);

  /// Whether the account can pick this organization as a listing's owner.
  /// Some flows (such as subscriptions) are open to representatives only.
  bool selectable({required bool representativeOnly}) =>
      canList && (!representativeOnly || isRepresentative);
}

class OrganizationMember {
  const OrganizationMember({
    required this.userId,
    required this.name,
    this.pending = false,
  });
  final int userId;
  final String name;

  /// Invited but not yet accepted: no staff access until they accept.
  final bool pending;
}

/// A staff invitation waiting for this account to accept or decline.
class OrganizationInvitation {
  const OrganizationInvitation({required this.id, required this.name});

  /// The organization's public ID.
  final String id;
  final String name;
}

class OrganizationPage<T> {
  OrganizationPage({
    required Iterable<T> items,
    required this.page,
    required this.hasNext,
  }) : items = List.unmodifiable(items);
  final List<T> items;
  final int page;
  final bool hasNext;
}

class OrganizationFailure implements Exception {
  const OrganizationFailure(this.message);
  final String message;
  @override
  String toString() => message;
}
