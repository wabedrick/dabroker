import 'package:broker_app/core/providers/app_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class MarketplaceCatalogScreen extends ConsumerStatefulWidget {
  const MarketplaceCatalogScreen({super.key});

  @override
  ConsumerState<MarketplaceCatalogScreen> createState() =>
      _MarketplaceCatalogScreenState();
}

class _MarketplaceCatalogScreenState
    extends ConsumerState<MarketplaceCatalogScreen> {
  late Future<Map<String, dynamic>> _catalog;
  List<dynamic> _countries = [];
  String? _countryCode;

  @override
  void initState() {
    super.initState();
    _catalog = _load();
  }

  Future<Map<String, dynamic>> _load() async {
    final dio = ref.read(dioClientProvider).dio;
    if (_countryCode == null) {
      final markets = await dio.get<Map<String, dynamic>>('/marketplace/countries');
      _countries = markets.data?['data'] as List<dynamic>? ?? [];
      if (_countries.isEmpty) return {'country': <String, dynamic>{}, 'offers': []};
      _countryCode = _countries.first['code'] as String;
    }
    final response = await dio.get<Map<String, dynamic>>('/marketplace/catalog/$_countryCode');
    return Map<String, dynamic>.from(response.data!['data'] as Map);
  }

  String _price(int amount, int decimals, String currency) {
    final digits = amount.toString().padLeft(decimals + 1, '0');
    if (decimals == 0) return '$currency $digits';
    final point = digits.length - decimals;
    return '$currency ${digits.substring(0, point)}.${digits.substring(point)}';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Owner plans and promotions')),
      body: FutureBuilder<Map<String, dynamic>>(
        future: _catalog,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError || !snapshot.hasData) {
            return Center(child: TextButton(
              onPressed: () => setState(() => _catalog = _load()),
              child: const Text('Could not load offers. Retry'),
            ));
          }

          final catalog = snapshot.data!;
          final country = catalog['country'] as Map;
          final offers = catalog['offers'] as List;

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (_countries.length > 1)
                DropdownButton<String>(
                  value: _countryCode,
                  items: _countries.map((market) => DropdownMenuItem<String>(
                    value: market['code'] as String,
                    child: Text(market['name'] as String),
                  )).toList(),
                  onChanged: (value) => setState(() {
                    _countryCode = value;
                    _catalog = _load();
                  }),
                ),
              if (offers.isEmpty) const Text('No offers available.'),
              if (catalog['checkout_available'] != true)
                const Text('Paid checkout is currently unavailable. Searching, contacting owners, and basic verification remain free.'),
              for (final offer in offers)
                Card(child: ListTile(
                  title: Text(offer['name'] as String),
                  subtitle: Text(switch (offer['kind']) {
                    'owner_plan' => '${offer['terms']['active_listings']} active listings · monthly plan',
                    'property_promotion' => '${offer['terms']['duration_days']} days',
                    _ => 'Professional plan',
                  }),
                  trailing: Text(_price(offer['price_minor'] as int,
                    country['currency_decimals'] as int, country['currency_symbol'] as String)),
                )),
            ],
          );
        },
      ),
    );
  }
}
