import 'dart:convert';
import 'package:flutter/material.dart';
import '../../models/broker_ride_approval_model.dart';
import '../../services/admin_session.dart';
import '../../services/kyc_api_admin_service.dart';
import '../admin_ui.dart';
import '../work_tools.dart';
import '../paged_admin_list.dart';
import 'broker_ride_approval_detail_screen.dart';

class BrokerRideApprovalListScreen extends StatefulWidget {
  const BrokerRideApprovalListScreen({super.key, this.regions = const []});
  final List<Region> regions;
  @override
  State<BrokerRideApprovalListScreen> createState() => _LegacyListState();
}

class _LegacyListState extends State<BrokerRideApprovalListScreen> {
  Map<String, String> filters = {};

  Future<AdminPage<BrokerRideApprovalModel>> _load(int page) async {
    final response = await KycApiAdminService.getPendingApprovalBrokerRides(
      page: page,
      pageSize: 15,
      filters: filters,
    );
    if (response.statusCode != 200) {
      throw AdminApiError(
        KycApiAdminService.extractErrorMessage(
          response,
          fallback: 'Không tải được đơn chờ duyệt.',
        ),
        status: response.statusCode,
      );
    }
    final data = BrokerRideApprovalPage.fromApiJson(
      jsonDecode(utf8.decode(response.bodyBytes)),
    );
    return (items: data.items, hasNext: data.hasNext);
  }

  @override
  Widget build(BuildContext context) => PagedAdminList<BrokerRideApprovalModel>(
    title: 'Đơn đủ thông tin',
    key: ObjectKey(filters),
    filter: WorkFilter(
      values: filters,
      regions: widget.regions,
      onChange: (v) => setState(() => filters = v),
    ),
    empty: 'Không còn đơn đủ thông tin chờ duyệt',
    load: _load,
    itemBuilder: (context, item, refresh) => AdminPanel(
      onTap: () async {
        final changed = await Navigator.push<bool>(
          context,
          MaterialPageRoute(
            builder: (_) =>
                BrokerRideApprovalDetailScreen(brokerRideId: item.id),
          ),
        );
        if (context.mounted && changed == true) refresh();
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 8,
            runSpacing: 5,
            children: [
              Text(
                '${item.code} #${item.id}',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              StatusLabel(
                item.status == 0 || item.statusText.isEmpty
                    ? 'Chờ duyệt'
                    : item.statusText,
                AdminColors.amber,
              ),
            ],
          ),
          const SizedBox(height: 6),
          InfoLine(
            Icons.schedule_outlined,
            displayTime(item.pickupTime?.toIso8601String() ?? ''),
            label: 'Giờ đón',
          ),
          Stops(item.fromAddress, item.toAddress),
          InfoLine(
            Icons.person_outline,
            '${item.createdDriverName} (#${item.createdDriverId})',
            label: 'Tài xế tạo',
          ),
          InfoLine(
            Icons.groups_outlined,
            item.groupName.isEmpty ? 'Nhóm #${item.groupId}' : item.groupName,
          ),
          if (item.note.trim().isNotEmpty)
            InfoLine(Icons.notes_rounded, item.note),
          const Divider(),
          ValuePair(
            'Giá chào',
            money(item.offerPrice),
            'Tiền cắt',
            money(item.creatorEarn),
          ),
        ],
      ),
    ),
  );
}
