import 'package:flutter/material.dart';
import 'package:broker_app/core/widgets/app_feedback.dart';
import 'package:broker_app/core/widgets/marketplace_status_view.dart';

class AdminAccessDenied extends StatelessWidget {
  const AdminAccessDenied({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Administration')),
    body: const MarketplaceStatusView(
      tone: FeedbackTone.warning,
      icon: Icons.lock_outline,
      title: 'Administrator access required',
      message:
          'This area is available to active admin and super-admin accounts.',
    ),
  );
}
