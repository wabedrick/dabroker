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
  });

  final String kind;
  final String? subject;

  @override
  ConsumerState<MarketplaceVerificationScreen> createState() =>
      _MarketplaceVerificationScreenState();
}

class _MarketplaceVerificationScreenState
    extends ConsumerState<MarketplaceVerificationScreen> {
  late Future<List<dynamic>> _cases;
  final _code = TextEditingController();
  final List<XFile> _documents = [];
  String _channel = 'phone';
  final Set<String> _verifiedContacts = {};
  bool _consent = false;
  bool _busy = false;

  Dio get _dio => ref.read(dioClientProvider).dio;

  @override
  void initState() {
    super.initState();
    _cases = _loadCases();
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
    final status = response.data?['contact_verified'];
    if (mounted && status is Map) {
      setState(() {
        _verifiedContacts.clear();
        for (final channel in ['phone', 'email']) {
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
        documents.add(MapEntry(
          'documents[]',
          await MultipartFile.fromFile(file.path, filename: file.name),
        ));
      }
      final form = FormData.fromMap({
        'kind': widget.kind,
        'consent': '1',
        if (widget.subject != null) 'subject': widget.subject,
      });
      form.files.addAll(documents);
      await _dio.post('/marketplace/verifications', data: form);
      if (!mounted) return;
      setState(() {
        _documents.clear();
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
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(success)));
    } on DioException catch (error) {
      final response = error.response?.data;
      final message = response is Map ? response['message'] : null;
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message is String ? message : 'Request failed. Please retry.')),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not complete the request.')),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final personal = widget.kind == 'identity';
    return Scaffold(
      appBar: AppBar(title: Text(personal ? 'Owner verification' : 'Ownership evidence')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text('Basic verification is free. Evidence review is not a legal guarantee of ownership.'),
          if (personal) ...[
            DropdownButton<String>(
              value: _channel,
              items: const [
                DropdownMenuItem(value: 'phone', child: Text('Phone')),
                DropdownMenuItem(value: 'email', child: Text('Email')),
              ],
              onChanged: _busy ? null : (value) => setState(() {
                _channel = value!;
                _code.clear();
              }),
            ),
            if (_verifiedContacts.contains(_channel))
              Text(_channel == 'phone' ? 'Phone verified' : 'Email verified')
            else ...[
            OutlinedButton(
              onPressed: _busy ? null : () => _run(
                () async { await _dio.post('/marketplace/contact/send', data: {'channel': _channel}); },
                'Code sent.',
              ),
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
              onPressed: _busy || _code.text.length != 6 ? null : () => _run(
                () async {
                  await _dio.post('/marketplace/contact/verify', data: {
                    'channel': _channel, 'code': _code.text.trim(),
                  });
                  if (!mounted) return;
                  setState(() {
                    _verifiedContacts.add(_channel);
                    _code.clear();
                  });
                },
                'Contact verified.',
              ),
              child: const Text('Verify contact'),
            ),
            ],
          ],
          const SizedBox(height: 16),
          Text(personal ? 'Identity evidence' : 'Evidence of ownership and location',
            style: Theme.of(context).textTheme.titleMedium),
          const Text('Choose a clear photo of supporting evidence. Upload up to four photos.'),
          OutlinedButton(
            onPressed: _busy ? null : () async {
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
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Could not open the photo picker.')),
                );
              }
            },
            child: Text('Add photo (${_documents.length}/4)'),
          ),
          if (_documents.isNotEmpty)
            TextButton(onPressed: _busy ? null : () => setState(_documents.clear),
              child: const Text('Clear selected photos')),
          CheckboxListTile(
            title: const Text('I agree to DaBroker storing these files privately for verification and review.'),
            value: _consent,
            onChanged: _busy ? null : (value) => setState(() => _consent = value ?? false),
          ),
          FilledButton(
            onPressed: _busy || !_consent || _documents.isEmpty ? null : _submit,
            child: const Text('Submit evidence'),
          ),
          if (_busy) const LinearProgressIndicator(),
          const SizedBox(height: 20),
          Text('Recent verification requests', style: Theme.of(context).textTheme.titleMedium),
          FutureBuilder<List<dynamic>>(
            future: _cases,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const LinearProgressIndicator();
              }
              if (snapshot.hasError) {
                return TextButton(
                  onPressed: () => setState(() => _cases = _loadCases()),
                  child: const Text('Could not load requests. Retry'),
                );
              }
              final cases = snapshot.data ?? [];
              if (cases.isEmpty) return const Text('No verification requests yet.');
              return Column(children: cases.map((item) => ListTile(
                title: Text(item['kind'].toString()),
                subtitle: item['decision_reason'] is String ? Text(item['decision_reason'] as String) : null,
                trailing: Text(item['status'].toString().replaceAll('_', ' ')),
              )).toList());
            },
          ),
        ],
      ),
    );
  }
}
