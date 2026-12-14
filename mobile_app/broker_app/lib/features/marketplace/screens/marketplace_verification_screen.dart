import 'package:broker_app/core/widgets/app_feedback.dart';
import 'package:broker_app/core/providers/app_providers.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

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
  late Future<List<dynamic>> _cases;
  final _code = TextEditingController();
  final List<XFile> _documents = [];
  final String _channel = 'email';
  final Set<String> _verifiedContacts = {};
  bool _ownerVerified = false;
  bool _updateIdentity = false;
  bool _ownerPending = false;
  bool _consent = false;
  String? _consentVersion;
  int? _retentionDays;
  bool _busy = false;
  int? _minimumDocuments;
  String? _instructions;
  List<String> _acceptedEvidence = [];
  bool _requirementsFailed = false;

  Dio get _dio => ref.read(dioClientProvider).dio;

  @override
  void initState() {
    super.initState();
    _cases = _loadCases();
    if (widget.kind == 'property' || widget.kind == 'lodging') {
      _loadRequirements();
    } else {
      _minimumDocuments = 1;
    }
  }

  Future<void> _loadRequirements() async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        '/marketplace/ownership-requirements/${widget.kind}/${widget.subject}',
      );
      final rule = response.data!['data'] as Map;
      final minimum = rule['minimum_documents'] as int;
      final instructions = rule['instructions'] as String;
      if (!mounted) return;
      setState(() {
        _minimumDocuments = minimum;
        _instructions = instructions;
        _acceptedEvidence = (rule['accepted_evidence'] as List? ?? [])
            .cast<String>();
        _requirementsFailed = false;
      });
    } catch (_) {
      if (mounted) setState(() => _requirementsFailed = true);
    }
  }

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<List<dynamic>> _loadCases() async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/marketplace/verifications',
    );
    if (mounted) {
      final identityCases = (response.data?['data'] as List? ?? []).where(
        (item) => item['kind'] == 'identity',
      );
      setState(() {
        _ownerVerified = response.data?['owner_verified'] == true;
        _ownerPending =
            identityCases.isNotEmpty &&
            ['pending', 'under_review'].contains(identityCases.first['status']);
      });
    }
    final status = response.data?['contact_verified'];
    final policy = response.data?['evidence_policy'];
    if (mounted && policy is Map) {
      setState(() {
        if (_consentVersion != policy['version'] ||
            _retentionDays != policy['retention_days']) {
          _consent = false;
        }
        _consentVersion = policy['version'] as String?;
        _retentionDays = policy['retention_days'] as int?;
      });
    }
    if (mounted && status is Map) {
      setState(() {
        _verifiedContacts.clear();
        for (final channel in ['email']) {
          if (status[channel] == true) _verifiedContacts.add(channel);
        }
      });
    }
    return response.data?['data'] as List<dynamic>? ?? [];
  }

  Future<void> _submit() async {
    await _run(() async {
      final documents = <MapEntry<String, MultipartFile>>[];
      for (final file in _documents) {
        documents.add(
          MapEntry(
            'documents[]',
            await MultipartFile.fromFile(file.path, filename: file.name),
          ),
        );
      }
      final form = FormData.fromMap({
        'kind': widget.kind,
        'consent': '1',
        'consent_version': _consentVersion,
        if (widget.subject != null) 'subject': widget.subject,
        if (widget.employeeId != null) 'employee_id': widget.employeeId,
      });
      form.files.addAll(documents);
      await _dio.post('/marketplace/verifications', data: form);
      if (!mounted) return;
      setState(() {
        _documents.clear();
        _updateIdentity = false;
        _consent = false;
        _cases = _loadCases();
      });
    }, 'Evidence submitted.');
  }

  Future<void> _run(Future<void> Function() operation, String success) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await operation();
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showAppSnackBar(AppSnackBar.success(content: Text(success)));
    } on DioException catch (error) {
      final response = error.response?.data;
      final message = response is Map ? response['message'] : null;
      if (!mounted) return;
      if (response is Map &&
          response['errors'] is Map &&
          (response['errors'] as Map).containsKey('consent_version')) {
        setState(() {
          _consent = false;
          _consentVersion = null;
          _retentionDays = null;
          _cases = _loadCases();
        });
      }
      ScaffoldMessenger.of(context).showAppSnackBar(
        AppSnackBar.error(
          content: Text(
            message is String ? message : 'Request failed. Please retry.',
          ),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showAppSnackBar(
        AppSnackBar.error(
          content: const Text('Could not complete the request.'),
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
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
            onPressed: _busy
                ? null
                : () => setState(() {
                    _cases = _loadCases();
                  }),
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
            if (_verifiedContacts.contains(_channel))
              const Text('Email verified')
            else ...[
              OutlinedButton(
                onPressed: _busy
                    ? null
                    : () => _run(() async {
                        await _dio.post(
                          '/marketplace/contact/send',
                          data: {'channel': _channel},
                        );
                      }, 'Code sent.'),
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
                onPressed: _busy || _code.text.length != 6
                    ? null
                    : () => _run(() async {
                        await _dio.post(
                          '/marketplace/contact/verify',
                          data: {
                            'channel': _channel,
                            'code': _code.text.trim(),
                          },
                        );
                        if (!mounted) return;
                        setState(() {
                          _verifiedContacts.add(_channel);
                          _code.clear();
                        });
                      }, 'Contact verified.'),
                child: const Text('Verify contact'),
              ),
            ],
          ],
          if (personal && _ownerVerified && !_updateIdentity) ...[
            const Text(
              'Owner verified. New properties are approved automatically; no repeat owner verification is needed.',
            ),
            TextButton(
              onPressed: () => setState(() => _updateIdentity = true),
              child: const Text('Update identity documents (optional)'),
            ),
          ] else if (personal && _ownerPending) ...[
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
            if (_requirementsFailed)
              AppNotice.error(
                message: "Could not load evidence requirements.",
                actionLabel: 'Retry',
                onAction: () {
                  setState(() => _requirementsFailed = false);
                  _loadRequirements();
                },
              )
            else if (_minimumDocuments == null)
              const LinearProgressIndicator()
            else ...[
              if (_instructions != null) Text(_instructions!),
              for (final option in _acceptedEvidence) Text('• $option'),
              Text(
                'Choose ${_minimumDocuments == 4 ? '4' : '$_minimumDocuments to 4'} clear photos of supporting evidence.',
              ),
            ],
            OutlinedButton(
              onPressed: _busy
                  ? null
                  : () async {
                      try {
                        final photo = await ImagePicker().pickImage(
                          source: ImageSource.gallery,
                          maxWidth: 1800,
                          imageQuality: 85,
                        );
                        if (!mounted || photo == null) return;
                        setState(() {
                          if (_documents.length < 4) _documents.add(photo);
                        });
                      } catch (_) {
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showAppSnackBar(
                          AppSnackBar.error(
                            content: const Text(
                              'Could not open the photo picker.',
                            ),
                          ),
                        );
                      }
                    },
              child: Text('Add photo (${_documents.length}/4)'),
            ),
            if (_documents.isNotEmpty)
              TextButton(
                onPressed: _busy ? null : () => setState(_documents.clear),
                child: const Text('Clear selected photos'),
              ),
            CheckboxListTile(
              title: const Text(
                'I agree to DaBroker storing these files privately for verification and review.',
              ),
              subtitle: _retentionDays == null
                  ? const Text('Loading evidence storage policy…')
                  : Text(
                      'Evidence is retained for $_retentionDays days from submission, then scheduled for deletion. Review records are retained for auditing.',
                    ),
              value: _consent,
              onChanged: _busy
                  ? null
                  : (value) => setState(() => _consent = value ?? false),
            ),
            FilledButton(
              onPressed:
                  _busy ||
                      !_consent ||
                      _consentVersion == null ||
                      _retentionDays == null ||
                      _minimumDocuments == null ||
                      _documents.length < _minimumDocuments!
                  ? null
                  : _submit,
              child: const Text('Submit evidence'),
            ),
          ],
          if (_busy) const LinearProgressIndicator(),
          const SizedBox(height: 20),
          Text(
            'Recent verification requests',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          FutureBuilder<List<dynamic>>(
            future: _cases,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const LinearProgressIndicator();
              }
              if (snapshot.hasError) {
                return AppNotice.error(
                  message: "Could not load requests.",
                  actionLabel: 'Retry',
                  onAction: () => setState(() {
                    _cases = _loadCases();
                  }),
                );
              }
              final cases = snapshot.data ?? [];
              if (cases.isEmpty) {
                return const Text('No verification requests yet.');
              }
              return Column(
                children: cases
                    .map(
                      (item) => ListTile(
                        title: Text(item['kind'].toString()),
                        subtitle: item['decision_reason'] is String
                            ? Text(item['decision_reason'] as String)
                            : null,
                        trailing: Text(
                          item['status'].toString().replaceAll('_', ' '),
                        ),
                      ),
                    )
                    .toList(),
              );
            },
          ),
        ],
      ),
    );
  }
}
