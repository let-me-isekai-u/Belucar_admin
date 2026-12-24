import 'dart:async';
import 'dart:convert';
import 'package:belucar_admin/models/chat/chat_message_dto.dart';
import 'package:belucar_admin/screens/admin_workspace_screen.dart';
import 'package:belucar_admin/screens/admin_ui.dart';
import 'package:belucar_admin/screens/broker_rides/broker_ride_approval_detail_screen.dart';
import 'package:belucar_admin/screens/chat_to_order/chat_page/text_screen.dart';
import 'package:belucar_admin/screens/chat_to_order/list.dart';
import 'package:belucar_admin/screens/work_tools.dart';
import 'package:belucar_admin/services/admin_session.dart';
import 'package:belucar_admin/services/firebase_notification_service.dart';
import 'package:belucar_admin/services/api_chat_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

http.Response json(Object value, [int status = 200]) =>
    http.Response.bytes(utf8.encode(jsonEncode(value)), status);
Widget app(Widget child) => MaterialApp(theme: adminTheme(), home: child);
void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({
      'accessToken': 'test',
      'refreshToken': 'refresh',
    });
  });
  tearDown(() {
    AdminColors.night.value = false;
    FirebaseNotificationService.pending.value = null;
    AdminSession.current = null;
    AdminSession.onExpired = null;
  });
  test('Vietnamese search handles upper case, tones and decomposed vowels', () {
    expect(foldVietnamese(' ĐẶNG Hải Yến '), 'dang hai yen');
    expect(foldVietnamese('Nguyễn'), 'nguyen');
  });
  test('white surfaces and dark primary actions are the default', () {
    final theme = adminTheme();
    expect(theme.scaffoldBackgroundColor, Colors.white);
    expect(theme.appBarTheme.backgroundColor, Colors.white);
    expect(theme.navigationBarTheme.backgroundColor, Colors.white);
    expect(theme.cardTheme.color, Colors.white);
    expect(
      theme.filledButtonTheme.style!.backgroundColor!.resolve({}),
      AdminColors.forest,
    );
  });
  test('only typed admin targets are accepted', () {
    for (final value in [
      'https://example.org',
      'chat:-4',
      'chat:0',
      'ride:2147483648',
      'nope:1',
      'chat:1?x',
      'ride:1/2',
    ]) {
      FirebaseNotificationService.receive(value);
      expect(FirebaseNotificationService.pending.value, isNull);
    }
    FirebaseNotificationService.receive('chat:4294967296');
    expect(FirebaseNotificationService.pending.value, (
      type: 'chat',
      id: 4294967296,
    ));
  });
  test(
    'an intent keeps its key across retries and changes after completion',
    () {
      final intent = CommandIntent();
      final key = intent.key('approve', {'value': 1});
      expect(intent.key('approve', {'value': 2}), isNot(key));
      expect(intent.key('approve', {'value': 1}), key);
      intent.complete();
      expect(intent.key('approve', {'value': 1}), isNot(key));
    },
  );
  test('one expired session signal and no write replay', () async {
    var expired = 0, writes = 0;
    AdminSession.current = const AdminAccess(1, 'Test', 3, {});
    AdminSession.onExpired = () {
      expired++;
    };
    await http.runWithClient(
      () async {
        await AdminSession.request('POST', '/test');
        await AdminSession.request('GET', '/test');
      },
      () => MockClient((r) async {
        if (r.method == 'POST' && r.url.path == '/test') writes++;
        return json({}, 401);
      }),
    );
    expect(expired, 1);
    expect(writes, 1);
  });
  test('chat checks ride status in the current conversation', () async {
    await http.runWithClient(
      () async {
        expect(await ApiChatService.rideStatuses(39), {4: 3});
      },
      () => MockClient((r) async {
        expect(r.url.path, '/api/chat/admin/conversations/39/rides');
        return json({
          'success': true,
          'data': {
            'items': [
              {'rideId': 4, 'status': 3},
            ],
          },
        });
      }),
    );
  });
  testWidgets(
    'message failure preserves text and success never erases the next draft',
    (tester) async {
      var reply = Completer<bool>();
      var sent = 0;
      await tester.pumpWidget(
        app(
          Scaffold(
            body: TextScreen(
              messages: const [],
              onLoadMore: () async {},
              onRefresh: () async {},
              onSendMessage: (_) {
                sent++;
                return reply.future;
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final field = find.byType(TextField),
          button = find.byTooltip('Gửi tin nhắn');
      await tester.enterText(field, 'Nội dung');
      await tester.tap(button);
      await tester.tap(button);
      reply.complete(false);
      await tester.pumpAndSettle();
      expect(sent, 1);
      expect(find.text('Nội dung'), findsOneWidget);
      reply = Completer<bool>();
      await tester.tap(button);
      await tester.enterText(field, 'Tin tiếp');
      reply.complete(true);
      await tester.pumpAndSettle();
      expect(find.text('Tin tiếp'), findsOneWidget);
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(find.text('Tin tiếp'), findsNothing);
    },
  );
  testWidgets('new messages do not move a reader away from history', (
    tester,
  ) async {
    Widget history(int n) => app(
      Scaffold(
        body: TextScreen(
          messages: [
            for (var i = 1; i <= n; i++)
              ChatMessageDto.fromJson({
                'id': i,
                'messageType': 1,
                'content': 'Tin $i',
              }),
          ],
          onLoadMore: () async {},
          onRefresh: () async {},
          onSendMessage: (_) async => true,
        ),
      ),
    );
    await tester.pumpWidget(history(40));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView), const Offset(0, 520));
    await tester.pumpAndSettle();
    await tester.pumpWidget(history(42));
    await tester.pumpAndSettle();
    expect(find.text('2 tin mới'), findsOneWidget);
    await tester.tap(find.text('2 tin mới'));
    await tester.pumpAndSettle();
    expect(find.text('Tin 42'), findsOneWidget);
    expect(find.text('2 tin mới'), findsNothing);
  });
  testWidgets(
    'draft guard allows returning to a form or explicitly discarding',
    (tester) async {
      await tester.pumpWidget(
        app(
          Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const DraftGuard(
                    dirty: true,
                    busy: false,
                    child: Scaffold(body: Text('Form')),
                  ),
                ),
              ),
              child: const Text('Open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tiếp tục soạn'));
      await tester.pumpAndSettle();
      expect(find.text('Form'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bỏ thay đổi'));
      await tester.pumpAndSettle();
      expect(find.text('Open'), findsOneWidget);
    },
  );
  testWidgets(
    'dark dashboard uses live grants, urgent route and server filters',
    (tester) async {
      AdminColors.night.value = true;
      final calls = <Uri>[];
      await http.runWithClient(
        () async {
          await tester.pumpWidget(
            app(
              const AdminWorkspaceScreen(
                access: AdminAccess(1, 'Ca trực', 1, {
                  'ViewRides',
                  'CustomerChat',
                }),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(find.text('Chat khách hàng'), findsNothing);
          expect(find.text('1 chuyến đón trong 60 phút'), findsOneWidget);
          expect(
            Theme.of(tester.element(find.text('Tổng quan').first)).brightness,
            Brightness.dark,
          );
          await tester.tap(find.text('1 chuyến đón trong 60 phút'));
          await tester.pumpAndSettle();
          expect(calls.last.queryParameters['urgent'], 'true');
          await tester.tap(find.byTooltip('Tìm và lọc'));
          await tester.pumpAndSettle();
          await tester.enterText(find.byType(TextFormField).first, 'BRQ');
          await tester.enterText(find.byType(TextFormField).last, 'Anh');
          await tester.tap(find.text('Xem kết quả'));
          await tester.pumpAndSettle();
          expect(calls.last.queryParameters, containsPair('keyword', 'BRQ'));
          expect(calls.last.queryParameters, containsPair('driver', 'Anh'));
        },
        () => MockClient((r) async {
          calls.add(r.url);
          if (r.url.path.endsWith('/workspace')) {
            return json({
              'permissions': ['ViewRides'],
              'regions': [
                {'id': 2, 'name': 'Bắc'},
              ],
              'active': 1,
              'waiting': 2,
              'urgent': 1,
              'now': '2026-12-24T09:00:00',
            });
          }
          return json({'data': [], 'hasNext': false});
        }),
      );
    },
  );
  testWidgets(
    'legacy approval with lost response reads state before allowing further action',
    (tester) async {
      var writes = 0, reads = 0;
      await http.runWithClient(
        () async {
          await tester.pumpWidget(
            app(
              Builder(
                builder: (context) => TextButton(
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) =>
                          const BrokerRideApprovalDetailScreen(brokerRideId: 9),
                    ),
                  ),
                  child: const Text('Open'),
                ),
              ),
            ),
          );
          await tester.tap(find.text('Open'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Duyệt'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Duyệt').last);
          await tester.pumpAndSettle();
          expect(reads, 2);
          expect(writes, 1);
          expect(find.text('Open'), findsOneWidget);
        },
        () => MockClient((r) async {
          if (r.method == 'POST') {
            writes++;
            throw http.ClientException('lost');
          }
          reads++;
          return json({
            'data': {'id': 9, 'code': 'BRQ9', 'status': writes == 0 ? 0 : 1},
          });
        }),
      );
    },
  );
}
