import 'package:intl/intl.dart';

enum NotificationCategory {
  /// Conversations the account started about other people's listings.
  inquiries,

  /// Enquiries other people sent about the account's listings.
  receivedInquiries,

  /// The account's own saved properties.
  favorites,

  /// People who saved the account's listings.
  interestedBuyers,
  bookings,
  reservations,
}

extension NotificationCategoryPath on NotificationCategory {
  String get pathSegment {
    switch (this) {
      case NotificationCategory.inquiries:
        return 'inquiries';
      case NotificationCategory.receivedInquiries:
        return 'received-inquiries';
      case NotificationCategory.favorites:
        return 'favorites';
      case NotificationCategory.interestedBuyers:
        return 'interested-buyers';
      case NotificationCategory.bookings:
        return 'bookings';
      case NotificationCategory.reservations:
        return 'reservations';
    }
  }

  String get label {
    switch (this) {
      case NotificationCategory.inquiries:
        return 'My chats';
      case NotificationCategory.receivedInquiries:
        return 'Enquiries';
      case NotificationCategory.favorites:
        return 'Favourites';
      case NotificationCategory.interestedBuyers:
        return 'Interested buyers';
      case NotificationCategory.bookings:
        return 'Bookings';
      case NotificationCategory.reservations:
        return 'Reservations';
    }
  }
}

class NotificationItem {
  const NotificationItem({
    required this.id,
    required this.title,
    required this.body,
    required this.createdAt,
    required this.isRead,
    required this.category,
    this.relatedPropertyId,
    this.metadata,
  });

  final String id;
  final String title;
  final String body;
  final DateTime createdAt;
  final bool isRead;
  final NotificationCategory category;
  final String? relatedPropertyId;
  final Map<String, dynamic>? metadata;

  factory NotificationItem.fromJson(
    Map<String, dynamic> json,
    NotificationCategory category,
  ) {
    if (category == NotificationCategory.inquiries ||
        category == NotificationCategory.receivedInquiries) {
      final property = json['property'] as Map<String, dynamic>? ?? {};
      final sender = json['sender'] as Map<String, dynamic>? ?? {};
      final title = (json['conversation_title'] ?? property['title'] ?? '')
          .toString()
          .trim();
      final subject = title.isEmpty || title.toLowerCase() == 'unknown property'
          ? 'Enquiry'
          : title;
      final received = category == NotificationCategory.receivedInquiries;
      return NotificationItem(
        id: json['public_id'] as String? ?? json['id'].toString(),
        title: received
            ? 'Enquiry from ${sender['name'] ?? 'a buyer'}: $subject'
            : 'Chat: $subject',
        body: json['message'] as String? ?? 'No message',
        createdAt:
            DateTime.tryParse(json['created_at'] as String? ?? '')?.toLocal() ??
            DateTime.now(),
        // Each side of a conversation has its own read marker.
        isRead: json[received ? 'read_at' : 'buyer_read_at'] != null,
        category: category,
        relatedPropertyId:
            property['public_id']?.toString() ?? property['id']?.toString(),
        metadata: {
          ...json,
          'inquiry_id': json['public_id'] as String? ?? json['id'].toString(),
        },
      );
    } else if (category == NotificationCategory.interestedBuyers) {
      final property = json['property'] as Map<String, dynamic>? ?? {};
      final buyer = json['buyer'] as Map<String, dynamic>? ?? {};
      return NotificationItem(
        id: json['id']?.toString() ?? '',
        title: 'New interested buyer',
        body:
            '${buyer['name'] ?? 'Someone'} saved ${property['title'] ?? 'your property'}',
        createdAt:
            DateTime.tryParse(json['favorited_at'] as String? ?? '') ??
            DateTime.now(),
        isRead: json['owner_read_at'] != null,
        category: category,
        relatedPropertyId: property['id']?.toString(),
        metadata: const {},
      );
    } else if (category == NotificationCategory.favorites) {
      // Older responses mixed interested buyers into this list.
      final isProperty = json['owner'] != null || json['price'] != null;

      if (isProperty) {
        // Buyer's favorite property
        final owner = json['owner'] as Map<String, dynamic>? ?? {};
        final address = json['address'] as String?;
        final city = json['city'] as String?;
        final state = json['state'] as String?;
        final country = json['country'] as String?;

        // Build location string from available components
        final location = [
          address,
          city,
          state,
          country,
        ].where((part) => part != null && part.isNotEmpty).join(', ');

        // Extract property ID safely - could be string or int
        final propertyId = json['id'];
        final propertyIdStr = propertyId != null ? propertyId.toString() : '';

        return NotificationItem(
          id: propertyIdStr,
          title: json['title'] as String? ?? 'Property',
          body:
              '${owner['name'] ?? 'Listed by'} • ${location.isNotEmpty ? location : 'Location unavailable'}',
          createdAt:
              DateTime.tryParse(
                json['created_at'] as String? ?? '',
              )?.toLocal() ??
              DateTime.now(),
          isRead: true,
          category: category,
          relatedPropertyId: propertyIdStr.isNotEmpty ? propertyIdStr : null,
          metadata: json,
        );
      } else {
        // Owner's interested buyers
        final property = json['property'] as Map<String, dynamic>? ?? {};
        final buyer = json['user'] as Map<String, dynamic>? ?? {};
        return NotificationItem(
          id: json['public_id'] as String? ?? json['id'].toString(),
          title: 'New Interested Buyer',
          body:
              '${buyer['name'] ?? 'Someone'} liked ${property['title'] ?? 'your property'}',
          createdAt:
              DateTime.tryParse(
                json['created_at'] as String? ?? '',
              )?.toLocal() ??
              DateTime.now(),
          isRead: json['owner_read_at'] != null,
          category: category,
          relatedPropertyId:
              property['public_id']?.toString() ?? property['id']?.toString(),
          metadata: {},
        );
      }
    } else if (category == NotificationCategory.bookings ||
        category == NotificationCategory.reservations) {
      final lodging = json['lodging'] as Map<String, dynamic>? ?? {};
      final user = json['user'] as Map<String, dynamic>? ?? {};
      final isHostView = category == NotificationCategory.reservations;

      final title = lodging['title']?.toString() ?? 'Accommodation';
      final start = DateTime.tryParse('${json['check_in']}');
      final end = DateTime.tryParse('${json['check_out']}');
      final dates = start == null || end == null
          ? 'Dates unavailable'
          : '${(start.year == end.year ? DateFormat.MMMd() : DateFormat.yMMMd()).format(start)} – ${DateFormat.yMMMd().format(end)}';
      final body = isHostView ? '${user['name'] ?? 'Guest'} · $dates' : dates;

      return NotificationItem(
        id: json['id'].toString(),
        title: title,
        body: body,
        createdAt:
            DateTime.tryParse(json['created_at'] as String? ?? '')?.toLocal() ??
            DateTime.now(),
        isRead: true, // Bookings don't have a read state in this context yet
        category: category,
        relatedPropertyId: lodging['id']?.toString(),
        metadata: json,
      );
    }

    return NotificationItem(
      id: json['id'].toString(),
      title: json['title'] as String? ?? 'Notification',
      body: json['body'] as String? ?? '',
      createdAt:
          DateTime.tryParse(json['created_at'] as String? ?? '')?.toLocal() ??
          DateTime.now(),
      isRead: json['is_read'] as bool? ?? false,
      category: category,
      relatedPropertyId: (json['property_id'] ?? json['related_id'])
          ?.toString(),
      metadata:
          (json['metadata'] as Map<String, dynamic>?) ?? <String, dynamic>{},
    );
  }
}
