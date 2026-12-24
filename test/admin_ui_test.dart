import 'package:belucar_admin/models/chat/chat_message_dto.dart';
import 'package:belucar_admin/screens/chat_to_order/chat_page/text_screen.dart';
import 'dart:async';
import 'dart:convert';

import 'package:belucar_admin/models/chat/chat_conversation_dto.dart';
import 'package:belucar_admin/providers/chat/chat_conversation_list_provider.dart';
import 'package:belucar_admin/screens/admin_ui.dart';
import 'package:belucar_admin/screens/admin_workspace_screen.dart';
import 'package:belucar_admin/screens/broker_rides/broker_submission_list_screen.dart';
import 'package:belucar_admin/screens/chat_to_order/list.dart';
import 'package:belucar_admin/screens/login_screen.dart';
import 'package:belucar_admin/screens/statistics_screen.dart';
import 'package:belucar_admin/screens/status/ride_list_screen.dart';
import 'package:belucar_admin/services/admin_session.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Inbox extends ChatConversationListProvider {
  _Inbox() : super(token: 'fixture');
  @override
  List<ChatConversationDto> get conversations => [
    ChatConversationDto.fromJson({
      'customerName': 'Minh An',
      'customerPhone': '0900 000 001',
      'unreadCount': 2,
    }),
    ChatConversationDto.fromJson({
      'customerName': 'Linh',
      'customerPhone': '0900 000 002',
    }),
  ];
}

http.Response _json(Object body, [int status = 200]) =>
    http.Response.bytes(utf8.encode(jsonEncode(body)), status);
Widget _app(Widget child) => MaterialApp(theme: adminTheme(), home: child);

void main() {
  setUp(
    () => SharedPreferences.setMockInitialValues({
      'accessToken': 'fixture',
      'role': 4,
    }),
  );

  testWidgets(
    'Login validates fields and supports keyboard navigation and password visibility',
    (tester) async {
      await tester.pumpWidget(_app(const LoginScreen()));
      await tester.tap(find.byType(TextField).first);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<EditableText>(find.byType(EditableText).last)
            .focusNode
            .hasFocus,
        isTrue,
      );
      await tester.tap(find.byTooltip('Hiện mật khẩu'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(find.byType(TextField).last).obscureText,
        isFalse,
      );
      await tester.tap(find.text('Đăng nhập'));
      await tester.pumpAndSettle();
      expect(find.text('Nhập số điện thoại.'), findsOneWidget);
      expect(find.text('Nhập mật khẩu.'), findsOneWidget);
    },
  );

  testWidgets(
    'Empty grants, long name and cancelled logout keep the current session',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        _app(
          const AdminWorkspaceScreen(
            access: AdminAccess(3, 'Nhân viên vận hành miền Bắc', 1, {}),
          ),
        ),
      );
      expect(find.text('Chưa có chức năng được cấp'), findsOneWidget);
      expect(find.text('Đơn tài xế đẩy'), findsNothing);
      await tester.tap(find.byTooltip('Đăng xuất'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ở lại'));
      await tester.pumpAndSettle();
      expect(
        (await SharedPreferences.getInstance()).getString('accessToken'),
        'fixture',
      );
      expect(find.byType(AdminWorkspaceScreen), findsOneWidget);
    },
  );

  testWidgets(
    'Inbox combines unread with name or phone and restores all rows',
    (tester) async {
      await tester.pumpWidget(
        _app(
          ChangeNotifierProvider<ChatConversationListProvider>(
            create: (_) => _Inbox(),
            child: const ConversationInbox(),
          ),
        ),
      );
      await tester.tap(find.text('Chưa đọc (1)'));
      await tester.pumpAndSettle();
      expect(find.text('Linh'), findsNothing);
      await tester.enterText(find.byType(TextField), '0900000001');
      await tester.pumpAndSettle();
      expect(find.text('Minh An'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'LINH');
      await tester.pumpAndSettle();
      expect(find.text('Không tìm thấy cuộc trò chuyện'), findsOneWidget);
      await tester.tap(find.text('Xóa bộ lọc'));
      await tester.pumpAndSettle();
      expect(find.text('Linh'), findsOneWidget);
      expect(find.text('Minh An'), findsOneWidget);
    },
  );

  testWidgets(
    'Queue ignores stale results, changes API by filter and retains page on back',
    (tester) async {
      final first = Completer<http.Response>();
      final requests = <Uri>[];
      await http.runWithClient(
        () async {
          await tester.pumpWidget(
            _app(const BrokerSubmissionListScreen(canReview: false)),
          );
          await tester.pump();
          expect(find.byType(LinearProgressIndicator), findsOneWidget);
          expect(find.text('Duyệt đơn đủ thông tin'), findsNothing);
          await tester.tap(find.text('Chuyến xe'));
          await tester.pumpAndSettle();
          expect(requests.last.path, '/api/admin/mobile/broker-rides');
          expect(requests.last.queryParameters['status'], '1');
          first.complete(
            _json({
              'items': [
                {'id': 4, 'code': 'stale'},
              ],
              'totalCount': 1,
            }),
          );
          await tester.pumpAndSettle();
          expect(find.text('stale'), findsNothing);
          await tester.tap(find.text('Đang đi'));
          await tester.pumpAndSettle();
          expect(requests.last.queryParameters['status'], '3');
          await tester.tap(find.text('Đơn gửi'));
          await tester.pumpAndSettle();
          await tester.tap(find.byTooltip('Trang sau'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('BRQ-2'));
          await tester.pumpAndSettle();
          await tester.pageBack();
          await tester.pumpAndSettle();
          expect(requests.last.queryParameters['page'], '2');
          expect(find.text('Trang 2'), findsOneWidget);
        },
        () => MockClient((req) async {
          requests.add(req.url);
          if (requests.length == 1) return first.future;
          final item = {
            'id': 12,
            'status': 0,
            'code': 'BRQ-${req.url.queryParameters['page']}',
            'offerPrice': 50000,
            'creatorEarn': 3000,
          };
          if (req.url.path.endsWith('/12')) return _json(item);
          return _json({
            'items': [item],
            'totalCount': 21,
          });
        }),
      );
    },
  );

  testWidgets(
    'Ride list distinguishes retryable failure and empty result for all five routes',
    (tester) async {
      var failed = false;
      await http.runWithClient(
        () async {
          for (final stage in RideStage.values) {
            failed = false;
            await tester.pumpWidget(_app(RideListScreen(stage: stage)));
            await tester.pumpAndSettle();
            expect(find.text('Không thể tải danh sách'), findsOneWidget);
            await tester.tap(find.text('Thử lại'));
            await tester.pumpAndSettle();
            expect(
              find.text('Chưa có chuyến trong danh sách này'),
              findsOneWidget,
            );
          }
        },
        () => MockClient((req) async {
          if (!failed) {
            failed = true;
            return _json({}, 503);
          }
          return _json({'data': [], 'hasNext': false});
        }),
      );
    },
  );

  testWidgets(
    'Statistics show incomplete report as error and switch period without stale totals',
    (tester) async {
      final urls = <Uri>[];
      await http.runWithClient(
        () async {
          await tester.pumpWidget(_app(const StatisticsScreen()));
          await tester.pumpAndSettle();
          expect(find.text('Không tải được báo cáo'), findsOneWidget);
          await tester.tap(find.text('Thử lại'));
          await tester.pumpAndSettle();
          expect(find.text('Tổng đơn  15'), findsOneWidget);
          await tester.tap(find.text('Ngày'));
          await tester.pumpAndSettle();
          expect(urls.last.path, endsWith('/statistical-day'));
          await tester.tap(find.text('Năm'));
          await tester.pumpAndSettle();
          expect(urls.last.path, endsWith('/statistical-year'));
        },
        () => MockClient((req) async {
          urls.add(req.url);
          if (urls.length == 1) return _json({'totalRide': 15});
          return _json({
            'totalRide': 15,
            'totalCanceled': 1,
            'totalRevenue': 500000,
            'totalProfit': 80000,
            'pendingAmount': 120000,
          });
        }),
      );
    },
  );

  testWidgets(
    'Chat handles long ride codes and missing pickup time on compact screens',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        _app(
          Scaffold(
            body: TextScreen(
              messages: [
                ChatMessageDto.fromJson({
                  'messageType': 3,
                  'metadataJson': jsonEncode({
                    'code': 'DDX12345678901234567890',
                    'fromAddress': 'Cầu Giấy, Hà Nội',
                    'toAddress': 'Thành phố Bắc Ninh',
                    'finalPrice': 2500000,
                  }),
                }),
              ],
              onSendMessage: (_) async => true,
              onLoadMore: () async {},
              onRefresh: () async {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Chưa có giờ đón'), findsOneWidget);
      expect(find.byTooltip('Gửi tin nhắn'), findsOneWidget);
    },
  );
}
