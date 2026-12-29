import 'package:flutter/material.dart';

class CountryCodeItem {
  final String name;
  final String code;
  final String dialCode;
  final String flag;

  const CountryCodeItem({
    required this.name,
    required this.code,
    required this.dialCode,
    required this.flag,
  });
}

class CountryCodes {
  static const CountryCodeItem defaultCountry = CountryCodeItem(
    name: 'Uganda',
    code: 'UG',
    dialCode: '+256',
    flag: '🇺🇬',
  );

  static const List<CountryCodeItem> all = [
    // Pinned East Africa & Common
    CountryCodeItem(name: 'Uganda', code: 'UG', dialCode: '+256', flag: '🇺🇬'),
    CountryCodeItem(name: 'Kenya', code: 'KE', dialCode: '+254', flag: '🇰🇪'),
    CountryCodeItem(name: 'Tanzania', code: 'TZ', dialCode: '+255', flag: '🇹🇿'),
    CountryCodeItem(name: 'Rwanda', code: 'RW', dialCode: '+250', flag: '🇷🇼'),
    CountryCodeItem(name: 'Burundi', code: 'BI', dialCode: '+257', flag: '🇧🇮'),
    CountryCodeItem(name: 'South Sudan', code: 'SS', dialCode: '+211', flag: '🇸🇸'),
    CountryCodeItem(name: 'Nigeria', code: 'NG', dialCode: '+234', flag: '🇳🇬'),
    CountryCodeItem(name: 'South Africa', code: 'ZA', dialCode: '+27', flag: '🇿🇦'),
    CountryCodeItem(name: 'United States', code: 'US', dialCode: '+1', flag: '🇺🇸'),
    CountryCodeItem(name: 'United Kingdom', code: 'GB', dialCode: '+44', flag: '🇬🇧'),
    CountryCodeItem(name: 'United Arab Emirates', code: 'AE', dialCode: '+971', flag: '🇦🇪'),
    CountryCodeItem(name: 'Canada', code: 'CA', dialCode: '+1', flag: '🇨🇦'),
    CountryCodeItem(name: 'India', code: 'IN', dialCode: '+91', flag: '🇮🇳'),
    CountryCodeItem(name: 'China', code: 'CN', dialCode: '+86', flag: '🇨🇳'),

    // Rest of World (Alphabetical)
    CountryCodeItem(name: 'Afghanistan', code: 'AF', dialCode: '+93', flag: '🇦🇫'),
    CountryCodeItem(name: 'Albania', code: 'AL', dialCode: '+355', flag: '🇦🇱'),
    CountryCodeItem(name: 'Algeria', code: 'DZ', dialCode: '+213', flag: '🇩🇿'),
    CountryCodeItem(name: 'Andorra', code: 'AD', dialCode: '+376', flag: '🇦🇩'),
    CountryCodeItem(name: 'Angola', code: 'AO', dialCode: '+244', flag: '🇦🇴'),
    CountryCodeItem(name: 'Argentina', code: 'AR', dialCode: '+54', flag: '🇦🇷'),
    CountryCodeItem(name: 'Armenia', code: 'AM', dialCode: '+374', flag: '🇦🇲'),
    CountryCodeItem(name: 'Australia', code: 'AU', dialCode: '+61', flag: '🇦🇺'),
    CountryCodeItem(name: 'Austria', code: 'AT', dialCode: '+43', flag: '🇦🇹'),
    CountryCodeItem(name: 'Azerbaijan', code: 'AZ', dialCode: '+994', flag: '🇦🇿'),
    CountryCodeItem(name: 'Bahamas', code: 'BS', dialCode: '+1242', flag: '🇧🇸'),
    CountryCodeItem(name: 'Bahrain', code: 'BH', dialCode: '+973', flag: '🇧🇭'),
    CountryCodeItem(name: 'Bangladesh', code: 'BD', dialCode: '+880', flag: '🇧🇩'),
    CountryCodeItem(name: 'Barbados', code: 'BB', dialCode: '+1246', flag: '🇧🇧'),
    CountryCodeItem(name: 'Belarus', code: 'BY', dialCode: '+375', flag: '🇧🇾'),
    CountryCodeItem(name: 'Belgium', code: 'BE', dialCode: '+32', flag: '🇧🇪'),
    CountryCodeItem(name: 'Belize', code: 'BZ', dialCode: '+501', flag: '🇧🇿'),
    CountryCodeItem(name: 'Benin', code: 'BJ', dialCode: '+229', flag: '🇧🇯'),
    CountryCodeItem(name: 'Bhutan', code: 'BT', dialCode: '+975', flag: '🇧🇹'),
    CountryCodeItem(name: 'Bolivia', code: 'BO', dialCode: '+591', flag: '🇧🇴'),
    CountryCodeItem(name: 'Bosnia and Herzegovina', code: 'BA', dialCode: '+387', flag: '🇧🇦'),
    CountryCodeItem(name: 'Botswana', code: 'BW', dialCode: '+267', flag: '🇧🇼'),
    CountryCodeItem(name: 'Brazil', code: 'BR', dialCode: '+55', flag: '🇧🇷'),
    CountryCodeItem(name: 'Brunei', code: 'BN', dialCode: '+673', flag: '🇧🇳'),
    CountryCodeItem(name: 'Bulgaria', code: 'BG', dialCode: '+359', flag: '🇧🇬'),
    CountryCodeItem(name: 'Burkina Faso', code: 'BF', dialCode: '+226', flag: '🇧🇫'),
    CountryCodeItem(name: 'Cambodia', code: 'KH', dialCode: '+855', flag: '🇰🇭'),
    CountryCodeItem(name: 'Cameroon', code: 'CM', dialCode: '+237', flag: '🇨🇲'),
    CountryCodeItem(name: 'Cape Verde', code: 'CV', dialCode: '+238', flag: '🇨🇻'),
    CountryCodeItem(name: 'Central African Republic', code: 'CF', dialCode: '+236', flag: '🇨🇫'),
    CountryCodeItem(name: 'Chad', code: 'TD', dialCode: '+235', flag: '🇹🇩'),
    CountryCodeItem(name: 'Chile', code: 'CL', dialCode: '+56', flag: '🇨🇱'),
    CountryCodeItem(name: 'Colombia', code: 'CO', dialCode: '+57', flag: '🇨🇴'),
    CountryCodeItem(name: 'Comoros', code: 'KM', dialCode: '+269', flag: '🇰🇲'),
    CountryCodeItem(name: 'Congo', code: 'CG', dialCode: '+242', flag: '🇨🇬'),
    CountryCodeItem(name: 'Congo (DRC)', code: 'CD', dialCode: '+243', flag: '🇨🇩'),
    CountryCodeItem(name: 'Costa Rica', code: 'CR', dialCode: '+506', flag: '🇨🇷'),
    CountryCodeItem(name: 'Croatia', code: 'HR', dialCode: '+385', flag: '🇭🇷'),
    CountryCodeItem(name: 'Cuba', code: 'CU', dialCode: '+53', flag: '🇨🇺'),
    CountryCodeItem(name: 'Cyprus', code: 'CY', dialCode: '+357', flag: '🇨🇾'),
    CountryCodeItem(name: 'Czech Republic', code: 'CZ', dialCode: '+420', flag: '🇨🇿'),
    CountryCodeItem(name: 'Denmark', code: 'DK', dialCode: '+45', flag: '🇩🇰'),
    CountryCodeItem(name: 'Djibouti', code: 'DJ', dialCode: '+253', flag: '🇩🇯'),
    CountryCodeItem(name: 'Dominican Republic', code: 'DO', dialCode: '+1809', flag: '🇩🇴'),
    CountryCodeItem(name: 'Ecuador', code: 'EC', dialCode: '+593', flag: '🇪🇨'),
    CountryCodeItem(name: 'Egypt', code: 'EG', dialCode: '+20', flag: '🇪🇬'),
    CountryCodeItem(name: 'El Salvador', code: 'SV', dialCode: '+503', flag: '🇸🇻'),
    CountryCodeItem(name: 'Equatorial Guinea', code: 'GQ', dialCode: '+240', flag: '🇬🇶'),
    CountryCodeItem(name: 'Eritrea', code: 'ER', dialCode: '+291', flag: '🇪🇷'),
    CountryCodeItem(name: 'Estonia', code: 'EE', dialCode: '+372', flag: '🇪🇪'),
    CountryCodeItem(name: 'Eswatini', code: 'SZ', dialCode: '+268', flag: '🇸🇿'),
    CountryCodeItem(name: 'Ethiopia', code: 'ET', dialCode: '+251', flag: '🇪🇹'),
    CountryCodeItem(name: 'Fiji', code: 'FJ', dialCode: '+679', flag: '🇫🇯'),
    CountryCodeItem(name: 'Finland', code: 'FI', dialCode: '+358', flag: '🇫🇮'),
    CountryCodeItem(name: 'France', code: 'FR', dialCode: '+33', flag: '🇫🇷'),
    CountryCodeItem(name: 'Gabon', code: 'GA', dialCode: '+241', flag: '🇬🇦'),
    CountryCodeItem(name: 'Gambia', code: 'GM', dialCode: '+220', flag: '🇬🇲'),
    CountryCodeItem(name: 'Georgia', code: 'GE', dialCode: '+995', flag: '🇬🇪'),
    CountryCodeItem(name: 'Germany', code: 'DE', dialCode: '+49', flag: '🇩🇪'),
    CountryCodeItem(name: 'Ghana', code: 'GH', dialCode: '+233', flag: '🇬🇭'),
    CountryCodeItem(name: 'Greece', code: 'GR', dialCode: '+30', flag: '🇬🇷'),
    CountryCodeItem(name: 'Guatemala', code: 'GT', dialCode: '+502', flag: '🇬🇹'),
    CountryCodeItem(name: 'Guinea', code: 'GN', dialCode: '+224', flag: '🇬🇳'),
    CountryCodeItem(name: 'Guyana', code: 'GY', dialCode: '+592', flag: '🇬🇾'),
    CountryCodeItem(name: 'Haiti', code: 'HT', dialCode: '+509', flag: '🇭🇹'),
    CountryCodeItem(name: 'Honduras', code: 'HN', dialCode: '+504', flag: '🇭🇳'),
    CountryCodeItem(name: 'Hong Kong', code: 'HK', dialCode: '+852', flag: '🇭🇰'),
    CountryCodeItem(name: 'Hungary', code: 'HU', dialCode: '+36', flag: '🇭🇺'),
    CountryCodeItem(name: 'Iceland', code: 'IS', dialCode: '+354', flag: '🇮🇸'),
    CountryCodeItem(name: 'Indonesia', code: 'ID', dialCode: '+62', flag: '🇮🇩'),
    CountryCodeItem(name: 'Iran', code: 'IR', dialCode: '+98', flag: '🇮🇷'),
    CountryCodeItem(name: 'Iraq', code: 'IQ', dialCode: '+964', flag: '🇮🇶'),
    CountryCodeItem(name: 'Ireland', code: 'IE', dialCode: '+353', flag: '🇮🇪'),
    CountryCodeItem(name: 'Israel', code: 'IL', dialCode: '+972', flag: '🇮🇱'),
    CountryCodeItem(name: 'Italy', code: 'IT', dialCode: '+39', flag: '🇮🇹'),
    CountryCodeItem(name: 'Ivory Coast', code: 'CI', dialCode: '+225', flag: '🇨🇮'),
    CountryCodeItem(name: 'Jamaica', code: 'JM', dialCode: '+1876', flag: '🇯🇲'),
    CountryCodeItem(name: 'Japan', code: 'JP', dialCode: '+81', flag: '🇯🇵'),
    CountryCodeItem(name: 'Jordan', code: 'JO', dialCode: '+962', flag: '🇯🇴'),
    CountryCodeItem(name: 'Kazakhstan', code: 'KZ', dialCode: '+7', flag: '🇰🇿'),
    CountryCodeItem(name: 'Kuwait', code: 'KW', dialCode: '+965', flag: '🇰🇼'),
    CountryCodeItem(name: 'Latvia', code: 'LV', dialCode: '+371', flag: '🇱🇻'),
    CountryCodeItem(name: 'Lebanon', code: 'LB', dialCode: '+961', flag: '🇱🇧'),
    CountryCodeItem(name: 'Lesotho', code: 'LS', dialCode: '+266', flag: '🇱🇸'),
    CountryCodeItem(name: 'Liberia', code: 'LR', dialCode: '+231', flag: '🇱🇷'),
    CountryCodeItem(name: 'Libya', code: 'LY', dialCode: '+218', flag: '🇱🇾'),
    CountryCodeItem(name: 'Lithuania', code: 'LT', dialCode: '+370', flag: '🇱🇹'),
    CountryCodeItem(name: 'Luxembourg', code: 'LU', dialCode: '+352', flag: '🇱🇺'),
    CountryCodeItem(name: 'Madagascar', code: 'MG', dialCode: '+261', flag: '🇲🇬'),
    CountryCodeItem(name: 'Malawi', code: 'MW', dialCode: '+265', flag: '🇲🇼'),
    CountryCodeItem(name: 'Malaysia', code: 'MY', dialCode: '+60', flag: '🇲🇾'),
    CountryCodeItem(name: 'Maldives', code: 'MV', dialCode: '+960', flag: '🇲🇻'),
    CountryCodeItem(name: 'Mali', code: 'ML', dialCode: '+223', flag: '🇲🇱'),
    CountryCodeItem(name: 'Malta', code: 'MT', dialCode: '+356', flag: '🇲🇹'),
    CountryCodeItem(name: 'Mauritania', code: 'MR', dialCode: '+222', flag: '🇲🇷'),
    CountryCodeItem(name: 'Mauritius', code: 'MU', dialCode: '+230', flag: '🇲🇺'),
    CountryCodeItem(name: 'Mexico', code: 'MX', dialCode: '+52', flag: '🇲🇽'),
    CountryCodeItem(name: 'Moldova', code: 'MD', dialCode: '+373', flag: '🇲🇩'),
    CountryCodeItem(name: 'Monaco', code: 'MC', dialCode: '+377', flag: '🇲🇨'),
    CountryCodeItem(name: 'Mongolia', code: 'MN', dialCode: '+976', flag: '🇲🇳'),
    CountryCodeItem(name: 'Morocco', code: 'MA', dialCode: '+212', flag: '🇲🇦'),
    CountryCodeItem(name: 'Mozambique', code: 'MZ', dialCode: '+258', flag: '🇲🇿'),
    CountryCodeItem(name: 'Namibia', code: 'NA', dialCode: '+264', flag: '🇳🇦'),
    CountryCodeItem(name: 'Nepal', code: 'NP', dialCode: '+977', flag: '🇳🇵'),
    CountryCodeItem(name: 'Netherlands', code: 'NL', dialCode: '+31', flag: '🇳🇱'),
    CountryCodeItem(name: 'New Zealand', code: 'NZ', dialCode: '+64', flag: '🇳🇿'),
    CountryCodeItem(name: 'Nicaragua', code: 'NI', dialCode: '+505', flag: '🇳🇮'),
    CountryCodeItem(name: 'Niger', code: 'NE', dialCode: '+227', flag: '🇳🇪'),
    CountryCodeItem(name: 'Norway', code: 'NO', dialCode: '+47', flag: '🇳🇴'),
    CountryCodeItem(name: 'Oman', code: 'OM', dialCode: '+968', flag: '🇴🇲'),
    CountryCodeItem(name: 'Pakistan', code: 'PK', dialCode: '+92', flag: '🇵🇰'),
    CountryCodeItem(name: 'Panama', code: 'PA', dialCode: '+507', flag: '🇵🇦'),
    CountryCodeItem(name: 'Paraguay', code: 'PY', dialCode: '+595', flag: '🇵🇾'),
    CountryCodeItem(name: 'Peru', code: 'PE', dialCode: '+51', flag: '🇵🇪'),
    CountryCodeItem(name: 'Philippines', code: 'PH', dialCode: '+63', flag: '🇵🇭'),
    CountryCodeItem(name: 'Poland', code: 'PL', dialCode: '+48', flag: '🇵🇱'),
    CountryCodeItem(name: 'Portugal', code: 'PT', dialCode: '+351', flag: '🇵🇹'),
    CountryCodeItem(name: 'Qatar', code: 'QA', dialCode: '+974', flag: '🇶🇦'),
    CountryCodeItem(name: 'Romania', code: 'RO', dialCode: '+40', flag: '🇷🇴'),
    CountryCodeItem(name: 'Russia', code: 'RU', dialCode: '+7', flag: '🇷🇺'),
    CountryCodeItem(name: 'Saudi Arabia', code: 'SA', dialCode: '+966', flag: '🇸🇦'),
    CountryCodeItem(name: 'Senegal', code: 'SN', dialCode: '+221', flag: '🇸🇳'),
    CountryCodeItem(name: 'Serbia', code: 'RS', dialCode: '+381', flag: '🇷🇸'),
    CountryCodeItem(name: 'Seychelles', code: 'SC', dialCode: '+248', flag: '🇸🇨'),
    CountryCodeItem(name: 'Sierra Leone', code: 'SL', dialCode: '+232', flag: '🇸🇱'),
    CountryCodeItem(name: 'Singapore', code: 'SG', dialCode: '+65', flag: '🇸🇬'),
    CountryCodeItem(name: 'Slovakia', code: 'SK', dialCode: '+421', flag: '🇸🇰'),
    CountryCodeItem(name: 'Slovenia', code: 'SI', dialCode: '+386', flag: '🇸🇮'),
    CountryCodeItem(name: 'Somalia', code: 'SO', dialCode: '+252', flag: '🇸🇴'),
    CountryCodeItem(name: 'South Korea', code: 'KR', dialCode: '+82', flag: '🇰🇷'),
    CountryCodeItem(name: 'Spain', code: 'ES', dialCode: '+34', flag: '🇪🇸'),
    CountryCodeItem(name: 'Sri Lanka', code: 'LK', dialCode: '+94', flag: '🇱🇰'),
    CountryCodeItem(name: 'Sudan', code: 'SD', dialCode: '+249', flag: '🇸🇩'),
    CountryCodeItem(name: 'Sweden', code: 'SE', dialCode: '+46', flag: '🇸🇪'),
    CountryCodeItem(name: 'Switzerland', code: 'CH', dialCode: '+41', flag: '🇨🇭'),
    CountryCodeItem(name: 'Taiwan', code: 'TW', dialCode: '+886', flag: '🇹🇼'),
    CountryCodeItem(name: 'Thailand', code: 'TH', dialCode: '+66', flag: '🇹🇭'),
    CountryCodeItem(name: 'Togo', code: 'TG', dialCode: '+228', flag: '🇹🇬'),
    CountryCodeItem(name: 'Tunisia', code: 'TN', dialCode: '+216', flag: '🇹🇳'),
    CountryCodeItem(name: 'Turkey', code: 'TR', dialCode: '+90', flag: '🇹🇷'),
    CountryCodeItem(name: 'Ukraine', code: 'UA', dialCode: '+380', flag: '🇺🇦'),
    CountryCodeItem(name: 'Uruguay', code: 'UY', dialCode: '+598', flag: '🇺🇾'),
    CountryCodeItem(name: 'Uzbekistan', code: 'UZ', dialCode: '+998', flag: '🇺🇿'),
    CountryCodeItem(name: 'Venezuela', code: 'VE', dialCode: '+58', flag: '🇻🇪'),
    CountryCodeItem(name: 'Vietnam', code: 'VN', dialCode: '+84', flag: '🇻🇳'),
    CountryCodeItem(name: 'Yemen', code: 'YE', dialCode: '+967', flag: '🇾🇪'),
    CountryCodeItem(name: 'Zambia', code: 'ZM', dialCode: '+260', flag: '🇿🇲'),
    CountryCodeItem(name: 'Zimbabwe', code: 'ZW', dialCode: '+263', flag: '🇿🇼'),
  ];

  static Future<CountryCodeItem?> showPicker(BuildContext context) {
    return showModalBottomSheet<CountryCodeItem>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => const _CountryCodePickerSheet(),
    );
  }
}

class _CountryCodePickerSheet extends StatefulWidget {
  const _CountryCodePickerSheet();

  @override
  State<_CountryCodePickerSheet> createState() => _CountryCodePickerSheetState();
}

class _CountryCodePickerSheetState extends State<_CountryCodePickerSheet> {
  final _searchController = TextEditingController();
  List<CountryCodeItem> _filtered = CountryCodes.all;

  @override
  void initState() {
    super.initState();
    _searchController.addListener(_onSearchChanged);
  }

  @override
  void dispose() {
    _searchController.removeListener(_onSearchChanged);
    _searchController.dispose();
    super.dispose();
  }

  void _onSearchChanged() {
    final query = _searchController.text.trim().toLowerCase();
    setState(() {
      if (query.isEmpty) {
        _filtered = CountryCodes.all;
      } else {
        _filtered = CountryCodes.all.where((c) {
          return c.name.toLowerCase().contains(query) ||
              c.dialCode.contains(query) ||
              c.code.toLowerCase().contains(query);
        }).toList();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return DraggableScrollableSheet(
      initialChildSize: 0.75,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, scrollController) {
        return Column(
          children: [
            const SizedBox(height: 12),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: colorScheme.outlineVariant,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Select Country / Region',
                    style: textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _searchController,
                    decoration: InputDecoration(
                      hintText: 'Search by country or dial code (e.g. +256)',
                      prefixIcon: const Icon(Icons.search),
                      suffixIcon: _searchController.text.isNotEmpty
                          ? IconButton(
                                  tooltip: 'Clear search',
                              icon: const Icon(Icons.clear),
                              onPressed: () => _searchController.clear(),
                            )
                          : null,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView.separated(
                controller: scrollController,
                itemCount: _filtered.length,
                separatorBuilder: (_, __) => const Divider(height: 1, indent: 64),
                itemBuilder: (context, index) {
                  final country = _filtered[index];
                  return ListTile(
                    leading: Text(
                      country.flag,
                      style: const TextStyle(fontSize: 28),
                    ),
                    title: Text(country.name),
                    subtitle: Text(country.code),
                    trailing: Text(
                      country.dialCode,
                      style: textTheme.bodyMedium?.copyWith(
                        color: colorScheme.primary,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    onTap: () => Navigator.pop(context, country),
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }
}
