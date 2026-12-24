import 'package:belucar_admin/screens/admin_workspace_screen.dart';
import 'package:belucar_admin/screens/login_screen.dart';
import 'package:belucar_admin/services/admin_session.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('login renders actual admin controls', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: LoginScreen()));
    expect(find.text('Belucar Admin'), findsOneWidget);
    expect(find.byType(TextField), findsNWidgets(2));
  });

  testWidgets(
    'workspace uses effective grants and keeps scoped finance on web',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: AdminWorkspaceScreen(
            access: AdminAccess(5, 'Kế toán thử', 2, {'ViewWithdrawals'}),
          ),
        ),
      );
      expect(find.text('Yêu cầu rút tiền trên web'), findsOneWidget);
      expect(find.text('Đơn tài xế đẩy'), findsNothing);
      expect(find.text('Quản trị hệ thống'), findsNothing);
      await tester.pumpWidget(
        const MaterialApp(
          home: AdminWorkspaceScreen(
            access: AdminAccess(8, 'Vận hành thử', 1, {'ViewBrokerRides'}),
          ),
        ),
      );
      expect(find.text('Đơn tài xế đẩy'), findsOneWidget);
      expect(find.text('Yêu cầu rút tiền trên web'), findsNothing);
    },
  );
}
