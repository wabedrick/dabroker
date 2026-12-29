import 'dart:async';
import 'package:broker_app/core/api/dio_client.dart';
import 'package:broker_app/core/providers/app_providers.dart';
import 'package:broker_app/data/models/user.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:broker_app/features/inquiries/screens/chat_screen.dart';
import 'package:broker_app/features/inquiries/screens/owner_inquiry_list_screen.dart';
import 'package:broker_app/features/inquiries/widgets/site_visit_card.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class Client implements DioClient {
  @override
  final Dio dio = Dio(BaseOptions(baseUrl: 'https://example.test/api/v1'));
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

User user(int id) => User(
  id: id,
  name: 'Demo owner',
  roles: const ['owner'],
  preferredRole: 'owner',
  status: 'active',
  createdAt: DateTime(2026),
  updatedAt: DateTime(2026),
);

class Auth extends StateNotifier<AuthState> implements AuthStateNotifier {
  Auth() : super(AuthState(user: user(1), isAuthenticated: true));
  void change(User? account) =>
      state = AuthState(user: account, isAuthenticated: account != null);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Map<String, dynamic> message(String id, String text, [int sender = 2]) => {
  'public_id': id,
  'sender_id': sender,
  'message': text,
  'created_at': '2026-12-13T10:00:00Z',
};

void main() {
  late Client client;
  late Auth auth;
  late List<RequestOptions> requests;
  late List<Map<String, dynamic>> messages;
  var failRead = false, failSend = false;
  Completer<void>? holdSend;
  setUp(() {
    client = Client();
    auth = Auth();
    requests = [];
    messages = [message('m1', 'Welcome to DaBroker')];
    failRead = false;
    failSend = false;
    holdSend = null;
    client.dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          requests.add(options);
          if ((options.method == 'GET' && failRead) ||
              (options.method == 'POST' && failSend)) {
            handler.reject(
              DioException(
                requestOptions: options,
                type: DioExceptionType.connectionTimeout,
              ),
            );
            return;
          }
          if (options.method == 'POST') {
            if (options.path == '/blocks') {
              handler.resolve(
                Response(requestOptions: options, statusCode: 201, data: {}),
              );
              return;
            }
            if (holdSend != null) await holdSend!.future;
            final receipt = message(
              'm${messages.length + 1}',
              options.data['message'] as String,
              1,
            );
            messages.add(receipt);
            handler.resolve(
              Response(
                requestOptions: options,
                statusCode: 201,
                data: {'data': receipt},
              ),
            );
            return;
          }
          final page = options.queryParameters['page'] ?? 1;
          final inquiry = <String, dynamic>{
            'public_id': 'i$page',
            'status': 'open',
            'message': 'Can I arrange a viewing?',
            'created_at': '2026-12-13T10:00:00Z',
            'read_at': null,
            'sender': <String, dynamic>{
              'id': 2,
              'name': 'A prospective buyer with a long name',
            },
            'property': <String, dynamic>{
              'id': 'p1',
              'title':
                  'A peaceful Kampala property with a long descriptive title',
            },
            if (options.path != '/inquiries') 'messages': messages,
          };
          handler.resolve(
            Response(
              requestOptions: options,
              statusCode: 200,
              data: options.path == '/inquiries'
                  ? {
                      'data': [inquiry],
                      'meta': {'current_page': page, 'last_page': 2},
                    }
                  : {'data': inquiry},
            ),
          );
        },
      ),
    );
  });
  Finder getSend() => find.byWidgetPredicate(
    (w) => w is IconButton && w.tooltip == 'Send message',
  );
  Future<void> open(
    WidgetTester tester,
    Widget screen, {
    Brightness brightness = Brightness.light,
    double scale = 1,
    bool keyboard = false,
  }) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
    });
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authStateProvider.overrideWith((_) => auth),
          dioClientProvider.overrideWithValue(client),
        ],
        child: MaterialApp(
          theme: ThemeData(
            colorScheme: ColorScheme.fromSeed(
              seedColor: Colors.teal,
              brightness: brightness,
            ),
          ),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(scale),
              viewInsets: EdgeInsets.only(bottom: keyboard ? 300 : 0),
            ),
            child: child!,
          ),
          home: screen,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'send is enabled by content, single flight and shows its immutable receipt',
    (tester) async {
      await open(
        tester,
        const ChatScreen(inquiryId: 'i1', title: 'Conversation'),
      );
      expect(tester.widget<IconButton>(getSend()).onPressed, isNull);
      await tester.enterText(find.byType(TextField), 'Hello owner');
      await tester.pump();
      expect(tester.widget<IconButton>(getSend()).onPressed, isNotNull);
      holdSend = Completer<void>();
      await tester.tap(getSend());
      await tester.pump();
      await tester.tap(getSend());
      await tester.pump(const Duration(milliseconds: 50));
      expect(requests.where((r) => r.method == 'POST').length, 1);
      holdSend!.complete();
      await tester.pumpAndSettle();
      expect(find.text('Hello owner'), findsOneWidget);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        isEmpty,
      );
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('the other person and their messages can be reported', (
    tester,
  ) async {
    messages.add(message('m2', 'My own words', 1));
    await open(
      tester,
      const ChatScreen(inquiryId: 'i1', title: 'Conversation'),
    );
    // Only the received message, not one's own.
    expect(find.byTooltip('Report this message'), findsOneWidget);
    await tester.tap(find.byTooltip('Report this message'));
    await tester.pumpAndSettle();
    expect(find.text('Report this message'), findsOneWidget);
    await tester.ensureVisible(find.text('Cancel'));
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Conversation options'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Report A prospective'), findsOneWidget);
    await tester.tap(find.textContaining('Block A prospective'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Block'));
    await tester.pumpAndSettle();
    final sent = requests.singleWhere(
      (r) => r.path == '/blocks' && r.method == 'POST',
    );
    expect(sent.data, {'user_id': 2});
  });

  testWidgets('unconfirmed delivery retains draft without automatic resend', (
    tester,
  ) async {
    await open(
      tester,
      const ChatScreen(inquiryId: 'i1', title: 'Conversation'),
    );
    await tester.enterText(find.byType(TextField), 'Keep this draft');
    await tester.pump();
    failSend = true;
    await tester.tap(getSend());
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      'Keep this draft',
    );
    expect(find.textContaining('Delivery not confirmed'), findsOneWidget);
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    expect(requests.where((r) => r.method == 'POST').length, 1);
    failSend = false;
    await tester.tap(getSend());
    await tester.pumpAndSettle();
    expect(requests.where((r) => r.method == 'POST').length, 2);
    expect(find.textContaining('Delivery not confirmed'), findsNothing);
  });
  testWidgets('background and covered routes pause network polling', (
    tester,
  ) async {
    await open(
      tester,
      const ChatScreen(inquiryId: 'i1', title: 'Conversation'),
    );
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    final beforePause = requests.length;
    await tester.pump(const Duration(seconds: 9));
    expect(requests.length, beforePause);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(requests.length, beforePause + 1);
    final nav = tester.state<NavigatorState>(find.byType(Navigator));
    unawaited(
      nav.push(
        MaterialPageRoute<void>(
          builder: (_) => const Scaffold(body: Text('Another screen')),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final covered = requests.length;
    await tester.pump(const Duration(seconds: 6));
    expect(requests.length, covered);
    nav.pop();
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(requests.length, greaterThan(covered));
  });
  testWidgets(
    'switching account clears the draft and guests make no chat requests',
    (tester) async {
      await open(
        tester,
        const ChatScreen(inquiryId: 'i1', title: 'Conversation'),
      );
      await tester.enterText(find.byType(TextField), 'Private draft');
      auth.change(user(3));
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        isEmpty,
      );
      auth.change(null);
      await tester.pumpAndSettle();
      final count = requests.length;
      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();
      expect(requests.length, count);
      expect(find.text('Welcome to DaBroker'), findsNothing);
    },
  );
  testWidgets(
    'booking chat resolves its inquiry before sending to that inquiry',
    (tester) async {
      await open(
        tester,
        const ChatScreen(bookingId: 'booking-7', title: 'Host'),
      );
      expect(requests.first.path, '/bookings/booking-7/inquiry');
      await tester.enterText(find.byType(TextField), 'Arrival time');
      await tester.pump();
      await tester.tap(getSend());
      await tester.pumpAndSettle();
      expect(
        requests.where((r) => r.method == 'POST').single.path,
        '/inquiries/i1/messages',
      );
    },
  );
  for (final brightness in Brightness.values) {
    testWidgets(
      'site visits and composer fit enlarged text and keyboard in $brightness',
      (tester) async {
        messages = [
          message(
            'visit',
            '[SITE VISIT REQUEST]\nProperty: Kampala plot\nDate: Tomorrow\nTime: Morning\nNote: Please call before arrival',
          ),
        ];
        await open(
          tester,
          const ChatScreen(
            inquiryId: 'i1',
            title: 'A very long conversation title',
          ),
          brightness: brightness,
          scale: 2,
          keyboard: true,
        );
        expect(find.byType(SiteVisitCard), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.enterText(
          find.byType(TextField),
          'A multiline draft\nSecond line\nThird line',
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );
  }
  testWidgets('inbox paginates previews and survives refresh failure', (
    tester,
  ) async {
    await open(tester, const OwnerInquiryListScreen());
    expect(
      find.text('Initial inquiry: Can I arrange a viewing?'),
      findsOneWidget,
    );
    expect(find.text('Unread'), findsOneWidget);
    await tester.tap(find.text('Load more conversations'));
    await tester.pumpAndSettle();
    expect(find.text('Unread'), findsNWidgets(2));
    failRead = true;
    await tester.tap(find.byTooltip('Refresh conversations'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Your conversations are still here'),
      findsOneWidget,
    );
    expect(find.text('Unread'), findsNWidgets(2));
  });
  testWidgets('new replies do not pull the reader away from older messages', (
    tester,
  ) async {
    messages = List.generate(
      40,
      (i) => message(i.toString().padLeft(3, '0'), 'Historical message $i'),
    );
    await open(
      tester,
      const ChatScreen(inquiryId: 'i1', title: 'Conversation'),
    );
    final list = tester.widget<ListView>(find.byType(ListView));
    list.controller!.jumpTo(400);
    await tester.pumpAndSettle();
    messages.add(message('999', 'A new reply'));
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(list.controller!.offset, greaterThan(120));
    expect(find.text('New messages'), findsOneWidget);
    await tester.tap(find.text('New messages'));
    await tester.pumpAndSettle();
    expect(list.controller!.offset, 0);
    expect(find.text('A new reply'), findsOneWidget);
  });
  testWidgets('empty inbox remains scrollable and retries initial failure', (
    tester,
  ) async {
    client.dio.interceptors.clear();
    var fail = true;
    client.dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          if (fail) {
            handler.reject(DioException(requestOptions: options));
            return;
          }
          handler.resolve(
            Response(requestOptions: options, data: {'data': <dynamic>[]}),
          );
        },
      ),
    );
    await open(tester, const OwnerInquiryListScreen());
    expect(find.text('Could not load conversations'), findsOneWidget);
    fail = false;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('No conversations yet'), findsOneWidget);
    expect(find.byType(Scrollable), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
