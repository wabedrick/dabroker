import 'package:broker_app/core/widgets/app_feedback.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import '../models/marketplace_verification.dart';
import '../providers/verification_controller.dart';
import '../providers/verification_providers.dart';

class MarketplaceVerificationScreen extends ConsumerStatefulWidget {
  const MarketplaceVerificationScreen({
    super.key,
    this.kind = 'identity',
    this.subject,
    this.employeeId,
  });

  final String kind;
  final String? subject;
  final int? employeeId;

  @override
  ConsumerState<MarketplaceVerificationScreen> createState() =>
      _MarketplaceVerificationScreenState();
}

class _MarketplaceVerificationScreenState
    extends ConsumerState<MarketplaceVerificationScreen> {
  final _route = Object();
  final _code = TextEditingController();

  VerificationKey get _key => (
    route: _route,
    target: (
      kind: VerificationKind.parse(widget.kind),
      subject: widget.subject,
      employeeId: widget.employeeId,
    ),
  );

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  void _success(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showAppSnackBar(AppSnackBar.success(content: Text(message)));
  }

  Future<void> _pickPhoto(VerificationController controller) async {
    try {
      final photo = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1800,
        imageQuality: 85,
      );
      if (!mounted || photo == null) return;
      controller.addDocument(EvidenceFile(path: photo.path, name: photo.name));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showAppSnackBar(
        AppSnackBar.error(
          content: const Text('Could not open the photo picker.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = verificationProvider(_key);
    final state = ref.watch(provider);
    final controller = ref.read(provider.notifier);
    ref.listen(provider.select((value) => value.commandError), (_, message) {
      if (message != null) {
        ScaffoldMessenger.of(
          context,
        ).showAppSnackBar(AppSnackBar.error(content: Text(message)));
      }
    });
    final busy = state.busy;
    final overview = state.overview.valueOrNull;
    final policy = state.policy;
    final requirements = state.requirements;
    final personal = widget.kind == 'identity';
    final title = switch (widget.kind) {
      'identity' => 'My owner verification',
      'organization' => 'Organization verification',
      'authorization' => 'Employee authorization',
      _ => 'Ownership evidence',
    };
    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        actions: [
          IconButton(
            tooltip: 'Check verification status',
            icon: const Icon(Icons.refresh),
            onPressed: busy ? null : controller.loadOverview,
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'Basic verification is free. Evidence review is not a legal guarantee of ownership.',
          ),
          if (personal)
            const Padding(
              padding: EdgeInsets.only(bottom: 16),
              child: Text(
                'Submit your own documents for administrator review. This screen shows your request and decision status.',
              ),
            ),
          if (personal) ...[
            const Text('Email verification'),
            if (overview?.emailVerified ?? false)
              const Text('Email verified')
            else ...[
              OutlinedButton(
                onPressed: busy
                    ? null
                    : () async {
                        if (await controller.sendEmailCode()) {
                          _success('Code sent.');
                        }
                      },
                child: const Text('Send verification code'),
              ),
              TextField(
                controller: _code,
                maxLength: 6,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                autofillHints: const [AutofillHints.oneTimeCode],
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(labelText: 'Six-digit code'),
              ),
              OutlinedButton(
                onPressed: busy || _code.text.length != 6
                    ? null
                    : () async {
                        if (await controller.verifyEmail(_code.text)) {
                          _code.clear();
                          _success('Contact verified.');
                        }
                      },
                child: const Text('Verify contact'),
              ),
            ],
          ],
          if (personal &&
              (overview?.ownerVerified ?? false) &&
              !state.updateIdentity) ...[
            const Text(
              'Owner verified. New properties are approved automatically; no repeat owner verification is needed.',
            ),
            TextButton(
              onPressed: controller.startIdentityUpdate,
              child: const Text('Update identity documents (optional)'),
            ),
          ] else if (personal && (overview?.ownerPending ?? false)) ...[
            const Text(
              'Owner verification is under review. Properties remain pending until approval.',
            ),
          ] else ...[
            if (personal)
              const Padding(
                padding: EdgeInsets.only(bottom: 16),
                child: Text(
                  'Request owner verification by uploading clear identity evidence, such as your national ID or passport. Your profile name should match the documents. An administrator will review your request; return here to check the decision.',
                ),
              ),
            const SizedBox(height: 16),
            Text(switch (widget.kind) {
              'identity' => 'Identity evidence',
              'organization' =>
                'Evidence of the organization and its representative',
              'authorization' =>
                'Evidence of authority to manage organization listings',
              _ => 'Evidence of ownership and location',
            }, style: Theme.of(context).textTheme.titleMedium),
            ...requirements.when(
              loading: () => const [LinearProgressIndicator()],
              error: (_, _) => [
                AppNotice.error(
                  message: "Could not load evidence requirements.",
                  actionLabel: 'Retry',
                  onAction: controller.loadRequirements,
                ),
              ],
              data: (rule) => [
                if (rule.instructions != null) Text(rule.instructions!),
                for (final option in rule.acceptedEvidence) Text('• $option'),
                Text(
                  'Choose ${rule.minimumDocuments == rule.maximumDocuments ? '${rule.maximumDocuments}' : '${rule.minimumDocuments} to ${rule.maximumDocuments}'} clear photos of supporting evidence.',
                ),
              ],
            ),
            OutlinedButton(
              onPressed: state.canAddDocument
                  ? () => _pickPhoto(controller)
                  : null,
              child: Text(
                'Add photo (${state.documents.length}/${requirements.valueOrNull?.maximumDocuments ?? 4})',
              ),
            ),
            if (state.documents.isNotEmpty)
              TextButton(
                onPressed: busy ? null : controller.clearDocuments,
                child: const Text('Clear selected photos'),
              ),
            CheckboxListTile(
              title: const Text(
                'I agree to DaBroker storing these files privately for verification and review.',
              ),
              subtitle: policy == null
                  ? const Text('Loading evidence storage policy…')
                  : Text(
                      'Evidence is retained for ${policy.retentionDays} days from submission, then scheduled for deletion. Review records are retained for auditing.',
                    ),
              value: state.consent,
              onChanged: busy
                  ? null
                  : (value) => controller.setConsent(value ?? false),
            ),
            FilledButton(
              onPressed: state.canSubmit
                  ? () async {
                      if (await controller.submit()) {
                        _success('Evidence submitted.');
                      }
                    }
                  : null,
              child: const Text('Submit evidence'),
            ),
          ],
          if (busy) const LinearProgressIndicator(),
          const SizedBox(height: 20),
          Text(
            'Recent verification requests',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          if (state.overview.isLoading)
            const LinearProgressIndicator()
          else if (state.overview.hasError)
            AppNotice.error(
              message: "Could not load requests.",
              actionLabel: 'Retry',
              onAction: controller.loadOverview,
            )
          else if (overview == null || overview.cases.isEmpty)
            const Text('No verification requests yet.')
          else
            for (final item in overview.cases)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(item.kind),
                // Status sits below the title so it can wrap at large text
                // sizes instead of squeezing the title out of the row.
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(item.statusLabel),
                    if (item.decisionReason != null) Text(item.decisionReason!),
                  ],
                ),
              ),
        ],
      ),
    );
  }
}
