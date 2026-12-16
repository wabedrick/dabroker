import 'package:broker_app/features/admin/data/dio_admin_review_repository.dart';
import 'package:broker_app/features/admin/models/admin_review.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

AdminReviewQuery query({
  bool deletions = false,
  String status = 'pending',
  String kind = 'identity',
  int page = 1,
  String? propertyId,
  String? lodgingId,
}) => (
  deletions: deletions,
  status: status,
  kind: kind,
  page: page,
  propertyId: propertyId,
  lodgingId: lodgingId,
);

Map<String, dynamic> caseJson([Map<String, dynamic> extra = const {}]) => {
  'id': 'case-1',
  'kind': 'identity',
  'status': 'pending',
  'submitted_by': 7,
  'applicant': {'id': 7, 'name': 'Demo owner', 'email': 'owner@example.test'},
  'documents': ['evidence-1', 'evidence-2'],
  'notes': 'Please verify me.',
  ...extra,
};

void main() {
  late Dio dio;
  late List<RequestOptions> requests;
  late Object? Function(RequestOptions) reply;
  late DioAdminReviewRepository repository;
  setUp(() {
    dio = Dio();
    requests = [];
    reply = (_) => {'data': []};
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
    repository = DioAdminReviewRepository(dio);
  });
  tearDown(() => dio.close(force: true));

  test('queue filters reach the server and cases are typed', () async {
    reply = (_) => {
      'data': [
        caseJson({
          'listing': {'title': 'Kampala house'},
          'verification_method': 'in_person',
          'decision_reason': 'Met in person',
        }),
      ],
      'last_page': 3,
    };
    final page = await repository.fetch(
      query(status: 'under_review', kind: 'ownership', page: 2),
    );
    final request = requests.single;
    expect(request.path, '/admin/marketplace/verifications');
    expect(request.queryParameters, {
      'page': 2,
      'status': 'under_review',
      'kind': 'ownership',
    });
    expect(page.lastPage, 3);
    final item = page.items.single;
    expect(item.id, 'case-1');
    expect(item.submittedBy, 7);
    expect(item.applicantName, 'Demo owner');
    expect(item.listingTitle, 'Kampala house');
    expect(item.note, 'Please verify me.');
    expect(item.decisionReason, 'Met in person');
    expect(item.verificationMethod, 'in_person');
    expect(item.documents, ['evidence-1', 'evidence-2']);
    expect(() => page.items.clear(), throwsUnsupportedError);
  });

  test('"all" filters and focused routes omit status and kind', () async {
    await repository.fetch(query(status: 'all', kind: 'all'));
    await repository.fetch(query(propertyId: 'property-1'));
    await repository.fetch(query(lodgingId: 'stay'));
    expect(requests.map((r) => r.queryParameters), [
      {'page': 1},
      {'page': 1, 'property': 'property-1', 'kind': 'identity'},
      {'page': 1, 'lodging': 'stay'},
    ]);
  });

  test('deletion requests use their own endpoint and identifiers', () async {
    reply = (_) => {
      'data': [
        {
          'public_id': 'delete-1',
          'target_type': 'property',
          'target_label': 'Demo property',
          'status': 'pending',
          'reason': 'Duplicate listing.',
          'requested_by': 2,
        },
      ],
    };
    final page = await repository.fetch(query(deletions: true));
    expect(requests.single.path, '/admin/deletion-requests');
    expect(requests.single.queryParameters, {'page': 1, 'status': 'pending'});
    final item = page.items.single;
    expect(
      (item.id, item.kind, item.targetLabel),
      ('delete-1', 'property', 'Demo property'),
    );
    expect(item.requester, '2', reason: 'falls back to the requester id');
    expect(item.note, 'Duplicate listing.');
    expect(page.lastPage, 1);
  });

  test('owner and lodging review details are typed', () async {
    reply = (_) => {
      'data': [],
      'owner_review': {
        'owner': {
          'id': 7,
          'name': 'Demo owner',
          'email': 'owner@example.test',
          'phone': '',
          'status': 'active',
          'email_verified_at': '2026-01-01',
        },
        'property': {'title': 'Kampala house', 'city': 'Kampala'},
        'owner_verified': false,
        'can_review': true,
        'can_verify_in_person': true,
        'review_blocker': null,
      },
      'lodging_review': {
        'host': {'name': 'Garden host', 'email_verified_at': null},
        'lodging': {'title': 'Garden stay'},
        'publication_ready': false,
        'identity_verified': true,
        'requirements': ['Approve ownership evidence.'],
        'can_verify_in_person': false,
      },
    };
    final page = await repository.fetch(query(propertyId: 'property-1'));
    final owner = page.ownerReview!;
    expect(owner.ownerId, 7);
    expect(owner.ownerPhone, isNull, reason: 'blank phone is not shown');
    expect(owner.ownerEmailVerified, isTrue);
    expect((owner.canReview, owner.canVerifyInPerson), (true, true));
    expect(owner.reviewBlocker, isNull);
    final lodging = page.lodgingReview!;
    expect(lodging.hostEmailVerified, isFalse);
    expect(lodging.identityVerified, isTrue);
    expect(lodging.ownershipVerified, isNull, reason: 'not reported');
    expect(lodging.requirements, ['Approve ownership evidence.']);
  });

  for (final invalid in <String, Object?>{
    'non-map body': ['case'],
    'missing data': {'last_page': 1},
    'zero last page': {'data': [], 'last_page': 0},
    'case without id': {
      'data': [caseJson()..remove('id')],
    },
    'string submitter': {
      'data': [
        caseJson({'submitted_by': '7'}),
      ],
    },
    'string flag': {
      'data': [],
      'owner_review': {
        'owner': {'name': 'x'},
        'property': {},
        'can_review': 'yes',
      },
    },
    'lodging without host name': {
      'data': [],
      'lodging_review': {
        'host': {},
        'lodging': {'title': 'Stay'},
      },
    },
  }.entries) {
    test('malformed review pages are rejected: ${invalid.key}', () async {
      reply = (_) => invalid.value;
      await expectLater(
        repository.fetch(query()),
        throwsA(
          isA<AdminReviewFailure>().having(
            (failure) => failure.message,
            'message',
            contains('Could not read the review details'),
          ),
        ),
      );
    });
  }

  test('decisions patch the matching record with a trimmed reason', () async {
    final item = AdminReviewItem(id: 'case 1', kind: 'ownership', status: 'x');
    await repository.decide(
      item,
      deletion: false,
      status: 'approved',
      reason: '  ',
      locationConfirmed: true,
    );
    await repository.decide(
      item,
      deletion: true,
      status: 'rejected',
      reason: ' Not a duplicate ',
    );
    expect(requests.map((r) => (r.method, r.path)), [
      ('PATCH', '/admin/marketplace/verifications/case%201'),
      ('PATCH', '/admin/deletion-requests/case%201'),
    ]);
    expect(requests.first.data, {
      'status': 'approved',
      'location_confirmed': true,
    });
    expect(requests.last.data, {
      'status': 'rejected',
      'reason': 'Not a duplicate',
    });
  });

  test('evidence downloads as bytes and recognises images', () async {
    reply = (_) => [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a];
    final png = await repository.evidence('case-1', 'doc-1');
    expect(
      requests.single.path,
      '/admin/marketplace/verifications/case-1/documents/doc-1',
    );
    expect(requests.single.responseType, ResponseType.bytes);
    expect(png.isImage, isTrue);
    reply = (_) => '%PDF-1.7'.codeUnits;
    expect((await repository.evidence('case-1', 'doc-2')).isImage, isFalse);
    reply = (_) => <int>[];
    await expectLater(
      repository.evidence('case-1', 'doc-3'),
      throwsA(isA<AdminReviewFailure>()),
    );
  });

  test('in-person verification targets property owners or lodgings', () async {
    await repository.verifyInPerson((
      lodging: false,
      id: 'property-1',
    ), reason: ' Met the owner at the site. ');
    await repository.verifyInPerson(
      (lodging: true, id: 'stay'),
      reason: 'Visited the lodging and host.',
      locationConfirmed: true,
    );
    expect(requests.map((r) => r.path), [
      '/admin/marketplace/properties/property-1/verify-owner-in-person',
      '/admin/marketplace/lodgings/stay/verify-in-person',
    ]);
    expect(requests.first.data, {
      'reason': 'Met the owner at the site.',
      'in_person_confirmed': true,
    });
    expect(requests.last.data, {
      'reason': 'Visited the lodging and host.',
      'in_person_confirmed': true,
      'location_confirmed': true,
    });
  });

  test('server errors keep their safe message and status', () async {
    reply = (request) => DioException(
      requestOptions: request,
      type: DioExceptionType.badResponse,
      response: Response(
        requestOptions: request,
        statusCode: 409,
        data: {'message': 'This request needs another review.'},
      ),
    );
    await expectLater(
      repository.verifyInPerson((
        lodging: false,
        id: 'property-1',
      ), reason: 'Met the owner at the site.'),
      throwsA(
        isA<AdminReviewFailure>()
            .having(
              (f) => f.message,
              'message',
              'This request needs another review.',
            )
            .having((f) => f.statusCode, 'status', 409),
      ),
    );
  });
}
