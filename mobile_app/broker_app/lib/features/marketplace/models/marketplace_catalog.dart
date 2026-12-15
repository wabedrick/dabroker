import 'marketplace_money.dart';

class CatalogMarket {
  const CatalogMarket({required this.code, required this.name});
  final String code;
  final String name;
}

class CatalogCurrency {
  const CatalogCurrency({required this.symbol, required this.decimals});
  final String symbol;
  final int decimals;

  String format(BigInt amount) {
    if (decimals == 0) {
      final digits = amount.toString().replaceAllMapped(
        RegExp(r'\B(?=(\d{3})+(?!\d))'),
        (match) => ',',
      );
      return '$symbol $digits';
    }
    return MarketplaceMoney(
      minorUnits: amount,
      currency: symbol,
      decimals: decimals,
    ).formatted;
  }
}

class CatalogOffer {
  CatalogOffer({
    this.code,
    required this.name,
    required this.kind,
    required this.price,
    this.annualPrice,
    this.activeListings,
    this.monthlyBoosts = 0,
    this.staffAccounts = 0,
    this.trialDays = 0,
    this.durationDays = 0,
    required Iterable<String> features,
  }) : features = List.unmodifiable(features);
  final String? code;
  final String name;
  final String kind;
  final BigInt price;
  final BigInt? annualPrice;
  final int? activeListings;
  final int monthlyBoosts;
  final int staffAccounts;
  final int trialDays;
  final int durationDays;
  final List<String> features;
  bool get ownerPlan => kind == 'owner_plan';
}

class MarketplaceCatalog {
  MarketplaceCatalog({
    required this.currency,
    required Iterable<CatalogOffer> offers,
    this.promotionsEnabled = false,
    this.enforcementEnabled = false,
    this.purchasesEnabled = false,
    this.checkoutAvailable = false,
    this.sandboxCheckoutAvailable = false,
  }) : offers = List.unmodifiable(offers);
  final CatalogCurrency? currency;
  final List<CatalogOffer> offers;
  final bool promotionsEnabled;
  final bool enforcementEnabled;
  final bool purchasesEnabled;
  final bool checkoutAvailable;
  final bool sandboxCheckoutAvailable;
}

enum SubscriptionInterval { monthly, annual }

class CatalogFailure implements Exception {
  const CatalogFailure(this.message, {this.statusCode});
  final String message;
  final int? statusCode;
  @override
  String toString() => message;
}
