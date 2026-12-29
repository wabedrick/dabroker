import 'app_config.dart';

/// The public policy and help pages, served by the same host as the API.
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
    final host = AppConfig.instance.apiBaseUrl.replaceFirst(
      RegExp(r'/api(/v\d+)?/*$'),
      '',
    );
    return Uri.parse('$host/$path');
  }
}
