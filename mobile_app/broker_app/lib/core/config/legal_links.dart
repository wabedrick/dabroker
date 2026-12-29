import 'app_config.dart';

/// The public policy pages, served by the same host as the API.
enum LegalPage {
  terms('terms', 'Terms of Service'),
  guidelines('community-guidelines', 'Community Guidelines'),
  privacy('privacy', 'Privacy Policy');

  const LegalPage(this.path, this.title);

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
