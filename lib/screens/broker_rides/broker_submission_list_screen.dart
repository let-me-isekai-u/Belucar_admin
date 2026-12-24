import 'package:flutter/material.dart';

import '../../services/broker_submission_api.dart';
import '../../services/admin_session.dart';
import '../admin_ui.dart';
import 'package:provider/provider.dart';
import '../../providers/role1/ride_detail_role1_provider.dart';
import '../role1/ride_detail_view.dart';
import '../work_tools.dart';
import 'broker_ride_approval_list_screen.dart';
import 'broker_submission_detail_screen.dart';

class BrokerSubmissionListScreen extends StatefulWidget {
  const BrokerSubmissionListScreen({
    super.key,
    required this.canReview,
    this.regions = const [],
  });
  final List<Region> regions;
  final bool canReview;

  @override
  State<BrokerSubmissionListScreen> createState() =>
      _BrokerSubmissionListScreenState();
}

class _BrokerSubmissionListScreenState
    extends State<BrokerSubmissionListScreen> {
  Map<String, String> _query = {};
  List<({String label, int status, bool submissions, Color color})>
  get _filters => [
    (
      label: 'Chờ duyệt',
      status: 0,
      submissions: true,
      color: AdminColors.amber,
    ),
    (label: 'Đã duyệt', status: 1, submissions: true, color: AdminColors.teal),
    (label: 'Đã từ chối', status: 6, submissions: true, color: AdminColors.red),
    (
      label: 'Chờ tài xế',
      status: 1,
      submissions: false,
      color: AdminColors.amber,
    ),
    (label: 'Đã nhận', status: 2, submissions: false, color: AdminColors.blue),
    (label: 'Đang đi', status: 3, submissions: false, color: AdminColors.teal),
  ];
  int _index = 0;
  int _page = 1;
  int _requestId = 0;
  bool _busy = false;
  bool _next = false;
  String? _error;
  List<Map<String, dynamic>> _items = [];
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load({int? filterIndex, int? page}) async {
    final id = ++_requestId;
    final reset = filterIndex != null || page != null;
    setState(() {
      _busy = true;
      _error = null;
      if (filterIndex != null) _index = filterIndex;
      if (reset) {
        _page = page ?? 1;
        _items = [];
        _next = false;
        if (_scroll.hasClients) _scroll.jumpTo(0);
      }
    });
    final filter = _filters[_index];
    try {
      final result = await BrokerSubmissionApi.list(
        status: filter.status,
        filters: _query,
        page: _page,
        submissions: filter.submissions,
      );
      if (!mounted || id != _requestId) return;
      if (result.items.isEmpty && _page > 1) {
        await _load(page: _page - 1);
        return;
      }
      setState(() {
        _items = result.items;
        _next = result.hasNext;
      });
    } catch (e) {
      if (!mounted || id != _requestId) return;
      setState(() {
        _items = [];
        _next = false;
        _error = e is AdminApiError
            ? e.message
            : 'Không đọc được dữ liệu. Vui lòng thử lại.';
      });
    } finally {
      if (mounted && id == _requestId) setState(() => _busy = false);
    }
  }

  Future<void> _open(int id) async {
    final submission = _filters[_index].submissions;
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => submission
            ? BrokerSubmissionDetailScreen(id: id, canReview: widget.canReview)
            : RideOverview(id: id),
      ),
    );
    if (!mounted) return;
    await _load();
    if (!mounted || changed != true || _index != 0 || !widget.canReview) return;
    final next = _items.where((r) => r['id'] != id).firstOrNull?['id'];
    if (next is int) {
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(
            content: const Text('Đã xử lý đơn'),
            action: SnackBarAction(
              label: 'Duyệt đơn tiếp theo',
              onPressed: () {
                if (mounted &&
                    _index == 0 &&
                    _items.any((r) => r['id'] == next)) {
                  _open(next);
                }
              },
            ),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final filter = _filters[_index];
    final start = filter.submissions ? 0 : 3;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Đơn tài xế đẩy'),
        actions: [
          WorkFilter(
            values: _query,
            regions: widget.regions,
            submissions: filter.submissions,
            onChange: (v) {
              _query = v;
              _load(page: 1);
            },
          ),
          IconButton(
            tooltip: 'Tải lại',
            onPressed: _busy ? null : _load,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: AdminBody(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 2),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SegmentedButton<bool>(
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(value: true, label: Text('Đơn gửi')),
                      ButtonSegment(value: false, label: Text('Chuyến xe')),
                    ],
                    selected: {filter.submissions},
                    onSelectionChanged: (value) =>
                        _load(filterIndex: value.first ? 0 : 3),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      for (var i = start; i < start + 3; i++)
                        Expanded(
                          child: TextButton(
                            style: TextButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 2,
                              ),
                              minimumSize: const Size(0, 48),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                              backgroundColor: _index == i
                                  ? AdminColors.forest
                                  : null,
                              foregroundColor: _index == i
                                  ? Colors.white
                                  : AdminColors.muted,
                            ),
                            onPressed: () {
                              if (i != _index) _load(filterIndex: i);
                            },
                            child: Semantics(
                              selected: _index == i,
                              child: Text(
                                _filters[i].label,
                                textAlign: TextAlign.center,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            SizedBox(
              height: 3,
              child: _busy ? const LinearProgressIndicator() : null,
            ),
            Expanded(
              child: RefreshIndicator(
                onRefresh: _load,
                child: ListView.builder(
                  controller: _scroll,
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(14, 4, 14, 16),
                  itemCount: _items.length + 1,
                  itemBuilder: (context, i) {
                    if (i == 0) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (widget.canReview && _index == 0)
                            TextButton.icon(
                              onPressed: () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => BrokerRideApprovalListScreen(
                                    regions: widget.regions,
                                  ),
                                ),
                              ),
                              icon: const Icon(
                                Icons.assignment_turned_in_outlined,
                                size: 19,
                              ),
                              label: const Text('Duyệt đơn đủ thông tin'),
                            ),
                          if (!widget.canReview && _index == 0)
                            const InfoLine(
                              Icons.visibility_outlined,
                              'Bạn chỉ có quyền xem đơn.',
                            ),
                          if (_busy && _items.isEmpty) const LoadingRows(),
                          if (_error != null)
                            StateMessage(
                              'Không tải được danh sách',
                              detail: _error,
                              icon: Icons.error_outline,
                              retry: _load,
                              action: 'Thử lại',
                            )
                          else if (!_busy && _items.isEmpty)
                            StateMessage(
                              'Chưa có ${filter.submissions ? 'đơn' : 'chuyến'} trong mục này',
                              retry: _load,
                            ),
                        ],
                      );
                    }
                    final data = _items[i - 1];
                    final id = data['id'];
                    String field(String key) =>
                        data[key]?.toString().trim() ?? '';
                    final driver = [
                      field('createdDriverName'),
                      field('operatingRegionName'),
                    ].where((v) => v.isNotEmpty).join(' · ');
                    return Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: AdminPanel(
                        onTap: id is int && !_busy ? () => _open(id) : null,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    field('code').isEmpty
                                        ? 'Chưa có mã'
                                        : field('code'),
                                    style: Theme.of(
                                      context,
                                    ).textTheme.titleMedium,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Flexible(
                                  child: Align(
                                    alignment: Alignment.centerRight,
                                    child: StatusLabel(
                                      filter.label,
                                      filter.color,
                                    ),
                                  ),
                                ),
                                Icon(
                                  Icons.chevron_right_rounded,
                                  color: AdminColors.muted,
                                  size: 20,
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            if (filter.submissions) ...[
                              InfoLine(
                                Icons.person_outline,
                                driver.isEmpty
                                    ? 'Chưa có thông tin tài xế'
                                    : driver,
                              ),
                              if (field('createdDate').isNotEmpty)
                                InfoLine(
                                  Icons.schedule_outlined,
                                  displayTime(field('createdDate')),
                                  label: 'Giờ gửi',
                                ),
                              if (field('note').isNotEmpty)
                                Text(
                                  field('note'),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                            ] else ...[
                              Stops(
                                field('fromDistrictName'),
                                field('toDistrictName'),
                              ),
                              InfoLine(
                                Icons.schedule_outlined,
                                displayTime(field('pickupTime')),
                                label: 'Giờ đón',
                              ),
                            ],
                            if (data['finnalPrice'] is num)
                              ValuePair(
                                'Giá cước',
                                money(data['finnalPrice']),
                                'Số lượng',
                                field('quantity'),
                              ),
                            if (data['offerPrice'] is num &&
                                data['creatorEarn'] is num) ...[
                              const Divider(),
                              ValuePair(
                                'Giá chào',
                                money(data['offerPrice']),
                                'Tiền cắt',
                                money(data['creatorEarn']),
                              ),
                            ],
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
            if (_page > 1 || _next)
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconButton(
                    tooltip: 'Trang trước',
                    onPressed: _page > 1 && !_busy
                        ? () => _load(page: _page - 1)
                        : null,
                    icon: const Icon(Icons.chevron_left),
                  ),
                  Text('Trang $_page'),
                  IconButton(
                    tooltip: 'Trang sau',
                    onPressed: _next && !_busy
                        ? () => _load(page: _page + 1)
                        : null,
                    icon: const Icon(Icons.chevron_right),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class RideOverview extends StatefulWidget {
  const RideOverview({super.key, required this.id, this.regular = false});
  final bool regular;
  final int id;

  @override
  State<RideOverview> createState() => RideOverviewState();
}

class RideOverviewState extends State<RideOverview> {
  late Future<Map<String, dynamic>> _request;

  @override
  void initState() {
    super.initState();
    _request = BrokerSubmissionApi.ride(widget.id, regular: widget.regular);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Chi tiết chuyến'),
      actions: [
        IconButton(
          tooltip: 'Tải lại',
          onPressed: () => setState(() {
            _request = BrokerSubmissionApi.ride(
              widget.id,
              regular: widget.regular,
            );
          }),
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),

    body: AdminBody(
      child: FutureBuilder(
        future: _request,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return SingleChildScrollView(
              child: StateMessage(
                'Không tải được chuyến',
                detail: snapshot.error is AdminApiError
                    ? snapshot.error.toString()
                    : null,
                retry: () => setState(() {
                  _request = BrokerSubmissionApi.ride(
                    widget.id,
                    regular: widget.regular,
                  );
                }),
                action: 'Thử lại',
              ),
            );
          }
          final data = snapshot.requireData;
          String field(String key) => data[key]?.toString() ?? '';
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              AdminPanel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      "Đơn ${field('code')}",
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    InfoLine(
                      Icons.schedule_outlined,
                      "${displayTime(field('pickupTime'))} (giờ Việt Nam)",
                    ),
                    const Divider(),
                    SelectionArea(
                      child: Stops(field('fromAddress'), field('toAddress')),
                    ),
                    if (data['finnalPrice'] is num)
                      ValuePair(
                        'Giá cước',
                        money(data['finnalPrice']),
                        'Số lượng',
                        field('quantity'),
                      ),
                    if (data['offerPrice'] is num &&
                        data['creatorEarn'] is num) ...[
                      const Divider(),
                      ValuePair(
                        'Giá chào',
                        money(data['offerPrice']),
                        'Tiền cắt',
                        money(data['creatorEarn']),
                      ),
                    ],
                  ],
                ),
              ),
              if (AdminSession.current?.role == 4)
                TextButton.icon(
                  icon: const Icon(Icons.receipt_long_outlined),
                  label: const Text('Xem đầy đủ thông tin và thanh toán'),
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => ChangeNotifierProvider(
                        create: (_) => RideDetailRole1Provider(),
                        child: RideDetailView(
                          accessToken: '',
                          rideId: widget.id,
                          rideSource: widget.regular ? 1 : 2,
                        ),
                      ),
                    ),
                  ),
                ),
              const SectionTitle('Thông tin chuyến'),
              Card(
                child: Column(
                  children: [
                    for (final (label, key) in [
                      ('Khách', 'customerName'),
                      ('SĐT khách', 'customerPhone'),
                      ('Vùng', 'operatingRegionName'),
                      ('Tài xế', 'driverName'),
                      ('SĐT tài xế', 'driverPhone'),
                      ('Tài xế gửi', 'createdDriverName'),
                      ('SĐT tài xế gửi', 'createdDriverPhone'),
                      ('SĐT tài xế nhận', 'acceptedDriverPhone'),
                      ('Tài xế nhận', 'acceptedDriverName'),
                      ('Ghi chú', 'note'),
                    ])
                      if (field(key).isNotEmpty)
                        ListTile(
                          title: Text(
                            label,
                            style: TextStyle(
                              fontSize: 13,
                              color: AdminColors.muted,
                            ),
                          ),
                          trailing: key.endsWith("Phone")
                              ? PhoneActions(field(key))
                              : null,
                          subtitle: SelectableText(
                            field(key),
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    ),
  );
}
