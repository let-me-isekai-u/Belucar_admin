import 'dart:convert';

import 'package:belucar_admin/screens/broker_rides/broker_submission_detail_screen.dart';
import 'package:belucar_admin/services/admin_session.dart';
import 'package:belucar_admin/services/kyc_api_admin_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

http.Response json(Object body, [int status = 200]) =>
    http.Response.bytes(utf8.encode(jsonEncode(body)), status);

const path = '/api/admin/broker-ride-submissions/12';
const submission = {
  'id': 12,
  'status': 0,
  'code': 'BRQFIXTURE',
  'createdDriverName': 'Tài xế thử',
  'operatingRegionName': 'Vùng thử',
  'customerPhone': '0900000000',
  'note': 'Mô tả từ tài xế',
  'offerPrice': 200000,
  'creatorEarn': 15000,
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(
    () => SharedPreferences.setMockInitialValues({
      'accessToken': 'fixture-admin',
      'refreshToken': 'fixture-refresh',
    }),
  );

  test(
    'session refresh is valid for scoped admin and does not replay a decision',
    () async {
      final calls = <http.Request>[];
      await http.runWithClient(
        () async {
          final session = await AdminSession.load();
          expect(session.role, 3);
          expect(session.allows('ReviewBrokerRides'), true);
          final reply = await AdminSession.request(
            'POST',
            '$path/approve',
            body: {'type': 4},
          );
          expect(reply.statusCode, 401);
        },
        () => MockClient((request) async {
          calls.add(request);
          if (request.url.path.endsWith('/refresh-token')) {
            return json({
              'accessToken': 'renewed-admin',
              'refreshToken': 'renewed-refresh',
            });
          }
          if (request.headers['Authorization'] == 'Bearer renewed-admin' &&
              request.method == 'GET') {
            return json({
              'id': 3,
              'fullName': 'Duyệt đơn thử',
              'role': 3,
              'permissions': ['ViewBrokerRides', 'ReviewBrokerRides'],
            });
          }
          return json({'code': 'session_expired'}, 401);
        }),
      );
      expect(calls.map((r) => r.url.path), [
        '/api/admin/mobile/session',
        '/api/adminapi/refresh-token',
        '/api/admin/mobile/session',
        '$path/approve',
        '/api/adminapi/refresh-token',
      ]);
    },
  );

  test(
    'legacy approve/reject retain their contract and send a receipt key',
    () async {
      final calls = <http.Request>[];
      await http.runWithClient(
        () async {
          await KycApiAdminService.approveBrokerRide(brokerRideId: 11);
          await KycApiAdminService.rejectBrokerRide(
            brokerRideId: 12,
            reason: ' Chưa rõ ',
          );
        },
        () => MockClient((request) async {
          calls.add(request);
          return json({'success': true});
        }),
      );
      expect(calls.map((r) => r.url.path), [
        '/api/admin/broker-rides/11/approve',
        '/api/admin/broker-rides/12/reject',
      ]);
      expect(
        calls.map((r) => r.headers['Idempotency-Key']),
        everyElement(matches(r'^[0-9a-f]{32}$')),
      );
      expect(jsonDecode(calls.last.body), {'reason': 'Chưa rõ'});
    },
  );

  testWidgets(
    'new cargo approval needs valid input and preview, then reconciles a lost response',
    (tester) async {
      tester.view.physicalSize = const Size(600, 1300);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      var committed = false;
      var previews = 0;
      final approvals = <http.Request>[];
      final date = DateTime.now().toUtc().add(
        const Duration(days: 1, hours: 7),
      );
      Future<void> tap(String caption) async {
        final finder = find.text(caption);
        await tester.ensureVisible(finder);
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      Future<void> place(String key, String input, String choice) async {
        final field = find.descendant(
          of: find.byKey(ValueKey(key)),
          matching: find.byType(TextField),
        );
        await tester.ensureVisible(field);
        await tester.enterText(field, input);
        await tester.pump(const Duration(milliseconds: 400));
        await tester.pumpAndSettle();
        await tap(choice);
      }

      await http.runWithClient(
        () async {
          await tester.pumpWidget(
            const MaterialApp(
              home: BrokerSubmissionDetailScreen(id: 12, canReview: true),
            ),
          );
          await tester.pumpAndSettle();
          expect(find.text('Mô tả từ tài xế'), findsOneWidget);
          expect(
            tester
                .widget<FilledButton>(
                  find.widgetWithText(FilledButton, 'Duyệt và đăng'),
                )
                .onPressed,
            isNull,
          );
          await tap('Xem trước nhóm đăng');
          expect(previews, 0);
          await tester.enterText(
            find.widgetWithText(TextFormField, 'Tên khách'),
            'Khách thử',
          );
          await tap('Loại chuyến');
          await tap('Chở hàng');
          expect(find.text('Số người'), findsNothing);
          await tester.enterText(
            find.widgetWithText(TextFormField, 'Giờ lấy hàng (giờ Việt Nam)'),
            DateFormat('dd/MM/yyyy HH:mm').format(date),
          );
          await place('pickup-place', 'lấy hàng', 'Địa chỉ A');
          await place('dropoff-place', 'giao hàng', 'Địa chỉ B');
          await tap('Xem trước nhóm đăng');
          expect(previews, 1);
          expect(find.text('• Nhóm chung Vùng thử'), findsOneWidget);
          final note = find.widgetWithText(TextFormField, 'Ghi chú cho tài xế');
          await tester.ensureVisible(note);
          await tester.enterText(note, '  Hàng dễ vỡ.\nĐể thẳng đứng.  ');
          await tester.pumpAndSettle();
          expect(find.text('• Nhóm chung Vùng thử'), findsNothing);
          await tap('Xem trước nhóm đăng');
          expect(previews, 2);
          await tap('Duyệt và đăng');
          expect(
            find.textContaining('Ghi chú cho tài xế\nHàng dễ vỡ.'),
            findsOneWidget,
          );
          await tap('Xác nhận duyệt');
          expect(approvals, hasLength(1));
          final body = jsonDecode(approvals.single.body) as Map;
          expect(body, {
            'customerName': 'Khách thử',
            'note': 'Hàng dễ vỡ.\nĐể thẳng đứng.',
            'type': 4,
            'quantity': 1,
            'pickupTime': DateFormat("yyyy-MM-dd'T'HH:mm").format(date),
            'fromPlaceId': 'a',
            'toPlaceId': 'b',
          });
          expect(find.text('Đã duyệt'), findsOneWidget);
          expect(find.text('Duyệt và đăng'), findsNothing);
        },
        () => MockClient((request) async {
          if (request.url.path == path) {
            return json({
              ...submission,
              if (committed) ...{'status': 1, 'brokerRideId': 31},
            });
          }
          if (request.url.path.endsWith('/autocomplete')) {
            final from = request.url.queryParameters['input'] == 'lấy hàng';
            return json({
              'success': true,
              'data': [
                {
                  'placeId': from ? 'a' : 'b',
                  'display': from ? 'Địa chỉ A' : 'Địa chỉ B',
                },
              ],
            });
          }
          if (request.url.path.endsWith('/publication-preview')) {
            previews++;
            expect(request.url.queryParameters, {
              'fromPlaceId': 'a',
              'toPlaceId': 'b',
            });
            return json({
              'regionName': 'Vùng thử',
              'provinceNames': ['Tỉnh thử'],
            });
          }
          approvals.add(request);
          committed = true;
          return json({'code': 'unavailable'}, 503);
        }),
      );
    },
  );

  testWidgets(
    'view-only admin can read a pending submission without action buttons',
    (tester) async {
      await http.runWithClient(() async {
        await tester.pumpWidget(
          const MaterialApp(
            home: BrokerSubmissionDetailScreen(id: 12, canReview: false),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Đơn BRQFIXTURE'), findsOneWidget);
        expect(find.text('Duyệt và đăng'), findsNothing);
        expect(find.text('Từ chối'), findsNothing);
      }, () => MockClient((_) async => json(submission)));
    },
  );
}
