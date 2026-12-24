import 'dart:async';
import '../services/api_chat_service.dart';
import '../services/firebase_notification_service.dart';
import 'broker_rides/broker_ride_approval_detail_screen.dart';
import 'broker_rides/broker_ride_approval_list_screen.dart';
import 'broker_rides/broker_submission_detail_screen.dart';
import 'chat_to_order/chat_detail_screen.dart';
import 'status/ride_list_screen.dart';
import 'work_tools.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/admin_session.dart';
import '../services/api_origin.dart';
import 'broker_rides/broker_submission_list_screen.dart';
import 'chat_to_order/list.dart';
import 'home_screen.dart';
import 'admin_ui.dart';
import 'login_screen.dart';

class AdminWorkspaceScreen extends StatefulWidget {
  const AdminWorkspaceScreen({super.key, required this.access});
  final AdminAccess access;
  @override
  State<AdminWorkspaceScreen> createState() => _WorkspaceState();
}

class _WorkspaceState extends State<AdminWorkspaceScreen>
    with WidgetsBindingObserver {
  late AdminAccess access = widget.access;
  Map<String, dynamic> summary = {};
  List<Region> regions = [];
  String? error;
  String? token;
  bool loading = false;
  String tab = 'home';
  int requestId = 0;
  bool routing = false;
  bool get review => access.allows('ReviewBrokerRides');
  bool get trips =>
      access.allows('ViewRides') || access.allows('ViewBrokerRides');

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    FirebaseNotificationService.pending.addListener(_route);
    _refresh();
  }

  @override
  void didUpdateWidget(AdminWorkspaceScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.access != widget.access) {
      access = widget.access;
      summary = {};
      regions = [];
      tab = 'home';
      token = null;
      _refresh();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    FirebaseNotificationService.pending.removeListener(_route);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !loading) _refresh();
  }

  Future<void> _refresh() async {
    final id = ++requestId;
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!mounted || id != requestId) return;
      token = prefs.getString('accessToken');
      if (token == null) return;
      final result = AdminSession.requireObject(
        await AdminSession.request('GET', '/api/admin/mobile/workspace'),
      );
      if (!mounted || id != requestId) return;
      final grants = (result['permissions'] as List).cast<String>().toSet();
      final options = (result['regions'] as List)
          .map((r) => (id: r['id'] as int, name: r['name'] as String))
          .toList();
      access = AdminAccess(access.id, access.fullName, access.role, grants);
      AdminSession.updateGrants(access);
      if ((tab == 'queue' && !access.allows('ViewBrokerRides')) ||
          (tab == 'rides' && !trips) ||
          (tab == 'chat' && !access.allows('CustomerChat'))) {
        tab = 'home';
      }
      summary = result;
      regions = options;
    } catch (e) {
      if (!mounted || id != requestId) return;
      summary = {};
      error = 'Chưa cập nhật được tổng quan';
    } finally {
      if (mounted && id == requestId) {
        setState(() => loading = false);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _route();
        });
      }
    }
  }

  Future<void> open(Widget page) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => page));
    if (mounted) _refresh();
  }

  void _select(String next) {
    if (next == tab) return;
    setState(() => tab = next);
    if (next == 'home') _refresh();
  }

  Future<void> _route() async {
    final t = FirebaseNotificationService.pending.value;
    if (t == null || routing || token == null || !mounted) return;
    routing = true;
    FirebaseNotificationService.pending.value = null;
    try {
      final id = t.id;
      final canBroker = access.allows('ViewBrokerRides');
      switch (t.type) {
        case 'chat' when access.allows('CustomerChat'):
          final chats = await ApiChatService.getConversations(token!);
          final chat = chats.where((c) => c.id == id).firstOrNull;
          if (!mounted || chat == null) {
            throw const AdminApiError(
              'Hội thoại không còn trong vùng được giao.',
            );
          }
          await open(ChatDetailScreen(token: token!, conversation: chat));
        case 'submission' when canBroker:
          await open(BrokerSubmissionDetailScreen(id: id, canReview: review));
        case 'legacy' when canBroker && review:
          await open(BrokerRideApprovalDetailScreen(brokerRideId: id));
        case 'broker' when canBroker:
          await open(RideOverview(id: id));
        case 'ride' when access.allows('ViewRides'):
          await open(RideOverview(id: id, regular: true));
        case 'withdrawal' when access.allows('ViewWithdrawals'):
          await _openWeb(context, '/admin/rut-tien/$id');
        default:
          throw const AdminApiError('Bạn chưa được cấp quyền mở mục này.');
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              e is AdminApiError ? e.message : 'Không mở được thông báo.',
            ),
          ),
        );
      }
    } finally {
      routing = false;
      if (mounted && FirebaseNotificationService.pending.value != null) {
        _route();
      }
    }
  }

  Widget _summary() {
    final clock = summary['now']?.toString();
    final rows = <({String key, String title, IconData icon, VoidCallback go})>[
      if (access.allows('ViewBrokerRides'))
        (
          key: 'pending',
          title: 'Đơn chờ duyệt',
          icon: Icons.inbox_outlined,
          go: () => _select('queue'),
        ),
      if (review)
        (
          key: 'legacy',
          title: 'Đơn đủ thông tin',
          icon: Icons.task_alt,
          go: () => open(BrokerRideApprovalListScreen(regions: regions)),
        ),
      if (trips) ...[
        (
          key: 'waiting',
          title: 'Chờ tài xế',
          icon: Icons.hourglass_top,
          go: () =>
              open(RideListScreen(stage: RideStage.pending, regions: regions)),
        ),
        (
          key: 'active',
          title: 'Đang di chuyển',
          icon: Icons.directions_car_outlined,
          go: () => open(
            RideListScreen(stage: RideStage.processing, regions: regions),
          ),
        ),
      ],
      if (access.allows('CustomerChat'))
        (
          key: 'unread',
          title: 'Chat chưa đọc',
          icon: Icons.mark_chat_unread_outlined,
          go: () => open(MessageListScreen(token: token!, unread: true)),
        ),
      if (access.allows('ViewWithdrawals'))
        (
          key: 'withdrawals',
          title: 'Rút tiền · Web',
          icon: Icons.wallet_outlined,
          go: () => _openWeb(context, '/admin/rut-tien'),
        ),
    ]..removeWhere((r) => summary[r.key] is! int);
    if (error != null) {
      return TextButton.icon(
        onPressed: _refresh,
        icon: const Icon(Icons.refresh),
        label: Text('$error · Thử lại'),
      );
    }
    if (rows.isEmpty) {
      return loading
          ? const LinearProgressIndicator()
          : const SizedBox.shrink();
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: Text(
                'Tổng quan',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            if (clock != null && clock.length >= 16)
              Text(
                'Lúc ${clock.substring(11, 16)} · VN',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            IconButton(
              tooltip: 'Cập nhật',
              onPressed: loading ? null : _refresh,
              icon: const Icon(Icons.refresh, size: 20),
            ),
          ],
        ),
        if (loading) const LinearProgressIndicator(),
        if (trips && (summary['urgent'] ?? 0) > 0)
          Card(
            child: ListTile(
              onTap: () => open(RideListScreen(urgent: true, regions: regions)),
              leading: Icon(Icons.alarm, color: AdminColors.red),
              title: Text(
                "${summary['urgent']} chuyến đón trong 60 phút",
                style: TextStyle(
                  color: AdminColors.red,
                  fontWeight: FontWeight.w700,
                ),
              ),
              subtitle: const Text('Chưa có tài xế'),
              trailing: const Icon(Icons.chevron_right),
            ),
          ),
        const SizedBox(height: 8),
        LayoutBuilder(
          builder: (ctx, box) {
            final columns =
                rows.length == 1 ||
                    box.maxWidth < MediaQuery.textScalerOf(ctx).scale(300)
                ? 1
                : box.maxWidth > 500
                ? 3
                : 2;
            return Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final row in rows)
                  SizedBox(
                    width: (box.maxWidth - 10 * (columns - 1)) / columns,
                    child: AdminPanel(
                      onTap: row.go,
                      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(row.icon, size: 21, color: AdminColors.teal),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  '${summary[row.key]}',
                                  style: Theme.of(ctx).textTheme.titleLarge,
                                ),
                              ),
                              Icon(
                                Icons.chevron_right,
                                size: 18,
                                color: AdminColors.muted,
                              ),
                            ],
                          ),
                          const SizedBox(height: 5),
                          Text(
                            row.title,
                            style: Theme.of(ctx).textTheme.bodyMedium,
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }

  Future<void> _openWeb(BuildContext context, String path) async {
    try {
      if (await launchUrl(
        Uri.parse('$adminWebOrigin$path'),
        mode: LaunchMode.externalApplication,
      )) {
        return;
      }
    } on Exception {
      // Some launchers throw instead of returning false.
    }
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Không mở được trình duyệt.')),
      );
    }
  }

  Future<void> _logout(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Đăng xuất khỏi ứng dụng?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Ở lại'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Đăng xuất'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    await AdminSession.clear();
    if (!context.mounted) return;
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (_) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final destinations = [
      ('home', 'Tổng quan', Icons.dashboard_outlined),
      if (access.allows('ViewBrokerRides'))
        ('queue', 'Đơn gửi', Icons.inbox_outlined),
      if (trips) ('rides', 'Chuyến', Icons.directions_car_outlined),
      if (access.allows('CustomerChat')) ('chat', 'Chat', Icons.forum_outlined),
    ];
    return PopScope(
      canPop: tab == 'home',
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _select('home');
      },
      child: Scaffold(
        body: switch (tab) {
          'queue' => BrokerSubmissionListScreen(
            canReview: review,
            regions: regions,
          ),
          'rides' => RideListScreen(regions: regions),
          'chat' when token != null => MessageListScreen(token: token!),
          _ => _home(context),
        },
        bottomNavigationBar: destinations.length < 2
            ? null
            : DecoratedBox(
                decoration: BoxDecoration(
                  border: Border(top: BorderSide(color: AdminColors.line)),
                ),
                child: Padding(
                  padding: const EdgeInsets.only(top: 1),
                  child: NavigationBar(
                    height: 68,
                    selectedIndex: destinations.indexWhere((d) => d.$1 == tab),
                    onDestinationSelected: (i) => _select(destinations[i].$1),
                    destinations: [
                      for (final d in destinations)
                        NavigationDestination(icon: Icon(d.$3), label: d.$2),
                    ],
                  ),
                ),
              ),
      ),
    );
  }

  Widget _home(BuildContext context) {
    final role = switch (access.role) {
      1 => 'Vận hành',
      2 => 'Kế toán',
      3 => 'Duyệt đơn môi giới',
      4 => 'Super admin',
      _ => 'Quản trị viên',
    };
    final jobs = [
      if (access.allows('ViewBrokerRides'))
        MenuEntryTile(
          'Đơn tài xế đẩy',
          Icons.fact_check_outlined,
          () => _select('queue'),
          caption: review
              ? 'Duyệt đơn và theo dõi chuyến'
              : 'Xem đơn và theo dõi chuyến',
        ),
      if (trips)
        MenuEntryTile(
          'Tra cứu chuyến',
          Icons.manage_search,
          () => _select('rides'),
          caption: 'Mã chuyến, khách hàng hoặc tài xế',
        ),
      if (access.allows('CustomerChat'))
        MenuEntryTile(
          'Chat khách hàng',
          Icons.forum_outlined,
          () => _select('chat'),
          caption: access.allows('ReplyCustomerChat')
              ? 'Xem và trả lời tin nhắn'
              : 'Xem hội thoại',
          color: AdminColors.blue,
        ),
      if (access.role == 4)
        MenuEntryTile(
          'Quản trị hệ thống',
          Icons.space_dashboard_outlined,
          () => open(
            HomeScreen(
              onChat: access.allows('CustomerChat')
                  ? (_) => open(MessageListScreen(token: token ?? ''))
                  : null,
            ),
          ),
          caption: 'Chuyến xe, doanh thu và rút tiền',
          color: AdminColors.amber,
        ),
    ];
    return Scaffold(
      appBar: AppBar(
        leading: const Center(child: AdminLogo(size: 35)),
        titleSpacing: 4,
        title: const Text('Belucar Admin'),
        actions: [
          IconButton(
            tooltip: AdminColors.night.value
                ? 'Giao diện sáng'
                : 'Giao diện tối',
            onPressed: () async {
              final dark = !AdminColors.night.value;
              AdminColors.night.value = dark;
              (await SharedPreferences.getInstance()).setBool('night', dark);
            },
            icon: Icon(
              AdminColors.night.value
                  ? Icons.light_mode_outlined
                  : Icons.dark_mode_outlined,
            ),
          ),
          IconButton(
            tooltip: 'Đăng xuất',
            onPressed: () => _logout(context),
            icon: const Icon(Icons.logout_rounded),
          ),
          const SizedBox(width: 6),
        ],
      ),
      body: SafeArea(
        top: false,
        child: RefreshIndicator(
          onRefresh: _refresh,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            child: Column(
              children: [
                Container(
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: AdminColors.surface,
                    border: Border(bottom: BorderSide(color: AdminColors.line)),
                  ),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 680),
                      child: CustomPaint(
                        painter: const _RoutePainter(),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(20, 12, 92, 18),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Xin chào,',
                                style: TextStyle(color: AdminColors.muted),
                              ),
                              Text(
                                access.fullName.trim().isEmpty
                                    ? 'Quản trị viên'
                                    : access.fullName.trim(),
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 24,
                                  color: AdminColors.ink,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  Icon(
                                    Icons.verified_user_outlined,
                                    size: 16,
                                    color: AdminColors.teal,
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      role,
                                      style: TextStyle(
                                        color: AdminColors.teal,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 680),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _summary(),
                        if (jobs.isNotEmpty) ...[
                          const SectionTitle('Công việc'),
                          MenuGroup(jobs),
                        ] else if (!access.allows('ViewWithdrawals'))
                          const StateMessage(
                            'Chưa có chức năng được cấp',
                            detail:
                                'Liên hệ quản trị viên để kiểm tra quyền tài khoản.',
                            icon: Icons.lock_outline,
                          ),
                        const SectionTitle('Trên trình duyệt'),
                        MenuGroup([
                          if (access.allows('ViewWithdrawals'))
                            MenuEntryTile(
                              'Yêu cầu rút tiền trên web',
                              Icons.account_balance_wallet_outlined,
                              () => _openWeb(context, '/admin/rut-tien'),
                              external: true,
                            ),
                          MenuEntryTile(
                            'Mở trang quản trị web',
                            Icons.language_rounded,
                            () => _openWeb(context, '/admin'),
                            external: true,
                          ),
                        ]),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(4, 10, 4, 0),
                          child: Text(
                            'Trang web yêu cầu đăng nhập riêng.',
                            style: TextStyle(
                              fontSize: 13,
                              color: AdminColors.muted,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// A route with two stops, confined to the empty edge of the account header.
class _RoutePainter extends CustomPainter {
  const _RoutePainter();
  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset(size.width - 92, 0) & Size(92, size.height));
    canvas.translate(size.width - 92, size.height / 2);
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = const Color(0x33799791);
    for (var i = -2; i < 4; i++) {
      canvas.drawLine(Offset(0, i * 29.0 + 22), Offset(92, i * 29.0 - 23), pen);
      canvas.drawLine(Offset(i * 36.0, -62), Offset(i * 36.0 + 52, 62), pen);
    }
    const start = Offset(14, 35), end = Offset(58, -40);
    pen
      ..strokeWidth = 3
      ..color = const Color(0xff49AD95);
    canvas.drawPath(
      Path()
        ..moveTo(14, 35)
        ..lineTo(57, 14)
        ..cubicTo(84, 1, 54, -14, 38, -7)
        ..cubicTo(17, 1, 17, -21, 34, -28)
        ..lineTo(58, -40),
      pen,
    );
    for (final p in [start, end]) {
      canvas.drawCircle(p, 7, Paint()..color = AdminColors.gold);
      canvas.drawCircle(p, 3, Paint()..color = AdminColors.teal);
    }
  }

  @override
  bool shouldRepaint(_RoutePainter oldDelegate) => false;
}
