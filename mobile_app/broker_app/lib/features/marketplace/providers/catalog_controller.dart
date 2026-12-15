import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/listing_organization.dart';
import '../models/marketplace_catalog.dart';
import '../repositories/catalog_repository.dart';

class CatalogState {
  CatalogState({
    this.country,
    this.organization,
    Iterable<CatalogMarket> markets = const [],
    this.result = const AsyncLoading(),
    this.busy = false,
    this.commandError,
  }) : markets = List.unmodifiable(markets);
  final String? country;
  final ListingOrganization? organization;
  final List<CatalogMarket> markets;
  final AsyncValue<MarketplaceCatalog> result;
  final bool busy;
  final String? commandError;
}

typedef _CheckoutSelection = ({
  String country,
  String plan,
  SubscriptionInterval interval,
  String? organization,
});

class CatalogController extends StateNotifier<CatalogState> {
  CatalogController(
    this._repository, {
    required this.newKey,
    required this.allowSandboxCheckout,
    String? initialCountry,
    ListingOrganization? initialOrganization,
  }) : super(
         CatalogState(
           country: initialCountry,
           organization: initialOrganization,
         ),
       );
  final CatalogRepository _repository;
  final String Function() newKey;
  final bool allowSandboxCheckout;
  final _checkoutKeys = <_CheckoutSelection, String>{};
  List<CatalogMarket>? _markets;
  int _generation = 0;

  Future<void> load({String? country}) async {
    if (!mounted || state.busy) return;
    if (country != null &&
        _markets != null &&
        !_markets!.any((market) => market.code == country)) {
      return;
    }
    final generation = ++_generation;
    var selected = country ?? state.country;
    state = CatalogState(
      country: selected,
      organization: state.organization,
      markets: state.markets,
    );
    try {
      final markets = _markets ?? await _repository.countries();
      if (!mounted || generation != _generation) return;
      _markets = List.unmodifiable(markets);
      if (markets.isEmpty) {
        state = CatalogState(
          organization: state.organization,
          result: AsyncData(MarketplaceCatalog(currency: null, offers: [])),
        );
        return;
      }
      if (!markets.any((market) => market.code == selected)) {
        selected = markets.first.code;
      }
      final catalog = await _repository.catalog(selected!);
      if (!mounted || generation != _generation) return;
      state = CatalogState(
        country: selected,
        organization: state.organization,
        markets: markets,
        result: AsyncData(catalog),
      );
    } catch (error, stack) {
      if (!mounted || generation != _generation) return;
      state = CatalogState(
        country: selected,
        organization: state.organization,
        markets: _markets ?? [],
        result: AsyncError(error, stack),
      );
    }
  }

  void chooseAccount(ListingOrganization? organization) {
    if (!mounted || state.busy) return;
    state = CatalogState(
      country: state.country,
      organization: organization,
      markets: state.markets,
      result: state.result,
    );
  }

  bool canCheckout(CatalogOffer offer, SubscriptionInterval interval) {
    if (!mounted) return false;
    final catalog = state.result.asData?.value;
    return catalog != null &&
        catalog.offers.contains(offer) &&
        state.country != null &&
        allowSandboxCheckout &&
        catalog.sandboxCheckoutAvailable &&
        catalog.purchasesEnabled &&
        offer.ownerPlan &&
        offer.code != null &&
        offer.price > BigInt.zero &&
        (interval == SubscriptionInterval.monthly || offer.annualPrice != null);
  }

  bool canTrial(CatalogOffer offer) {
    if (!mounted) return false;
    final catalog = state.result.asData?.value;
    return catalog != null &&
        catalog.offers.contains(offer) &&
        state.country != null &&
        state.organization == null &&
        catalog.purchasesEnabled &&
        offer.ownerPlan &&
        offer.code != null &&
        offer.trialDays > 0;
  }

  CatalogOffer? _offer(String code) {
    for (final offer in state.result.asData?.value.offers ?? <CatalogOffer>[]) {
      if (offer.code == code) return offer;
    }
    return null;
  }

  void _commandState({required bool busy, String? error}) {
    state = CatalogState(
      country: state.country,
      organization: state.organization,
      markets: state.markets,
      result: state.result,
      busy: busy,
      commandError: error,
    );
  }

  Future<bool> checkout(String plan, SubscriptionInterval interval) async {
    if (!mounted || state.busy) return false;
    final offer = _offer(plan);
    if (offer == null || !canCheckout(offer, interval)) return false;
    final selection = (
      country: state.country!,
      plan: plan,
      interval: interval,
      organization: state.organization?.id,
    );
    final key = _checkoutKeys.putIfAbsent(selection, newKey);
    _commandState(busy: true);
    try {
      await _repository.checkout(
        (country: selection.country, organization: selection.organization),
        plan: plan,
        interval: interval,
        idempotencyKey: key,
      );
    } catch (error) {
      if (!mounted) return false;
      _commandState(
        busy: false,
        error: error is CatalogFailure
            ? error.message
            : 'Could not prepare checkout. Retry.',
      );
      return false;
    }
    if (!mounted) return false;
    _checkoutKeys.remove(selection);
    // Keep the command locked until its result route has closed.
    return true;
  }

  Future<bool> startTrial(String plan) async {
    if (!mounted || state.busy) return false;
    final offer = _offer(plan);
    if (offer == null || !canTrial(offer)) return false;
    final country = state.country!;
    _commandState(busy: true);
    try {
      await _repository.startTrial(country: country, plan: plan);
    } catch (error) {
      if (!mounted) return false;
      _commandState(
        busy: false,
        error: error is CatalogFailure
            ? error.message
            : 'Could not start trial. Retry.',
      );
      return false;
    }
    return mounted;
  }

  void finishCommand() {
    if (mounted && state.busy) _commandState(busy: false);
  }
}
