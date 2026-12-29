// ignore_for_file: invalid_use_of_visible_for_testing_member
// Runs the app's own networking code against a real server from sign-up to
// account deletion, with no stand-ins. Start it with run_live_server_flow.sh,
// which makes a throwaway server. It creates and deletes accounts, so it
// refuses any address that is not this computer.
import 'dart:io';

import 'package:broker_app/core/api/dio_client.dart';
import 'package:broker_app/core/auth/auth_repository.dart';
import 'package:broker_app/core/errors/request_failure.dart';
import 'package:broker_app/core/storage/storage_service.dart';
import 'package:broker_app/data/models/user.dart';
import 'package:broker_app/features/admin/data/admin_repository.dart';
import 'package:broker_app/features/admin/data/dio_admin_review_repository.dart';
import 'package:broker_app/features/admin/models/content_report.dart';
import 'package:broker_app/features/admin/models/moderation_failure.dart';
import 'package:broker_app/features/bookings/repositories/booking_api_client.dart';
import 'package:broker_app/features/bookings/repositories/booking_repository.dart';
import 'package:broker_app/features/inquiries/repositories/inquiry_api_client.dart';
import 'package:broker_app/features/inquiries/repositories/inquiry_repository.dart';
import 'package:broker_app/features/lodgings/repositories/lodging_api_client.dart';
import 'package:broker_app/features/lodgings/repositories/lodging_repository.dart';
import 'package:broker_app/features/properties/models/property_query_params.dart';
import 'package:broker_app/features/properties/repositories/property_api_client.dart';
import 'package:broker_app/features/properties/repositories/property_repository.dart';
import 'package:broker_app/features/safety/models/report_subject.dart';
import 'package:broker_app/features/safety/repositories/safety_repository.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _server = String.fromEnvironment('LIVE_SERVER');
const _mailLog = String.fromEnvironment('LIVE_MAIL_LOG');
const _photo = String.fromEnvironment('LIVE_PHOTO');
const _password = 'Example-password-1';

/// One signed-in person's app.
class _Phone {
  _Phone(StorageService storage) {
    final client = DioClient(
      baseUrl: '$_server/api/v1',
      tokenGetter: () async => token,
      onPolicyRequired: () async {
        policyQuestions++;
        await safety.acceptPolicies();
        return true;
      },
    );
    auth = AuthRepository(client, storage);
    safety = DioSafetyRepository(client.dio);
    admin = AdminRepository(client);
    reviews = DioAdminReviewRepository(client.dio);
    properties = PropertyRepository(PropertyApiClient(client.dio));
    lodgings = LodgingRepository(LodgingApiClient(client.dio));
    bookings = BookingRepository(BookingApiClient(client.dio));
    inquiries = InquiryRepository(InquiryApiClient(client.dio));
  }

  String? token;
  int policyQuestions = 0;
  late final AuthRepository auth;
  late final SafetyRepository safety;
  late final AdminRepository admin;
  late final DioAdminReviewRepository reviews;
  late final PropertyRepository properties;
  late final LodgingRepository lodgings;
  late final BookingRepository bookings;
  late final InquiryRepository inquiries;

  Future<User> signIn(String email, String password, {String? code}) async {
    final response = await auth.login(
      identifier: email,
      password: password,
      code: code,
    );
    token = response.token;
    return response.data;
  }
}

/// The newest emailed code.
Future<String> _emailedCode() async => RegExp(
  r'otp-code">(\d{6})<',
).allMatches(await File(_mailLog).readAsString()).last.group(1)!;

Future<(int, String)> _page(String path) async {
  final request = await HttpClient().getUrl(Uri.parse('$_server$path'));
  final response = await request.close();
  final body = await response.transform(const SystemEncoding().decoder).join();
  return (response.statusCode, body);
}

Matcher _refused(int status) => throwsA(
  isA<RequestFailure>().having((e) => e.statusCode, 'status', status),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the whole journey works against a real server', () async {
    expect(
      Uri.parse(_server).host,
      '127.0.0.1',
      reason: 'Only ever run this against a throwaway server.',
    );
    HttpOverrides.global = null;
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
    final storage = StorageService(await SharedPreferences.getInstance());
    _Phone phone() => _Phone(storage);
    void done(String step) => printOnFailure('done: $step');

    final started = Stopwatch()..start();

    // Public pages.
    for (final path in [
      '/privacy-policy',
      '/terms-and-conditions',
      '/community-guidelines',
      '/refund-policy',
      '/support',
      '/delete-account',
    ]) {
      final (status, body) = await _page(path);
      expect(status, 200, reason: path);
      expect(body, contains('DaBroker'));
    }
    done('public pages');

    // Sign-up, confirmation and sign-in.
    final seller = phone(), guest = phone(), staff = phone();
    Future<User> join(_Phone app, String name, String role) async {
      final email = '$role@example.com';
      await app.auth.register(
        name: name,
        email: email,
        password: _password,
        passwordConfirmation: _password,
        preferredRole: role,
        // The seller is asked later, when first posting.
        agreedToPolicies: role != 'seller',
      );
      // Only once: the server allows five sign-ins a minute.
      if (role == 'seller') {
        await expectLater(app.signIn(email, _password), _refused(422));
      }
      await app.auth.verifyOtp(
        identifier: email,
        otp: await _emailedCode(),
        purpose: 'registration',
      );
      return app.signIn(email, _password);
    }

    final owner = await join(seller, 'Sarah Seller', 'seller');
    final visitor = await join(guest, 'Grace Guest', 'buyer');
    done('sign-up and sign-in');

    // An administrator's password is not enough.
    await expectLater(
      staff.signIn('staff@example.com', _password),
      _refused(422),
    );
    await staff.signIn(
      'staff@example.com',
      _password,
      code: await _emailedCode(),
    );
    started.reset();
    done('administrator code');

    // Listing a property, with a photo.
    final property = await seller.properties.createProperty({
      'title': 'Live flow house',
      'type': 'house',
      'category': 'sale',
      'price': 100000,
      'currency': 'UGX',
      'size': 500,
      'size_unit': 'sqm',
      'city': 'Kampala',
      'country': 'Uganda',
      'metadata': {
        'tenure': 'mailo',
        'title_status': 'available',
        'bedrooms': 3,
        'bathrooms': 2,
      },
    });
    expect(seller.policyQuestions, 1, reason: 'asked once to accept the terms');
    final photo = await seller.properties.uploadPropertyMedia(
      property.id,
      File(_photo),
    );
    Future<Set<String>> found(_Phone app, String text) async => {
      for (final item in (await app.properties.fetchProperties(
        page: 1,
        perPage: 15,
        params: PropertyQueryParams(search: text),
      )).data)
        item.id,
    };
    expect(await found(guest, 'Live flow'), isEmpty, reason: 'still pending');
    await expectLater(
      guest.properties.updateProperty(property.id, {'title': 'Mine now'}),
      _refused(403),
    );
    // Not published until the owner's identity is approved.
    await expectLater(
      staff.admin.approveProperty(property.id),
      throwsA(isA<ModerationFailure>()),
    );
    await staff.reviews.verifyInPerson((
      id: property.id,
      lodging: false,
    ), reason: 'Met the owner and checked their identity card.');
    expect(await found(guest, 'flow house'), {property.id});
    expect(await found(guest, 'nothing like this'), isEmpty);
    done('property, photo, approval and search');

    // Accommodation and a booking.
    final lodging = await seller.lodgings.createLodging({
      'title': 'Live flow villa',
      'type': 'villa',
      'price_per_night': '75000',
      'currency': 'UGX',
      'max_guests': 4,
      'total_rooms': 2,
      'description': 'A furnished villa',
      'city': 'Kampala',
      'country': 'Uganda',
      'amenities': ['WiFi'],
    });
    await staff.reviews.verifyInPerson(
      (id: lodging.id, lodging: true),
      reason: 'Visited the villa and checked its documents.',
      locationConfirmed: true,
    );
    await staff.admin.approveLodging(lodging.id);
    String day(int days) => DateTime.now()
        .add(Duration(days: days))
        .toIso8601String()
        .substring(0, 10);
    final booking = await guest.bookings.createBooking({
      'lodging_id': lodging.id,
      'check_in': day(10),
      'check_out': day(12),
      'guests_count': 2,
      'rooms_count': 1,
    });
    expect((await seller.bookings.getHostBookings()).single.id, booking.id);
    done('accommodation and booking');

    // Messages, reports and moderation.
    await guest.properties.contactOwner(
      propertyId: property.id,
      message: 'Is the house still available?',
    );
    final inquiry = (await seller.inquiries.getOwnerInquiries()).firstWhere(
      (item) => item.property?.id == property.id,
    );
    await seller.inquiries.sendMessage(inquiry.publicId, 'Yes, it is.');
    await expectLater(
      guest.safety.report(
        const ReportSubject.property('unknown'),
        ReportReason.spam,
      ),
      throwsA(isA<RequestFailure>()),
    );
    await guest.safety.report(
      ReportSubject.photo(photo.id!),
      ReportReason.misleading,
      details: 'Not this house',
    );
    await guest.safety.report(
      ReportSubject.person(owner.id),
      ReportReason.harassment,
    );
    final reports = (await staff.admin.fetchContentReports()).reports;
    expect(reports.map((item) => item.subjectType).toSet(), {'photo', 'user'});
    await expectLater(
      guest.admin.fetchContentReports(),
      throwsA(anything),
      reason: 'only staff see reports',
    );
    await staff.admin.reviewContentReport(
      reports.firstWhere((item) => item.subjectType == 'photo').id,
      ReportDecision.remove,
      'Wrong photo',
    );
    expect((await staff.admin.fetchContentReports()).reports, hasLength(1));
    done('messages, reports and moderation');

    // Blocking hides listings and stops messages both ways.
    await guest.safety.block(owner.id);
    expect((await guest.safety.blockedPeople()).single.userId, owner.id);
    expect(await phoneFinds(guest, 'house'), isEmpty);
    await expectLater(
      seller.inquiries.sendMessage(inquiry.publicId, 'Hello?'),
      _refused(403),
    );
    await guest.safety.unblock(owner.id);
    await seller.inquiries.sendMessage(inquiry.publicId, 'Hello again.');
    done('blocking');

    // Password reset ends the old password. The wait clears the sign-in limit.
    final wait = const Duration(seconds: 62) - started.elapsed;
    if (!wait.isNegative) await Future<void>.delayed(wait);
    await guest.auth.forgotPassword(identifier: 'buyer@example.com');
    await guest.auth.resetPassword(
      identifier: 'buyer@example.com',
      otp: await _emailedCode(),
      password: 'Another-password-2',
      passwordConfirmation: 'Another-password-2',
    );
    await expectLater(
      guest.signIn('buyer@example.com', _password),
      _refused(422),
    );
    await guest.signIn('buyer@example.com', 'Another-password-2');
    done('password reset');

    // Deleting the account.
    await expectLater(guest.auth.deleteAccount('wrong'), throwsA(anything));
    expect((await guest.auth.accountDeletionStatus()).canDelete, isTrue);
    await guest.auth.deleteAccount('Another-password-2');
    await expectLater(guest.auth.getProfile(), _refused(401));
    await expectLater(
      guest.signIn('buyer@example.com', 'Another-password-2'),
      _refused(422),
    );
    final kept = await seller.inquiries.getInquiry(inquiry.publicId);
    final texts = kept.messages.map((item) => item.message).join(' ');
    expect(texts, contains('Yes, it is.'), reason: 'the other side is kept');
    expect(texts, isNot(contains('still available')));
    expect(visitor.id, isNot(owner.id));
    done('account deletion');
  }, timeout: const Timeout(Duration(minutes: 3)));
}

/// Titles a person finds on a second page size, so no cached answer is used.
Future<List<String>> phoneFinds(_Phone app, String text) async => [
  for (final item in (await app.properties.fetchProperties(
    page: 1,
    perPage: 14,
    params: PropertyQueryParams(search: text),
  )).data)
    item.title,
];
