import 'package:broker_app/core/widgets/app_feedback.dart';
import 'package:broker_app/core/providers/app_providers.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class OwnerStatisticsScreen extends ConsumerStatefulWidget {
  const OwnerStatisticsScreen({
    super.key,
    required this.country,
    this.organization,
  });
  final String country;
  final String? organization;
  @override
  ConsumerState<OwnerStatisticsScreen> createState() => _OwnerStatisticsState();
}

class _OwnerStatisticsState extends ConsumerState<OwnerStatisticsScreen> {
  late Future<Map<String, dynamic>> _result;
  int _days = 30;
  int _page = 1;
  @override
  void initState() {
    super.initState();
    _result = _load();
  }

  Future<Map<String, dynamic>> _load() async {
    final response = await ref
        .read(dioClientProvider)
        .dio
        .get(
          '/owner/statistics',
          queryParameters: {
            'country': widget.country,
            'days': _days,
            'page': _page,
            if (widget.organization != null)
              'organization': widget.organization,
          },
        );
    return Map<String, dynamic>.from(response.data as Map);
  }

  void _refresh() => setState(() {
    _result = _load();
  });
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Listing statistics')),
    body: Column(
      children: [
        DropdownButton<int>(
          value: _days,
          items: [7, 30, 90, 365]
              .map(
                (days) => DropdownMenuItem(
                  value: days,
                  child: Text('Last $days days'),
                ),
              )
              .toList(),
          onChanged: (days) {
            if (days != null) {
              _days = days;
              _page = 1;
              _refresh();
            }
          },
        ),
        Padding(
          padding: const EdgeInsets.all(12),
          child: Text(
            '${widget.organization == null ? 'Personal listings' : 'Organization listings'} in the selected country. Enquiries count new conversations; saves count current favourites added in this period. These are not confirmed sales.',
          ),
        ),
        Expanded(
          child: FutureBuilder<Map<String, dynamic>>(
            future: _result,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snapshot.hasError) {
                final error = snapshot.error;
                if (error is DioException &&
                    error.response?.statusCode == 403) {
                  return const Center(
                    child: Text(
                      'Advanced statistics are not included in your current plan for this country.',
                    ),
                  );
                }
                return Center(
                  child: AppNotice.error(
                    message: "Could not load statistics.",
                    actionLabel: 'Retry',
                    onAction: _refresh,
                  ),
                );
              }
              final result = snapshot.data!;
              final items = result['data'] as List;
              return ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  if (items.isEmpty) const Text('No listings in this country.'),
                  for (final item in items)
                    ListTile(
                      title: Text(item['title'] as String),
                      subtitle: Text(
                        '${item['status']} · ${item['enquiries']} enquiries · ${item['saves']} saves',
                      ),
                    ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      TextButton(
                        onPressed: _page > 1
                            ? () {
                                _page--;
                                _refresh();
                              }
                            : null,
                        child: const Text('Previous'),
                      ),
                      TextButton(
                        onPressed: _page < (result['last_page'] as int)
                            ? () {
                                _page++;
                                _refresh();
                              }
                            : null,
                        child: const Text('Next'),
                      ),
                    ],
                  ),
                ],
              );
            },
          ),
        ),
      ],
    ),
  );
}
