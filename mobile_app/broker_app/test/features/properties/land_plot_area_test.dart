import 'package:broker_app/features/properties/models/land_plot_area.dart';
import 'package:broker_app/features/properties/models/property_listing_form.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:broker_app/core/utils/money_format.dart';

void main() {
  test('fractional plot areas remain precise and do not display as zero', () {
    expect(formatArea(0.11119743), '0.11119743');
    expect(formatArea(0.045), '0.045');
    expect(formatArea(450), '450');
  });
  test(
    '450 sqm boundary is consistent across all area units at stored precision',
    () {
      const limits = {
        'sqm': 450.0,
        'sqft': 4843.75968752,
        'acres': 0.11119743,
        'hectares': 0.045,
      };
      for (final entry in limits.entries) {
        expect(LandPlotArea.minimum(entry.key), entry.value);
        expect(
          LandPlotArea.validate(
            '${entry.value}',
            country: 'Uganda',
            asset: 'land',
            unit: entry.key,
          ),
          isNull,
        );
        expect(
          LandPlotArea.validate(
            '${entry.value - 0.00000001}',
            country: 'Uganda',
            asset: 'land',
            unit: entry.key,
          ),
          isNotNull,
        );
        expect(
          entry.value * LandPlotArea.squareMetresPerUnit[entry.key]!,
          greaterThanOrEqualTo(450),
        );
      }
    },
  );
  test('country aliases and bank-owned land cannot bypass the minimum', () {
    final asset = PropertyListingForm.assetType('bank_property', {
      'asset_type': 'land',
    });
    for (final country in ['Uganda', ' ug ', 'UGA', 'Republic of Uganda']) {
      expect(
        LandPlotArea.validate(
          '449',
          country: country,
          asset: asset,
          unit: 'sqm',
        ),
        isNotNull,
      );
    }
    expect(
      LandPlotArea.validate(
        '100',
        country: 'Uganda',
        asset: 'house',
        unit: 'sqm',
      ),
      isNull,
    );
    expect(
      LandPlotArea.validate('1', country: 'Kenya', asset: 'land', unit: 'sqm'),
      isNull,
    );
    expect(
      LandPlotArea.validate('', country: 'Uganda', asset: 'land', unit: 'sqm'),
      isNotNull,
    );
    expect(
      LandPlotArea.validate(
        'NaN',
        country: 'Uganda',
        asset: 'land',
        unit: 'sqm',
      ),
      isNotNull,
    );
  });
}
