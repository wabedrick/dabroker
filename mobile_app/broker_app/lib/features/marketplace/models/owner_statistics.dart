const ownerStatisticsRanges = [7, 30, 90, 365];

class OwnerListingStatistics {
  const OwnerListingStatistics({
    required this.id,
    required this.title,
    required this.status,
    required this.enquiries,
    required this.saves,
  });
  final String id;
  final String title;
  final String status;
  final int enquiries;
  final int saves;
}

class OwnerStatisticsPage {
  OwnerStatisticsPage({
    required Iterable<OwnerListingStatistics> items,
    required this.page,
    required this.lastPage,
  }) : items = List.unmodifiable(items);
  final List<OwnerListingStatistics> items;
  final int page;
  final int lastPage;
}

class OwnerStatisticsFailure implements Exception {
  const OwnerStatisticsFailure(this.message, {this.statusCode});
  final String message;
  final int? statusCode;
  bool get accessDenied => statusCode == 403;
  static const accessDeniedMessage =
      'Advanced statistics are not included in your current plan for this country.';
  @override
  String toString() => message;
}
