import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../models/paged_response_model.dart';
import '../../models/witdrawal_confirm_history.dart';
import '../../services/api_service.dart';
import '../../services/admin_session.dart';
import '../admin_ui.dart';
import '../paged_admin_list.dart';

class WithdrawalHistoryScreen extends StatelessWidget {
  const WithdrawalHistoryScreen({super.key});

  Future<AdminPage<WithdrawalHistoryModel>> _load(int page) async {
    final prefs = await SharedPreferences.getInstance();
    final response = await ApiService.getWithdrawalConfirmHistory(
      accessToken: prefs.getString('accessToken') ?? '',
      page: page,
      pageSize: 15,
    );
    if (response.statusCode != 200) throw AdminApiError.response(response);
    final result = PagedResponse<WithdrawalHistoryModel>.fromJson(
      jsonDecode(utf8.decode(response.bodyBytes)),
      (item) => WithdrawalHistoryModel.fromJson(item as Map<String, dynamic>),
    );
    return (items: result.data, hasNext: result.hasNext);
  }

  @override
  Widget build(BuildContext context) => PagedAdminList<WithdrawalHistoryModel>(
    title: 'Lịch sử rút tiền',
    empty: 'Chưa có lịch sử rút tiền',
    load: _load,
    compare: (a, b) => b.createdDate.compareTo(a.createdDate),
    groupBy: (item) => DateFormat('dd/MM/yyyy').format(item.createdDate),
    itemBuilder: (context, item, _) {
      final reason = item.reasonCancel?.trim() ?? '';
      final status = item.status.toLowerCase();
      final rejected =
          reason.isNotEmpty ||
          status.contains('từ chối') ||
          status.contains('reject');
      final success =
          status.contains('thành công') ||
          status.contains('hoàn thành') ||
          status.contains('approve');
      return AdminPanel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: 8,
              runSpacing: 6,
              children: [
                Text(
                  'WD-${item.withdrawalId}',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                StatusLabel(
                  item.status,
                  rejected
                      ? AdminColors.red
                      : success
                      ? AdminColors.teal
                      : AdminColors.amber,
                ),
              ],
            ),
            const SizedBox(height: 8),
            InfoLine(Icons.person_outline, item.driverName, label: 'Tài xế'),
            InfoLine(
              Icons.phone_outlined,
              item.phoneNumber,
              label: 'Số điện thoại',
            ),
            if (reason.isNotEmpty)
              InfoLine(
                Icons.info_outline,
                'Lý do từ chối · $reason',
                color: AdminColors.red,
              ),
            const Divider(),
            ValuePair(
              'Số tiền',
              money(item.amount),
              'Ngày xử lý',
              DateFormat('dd/MM/yyyy HH:mm').format(item.createdDate),
            ),
          ],
        ),
      );
    },
  );
}
