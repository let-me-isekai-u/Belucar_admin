import 'package:flutter/material.dart';
import '../../services/admin_session.dart';
import '../admin_ui.dart';
import '../paged_admin_list.dart';
import '../work_tools.dart';
import '../broker_rides/broker_submission_list_screen.dart';

enum RideStage {
  pending('Chờ tài xế', Icons.hourglass_top_rounded),
  accepted('Đã có tài xế', Icons.assignment_ind_outlined),
  processing('Đang di chuyển', Icons.directions_car_outlined),
  completed('Đã hoàn thành', Icons.check_circle_outline),
  canceled('Đã hủy', Icons.cancel_outlined);

  const RideStage(this.title, this.icon);
  final String title;
  final IconData icon;
  Color get color => switch (this) {
    RideStage.pending => AdminColors.amber,
    RideStage.canceled => AdminColors.red,
    RideStage.accepted => AdminColors.blue,
    _ => AdminColors.teal,
  };
}

class RideListScreen extends StatefulWidget {
  const RideListScreen({
    super.key,
    this.stage,
    this.urgent = false,
    this.regions = const [],
  });
  final RideStage? stage;
  final bool urgent;
  final List<Region> regions;
  @override
  State<RideListScreen> createState() => _RideListState();
}

class _RideListState extends State<RideListScreen> {
  Map<String, String> filters = {};
  DateTime? now;
  Future<AdminPage<Map<String, dynamic>>> _load(int page) async {
    final json = AdminSession.requireObject(
      await AdminSession.request(
        'GET',
        '/api/admin/mobile/trips',
        query: {
          ...filters,
          if (widget.stage != null) 'status': '${widget.stage!.index + 1}',
          if (widget.urgent) 'urgent': 'true',
          'page': '$page',
          'pageSize': '15',
        },
      ),
    );
    now = DateTime.tryParse(json['now'] ?? '');
    return (
      items: (json['data'] as List).cast<Map<String, dynamic>>(),
      hasNext: json['hasNext'] == true,
    );
  }

  @override
  Widget build(BuildContext context) => PagedAdminList<Map<String, dynamic>>(
    key: ValueKey((filters, widget.stage, widget.urgent)),
    title: widget.urgent
        ? 'Đón trong 60 phút'
        : widget.stage?.title ?? 'Tra cứu chuyến',
    empty: filters.isEmpty
        ? 'Chưa có chuyến trong danh sách này'
        : 'Không có chuyến phù hợp. Hãy thử bỏ bớt bộ lọc.',
    filter: WorkFilter(
      values: filters,
      regions: widget.regions,
      status: widget.stage == null && !widget.urgent,
      onChange: (v) => setState(() => filters = v),
    ),
    load: _load,
    itemBuilder: (context, ride, refresh) {
      final status = ride['status'] as int;
      final stage = status >= 1 && status <= 5
          ? RideStage.values[status - 1]
          : null;
      final pickup = DateTime.tryParse(ride['pickupTime'] ?? '');
      final soon =
          status == 1 &&
          pickup != null &&
          now != null &&
          pickup.isAfter(now!) &&
          pickup.difference(now!) <= const Duration(hours: 1);
      final regular = ride['rideSource'] == 1;
      return AdminPanel(
        onTap: () async {
          await Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => RideOverview(id: ride['id'], regular: regular),
            ),
          );
          if (context.mounted) refresh();
        },
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  ride['code'] ?? '',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                StatusLabel(
                  stage?.title ?? (status == 0 ? 'Chờ duyệt' : 'Đã từ chối'),
                  stage?.color ?? AdminColors.muted,
                ),
              ],
            ),
            InfoLine(
              regular
                  ? Icons.directions_car_outlined
                  : Icons.handshake_outlined,
              regular ? 'Chuyến hệ thống' : 'Chuyến môi giới',
            ),
            if (soon)
              InfoLine(
                Icons.alarm,
                'Sắp đến giờ đón · chưa có tài xế',
                color: AdminColors.red,
              ),
            const SizedBox(height: 8),
            Stops(ride['fromAddress'] ?? '', ride['toAddress'] ?? ''),
            const Divider(),
            ValuePair(
              'Giá cước',
              money(ride['price']),
              'Giờ đón',
              displayTime(ride['pickupTime'] ?? ''),
            ),
          ],
        ),
      );
    },
  );
}
