import 'dart:io';
import 'package:broker_app/features/marketplace/models/marketplace_verification.dart';
import 'package:broker_app/features/marketplace/repositories/dio_verification_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> overviewJson({
  Object? ownerVerified = false,
  Object? cases,
  Object? contacts = const {'email': true, 'phone': false},
  Object? policy = const {'version': 'v2', 'retention_days': 90},
}) => {
  'owner_verified': ownerVerified,
  'data':
      cases ??
      [
        {
          'id': 'case-2',
          'kind': 'identity',
          'status': 'under_review',
          'decision_reason': null,
        },
        {
          'id': 'case-1',
          'kind': 'identity',
          'status': 'rejected',
          'decision_reason': 'Photo was blurred',
        },
      ],
  'contact_verified': contacts,
  'evidence_policy': policy,
};

void main() {
  late Dio dio;
  late List<RequestOptions> requests;
  late Object? Function(RequestOptions) reply;
  late DioVerificationRepository repository;
  setUp(() {
    dio = Dio();
    requests = [];
    reply = (_) => const {};
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (request, handler) {
          requests.add(request);
          final data = reply(request);
          if (data is DioException) {
            handler.reject(data);
          } else {
            handler.resolve(Response(requestOptions: request, data: data));
          }
        },
      ),
    );
    repository = DioVerificationRepository(
      dio,
      readFile: (file) async {
        if (file.path == 'missing') {
          throw const FileSystemException('gone', 'missing');
        }
        return MultipartFile.fromString('image', filename: file.name);
      },
    );
  });
  tearDown(() => dio.close(force: true));

  DioException rejection(RequestOptions request, int status, Object data) =>
      DioException(
        requestOptions: request,
        type: DioExceptionType.badResponse,
        response: Response(
          requestOptions: request,
          statusCode: status,
          data: data,
        ),
      );

  test('overview reads cases, contact status and evidence policy', () async {
    reply = (_) => overviewJson();
    final result = await repository.overview();
    expect(requests.single.path, '/marketplace/verifications');
    expect(result.ownerVerified, isFalse);
    expect(result.emailVerified, isTrue);
    expect(
      result.policy,
      const EvidencePolicy(version: 'v2', retentionDays: 90),
    );
    expect(result.cases.map((item) => item.id), ['case-2', 'case-1']);
    expect(result.cases.last.decisionReason, 'Photo was blurred');
    expect(result.cases.first.statusLabel, 'under review');
    expect(result.ownerPending, isTrue, reason: 'latest identity case wins');
    expect(result.ownerSummary, 'Verification awaiting review');
    expect(() => result.cases.clear(), throwsUnsupportedError);
  });

  test(
    'older responses without ids, contacts or policy are accepted',
    () async {
      reply = (_) => {
        'owner_verified': true,
        'data': [
          {'kind': 'identity', 'status': 'approved'},
        ],
      };
      final result = await repository.overview();
      expect(result.cases.single.id, isNull);
      expect(result.emailVerified, isFalse);
      expect(result.policy, isNull);
      expect(result.ownerSummary, 'Verified owner');
    },
  );

  for (final invalid in <String, Map<String, dynamic>>{
    'missing owner flag': overviewJson()..remove('owner_verified'),
    'string owner flag': overviewJson(ownerVerified: 'true'),
    'missing cases': overviewJson()..remove('data'),
    'case without status': overviewJson(
      cases: [
        {'kind': 'identity'},
      ],
    ),
    'numeric reason': overviewJson(
      cases: [
        {'kind': 'identity', 'status': 'rejected', 'decision_reason': 4},
      ],
    ),
    'string email flag': overviewJson(contacts: {'email': 'yes'}),
    'zero retention': overviewJson(
      policy: {'version': 'v2', 'retention_days': 0},
    ),
    'blank policy version': overviewJson(
      policy: {'version': ' ', 'retention_days': 30},
    ),
  }.entries) {
    test('malformed overview is rejected: ${invalid.key}', () async {
      reply = (_) => invalid.value;
      await expectLater(
        repository.overview(),
        throwsA(
          isA<VerificationFailure>().having(
            (failure) => failure.message,
            'message',
            contains('Could not read verification information'),
          ),
        ),
      );
    });
  }

  test('listing requirements encode the subject and validate limits', () async {
    reply = (_) => {
      'data': {
        'minimum_documents': 2,
        'maximum_documents': 4,
        'accepted_evidence': ['Land title', 'Sale agreement'],
        'instructions': 'Show the title and the site.',
      },
    };
    final rule = await repository.requirements(
      VerificationKind.lodging,
      'abc/def',
    );
    expect(
      requests.single.path,
      '/marketplace/ownership-requirements/lodging/abc%2Fdef',
    );
    expect(rule.minimumDocuments, 2);
    expect(rule.maximumDocuments, 4);
    expect(rule.acceptedEvidence, ['Land title', 'Sale agreement']);
    expect(rule.instructions, 'Show the title and the site.');

    reply = (_) => {
      'data': {
        'minimum_documents': 5,
        'maximum_documents': 4,
        'instructions': 'x',
      },
    };
    await expectLater(
      repository.requirements(VerificationKind.property, 'id'),
      throwsA(isA<VerificationFailure>()),
    );
  });

  test('contact commands send the email channel and trimmed code', () async {
    reply = (_) => {'message': 'ok'};
    await repository.sendEmailCode();
    await repository.verifyEmail('123456');
    expect(requests.map((r) => (r.method, r.path)), [
      ('POST', '/marketplace/contact/send'),
      ('POST', '/marketplace/contact/verify'),
    ]);
    expect(requests.first.data, {'channel': 'email'});
    expect(requests.last.data, {'channel': 'email', 'code': '123456'});
  });

  test('submission sends the target, consent version and every file', () async {
    reply = (_) => {'data': {}};
    await repository.submit(
      (
        kind: VerificationKind.authorization,
        subject: 'organization-1',
        employeeId: 7,
      ),
      consentVersion: 'v2',
      documents: const [
        EvidenceFile(path: 'a', name: 'a.jpg'),
        EvidenceFile(path: 'b', name: 'b.jpg'),
      ],
    );
    final form = requests.single.data as FormData;
    expect(Map.fromEntries(form.fields), {
      'kind': 'authorization',
      'consent': '1',
      'consent_version': 'v2',
      'subject': 'organization-1',
      'employee_id': '7',
    });
    expect(form.files.map((entry) => entry.key), [
      'documents[]',
      'documents[]',
    ]);
    expect(form.files.map((entry) => entry.value.filename), ['a.jpg', 'b.jpg']);
  });

  test('an unreadable photo fails before any upload is attempted', () async {
    await expectLater(
      repository.submit(
        (kind: VerificationKind.identity, subject: null, employeeId: null),
        consentVersion: 'v2',
        documents: const [EvidenceFile(path: 'missing', name: 'x.jpg')],
      ),
      throwsA(
        isA<VerificationFailure>().having(
          (failure) => failure.message,
          'message',
          contains('Could not read the selected photos'),
        ),
      ),
    );
    expect(requests, isEmpty);
  });

  test('a stale consent version is reported as expired consent', () async {
    reply = (request) => rejection(request, 422, {
      'message': 'The selected consent version is invalid.',
      'errors': {
        'consent_version': ['The selected consent version is invalid.'],
      },
    });
    await expectLater(
      repository.submit(
        (kind: VerificationKind.identity, subject: null, employeeId: null),
        consentVersion: 'v1',
        documents: const [EvidenceFile(path: 'a', name: 'a.jpg')],
      ),
      throwsA(
        isA<VerificationFailure>()
            .having((failure) => failure.consentExpired, 'expired', isTrue)
            .having((failure) => failure.statusCode, 'status', 422),
      ),
    );
  });

  test('server diagnostics are never shown and Dio is not exposed', () async {
    reply = (request) =>
        rejection(request, 500, {'message': 'SQLSTATE[42S22] column missing'});
    await expectLater(
      repository.sendEmailCode(),
      throwsA(
        isA<VerificationFailure>()
            .having(
              (failure) => failure.message,
              'message',
              isNot(contains('SQLSTATE')),
            )
            .having((failure) => failure.consentExpired, 'expired', isFalse),
      ),
    );
  });
}
