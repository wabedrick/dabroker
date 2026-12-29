import 'package:broker_app/core/config/legal_links.dart';
import 'package:broker_app/core/widgets/app_feedback.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

/// Opens a policy or help page inside the app's browser view.
Future<void> openLegalPage(BuildContext context, LegalPage page) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  var opened = false;
  try {
    opened = await launchUrl(page.uri, mode: LaunchMode.inAppBrowserView);
  } catch (_) {
    // Reported below.
  }
  if (!opened) {
    messenger?.showAppSnackBar(
      AppSnackBar.error(content: Text('Could not open the ${page.title}.')),
    );
  }
}

/// Buttons for the pages people agree to.
class LegalLinksRow extends StatelessWidget {
  const LegalLinksRow({super.key});

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 4,
    children: [
      for (final page in LegalPage.agreedTo)
        TextButton(
          onPressed: () => openLegalPage(context, page),
          child: Text(page.title),
        ),
    ],
  );
}
