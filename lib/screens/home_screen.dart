import 'package:flutter/material.dart';

import 'admin_ui.dart';

import 'accountant/withdrawal_history_screen.dart';
import 'statistics_screen.dart';
import 'status/ride_list_screen.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, this.onChat});
  final ValueChanged<BuildContext>? onChat;
  @override
  Widget build(BuildContext context) {
    void open(Widget page) =>
        Navigator.push(context, MaterialPageRoute(builder: (_) => page));
    return Scaffold(
      appBar: AppBar(title: const Text('Quản trị hệ thống')),
      body: AdminBody(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          children: [
            const SectionTitle('Điều phối chuyến xe'),
            MenuGroup([
              for (final stage in RideStage.values)
                MenuEntryTile(
                  stage.title,
                  stage.icon,
                  () => open(RideListScreen(stage: stage)),
                  color: stage.color,
                ),
              if (onChat != null)
                MenuEntryTile(
                  'Tin nhắn đặt đơn',
                  Icons.forum_outlined,
                  () => onChat!(context),
                  color: AdminColors.blue,
                ),
            ]),
            const SectionTitle('Báo cáo và tài chính'),
            MenuGroup([
              MenuEntryTile(
                'Thống kê doanh thu',
                Icons.insights_rounded,
                () => open(const StatisticsScreen()),
              ),
              MenuEntryTile(
                'Lịch sử rút tiền',
                Icons.account_balance_wallet_outlined,
                () => open(const WithdrawalHistoryScreen()),
                color: AdminColors.blue,
              ),
            ]),
          ],
        ),
      ),
    );
  }
}
