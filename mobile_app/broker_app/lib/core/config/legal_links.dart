import 'app_config.dart';

/// The public policy and help pages, served by the website, or by
/// the API's host when no website address is set.
enum LegalPage {
  terms('terms-and-conditions', 'Terms of Service'),
  guidelines('community-guidelines', 'Community Guidelines'),
  privacy('privacy-policy', 'Privacy Policy'),
  refunds('refund-policy', 'Refund Policy'),
  support('support', 'Help and Support');

  const LegalPage(this.path, this.title);

  /// The pages people agree to before they post.
  static const agreedTo = [terms, guidelines, privacy];

  final String path;
  final String title;

  Uri get uri {
    final config = AppConfig.instance;
    final host =
        config.webBaseUrl ??
        config.apiBaseUrl.replaceFirst(RegExp(r'/api(/v\d+)?/*$'), '');
    return Uri.parse('$host/$path');
  }
}
