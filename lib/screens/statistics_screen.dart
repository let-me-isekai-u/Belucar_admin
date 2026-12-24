import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/statistical_model.dart';
import '../services/api_service.dart';
import '../services/admin_session.dart';
import 'admin_ui.dart';

enum _Period {
  day('Ngày', 'dd/MM/yyyy'),
  month('Tháng', 'MM/yyyy'),
  year('Năm', 'yyyy');

  const _Period(this.label, this.format);
  final String label, format;
}

class StatisticsScreen extends StatefulWidget {
  const StatisticsScreen({super.key});
  @override
  State<StatisticsScreen> createState() => _StatisticsScreenState();
}

class _StatisticsScreenState extends State<StatisticsScreen> {
  _Period _period = _Period.month;
  DateTime _date = DateTime.now();
  late Future<StatisticalModel> _request;

  @override
  void initState() {
    super.initState();
    _request = _fetch(_period, _date);
  }

  Future<StatisticalModel> _fetch(_Period period, DateTime date) async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('accessToken') ?? '';
    final response = await (switch (period) {
      _Period.day => ApiService.getStatisticalDay(
        accessToken: token,
        date: DateFormat('yyyy-MM-dd').format(date),
      ),
      _Period.month => ApiService.getStatisticalMonth(
        accessToken: token,
        month: date.month,
        year: date.year,
      ),
      _Period.year => ApiService.getStatisticalYear(
        accessToken: token,
        year: date.year,
      ),
    }).timeout(const Duration(seconds: 25));
    if (response.statusCode != 200) throw AdminApiError.response(response);
    final data =
        jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
    if (![
      'totalRide',
      'totalCanceled',
      'totalRevenue',
      'totalProfit',
      'pendingAmount',
    ].every((k) => data[k] is num)) {
      throw const AdminApiError('Báo cáo thiếu số liệu. Hãy tải lại.');
    }
    return StatisticalModel.fromJson(data);
  }

  Future<void> _reload({_Period? period, DateTime? date}) async {
    setState(() {
      _period = period ?? _period;
      _date = date ?? _date;
      _request = _fetch(_period, _date);
    });
    // FutureBuilder renders any error, including one received during pull-to-refresh.
    try {
      await _request;
    } catch (_) {}
  }

  DateTime _offset(int step) => switch (_period) {
    _Period.day => DateTime(_date.year, _date.month, _date.day + step),
    _Period.month => DateTime(_date.year, _date.month + step),
    _Period.year => DateTime(_date.year + step),
  };

  int get _lastYear => math.max(DateTime.now().year + 5, 2030);

  Future<void> _pick() async {
    if (_period == _Period.day) {
      final date = await showDatePicker(
        context: context,
        initialDate: _date,
        firstDate: DateTime(2020),
        lastDate: DateTime(_lastYear, 12, 31),
      );
      if (mounted && date != null) await _reload(date: date);
      return;
    }
    var year = _date.year;
    final picked = await showDialog<DateTime>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, update) => AlertDialog(
          scrollable: true,
          title: Text(_period == _Period.month ? 'Chọn tháng' : 'Chọn năm'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<int>(
                initialValue: year,
                decoration: const InputDecoration(labelText: 'Năm'),
                items: [
                  for (int y = _lastYear; y >= 2020; y--)
                    DropdownMenuItem(value: y, child: Text('$y')),
                ],
                onChanged: (v) {
                  if (v != null) update(() => year = v);
                },
              ),
              if (_period == _Period.month) ...[
                const SizedBox(height: 12),
                Wrap(
                  alignment: WrapAlignment.center,
                  children: [
                    for (int m = 1; m <= 12; m++)
                      TextButton(
                        style: TextButton.styleFrom(
                          minimumSize: const Size(60, 48),
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          backgroundColor:
                              year == _date.year && m == _date.month
                              ? AdminColors.mint
                              : null,
                        ),
                        onPressed: () => Navigator.pop(ctx, DateTime(year, m)),
                        child: Text('T$m'),
                      ),
                  ],
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Hủy'),
            ),
            if (_period == _Period.year)
              FilledButton(
                onPressed: () => Navigator.pop(ctx, DateTime(year)),
                child: const Text('Chọn'),
              ),
          ],
        ),
      ),
    );
    if (mounted && picked != null) await _reload(date: picked);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Thống kê doanh thu'),
      actions: [
        IconButton(
          tooltip: 'Tải lại',
          icon: const Icon(Icons.refresh_rounded),
          onPressed: _reload,
        ),
      ],
    ),
    body: AdminBody(
      child: RefreshIndicator(
        onRefresh: _reload,
        child: ListView(
          padding: const EdgeInsets.all(16),
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            SegmentedButton<_Period>(
              segments: [
                for (final p in _Period.values)
                  ButtonSegment(value: p, label: Text(p.label)),
              ],
              selected: {_period},
              showSelectedIcon: false,
              onSelectionChanged: (p) => _reload(period: p.first),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                IconButton(
                  tooltip: 'Kỳ trước',
                  onPressed: _offset(-1).year >= 2020
                      ? () => _reload(date: _offset(-1))
                      : null,
                  icon: const Icon(Icons.chevron_left),
                ),
                Expanded(
                  child: TextButton.icon(
                    onPressed: _pick,
                    icon: const Icon(Icons.calendar_month_outlined, size: 19),
                    label: Text(
                      DateFormat(_period.format).format(_date),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Kỳ sau',
                  onPressed: _offset(1).year <= _lastYear
                      ? () => _reload(date: _offset(1))
                      : null,
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
            const SizedBox(height: 12),
            FutureBuilder(
              future: _request,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const LinearProgressIndicator();
                }
                if (snapshot.hasError) {
                  return StateMessage(
                    'Không tải được báo cáo',
                    detail: snapshot.error is AdminApiError
                        ? snapshot.error.toString()
                        : 'Kiểm tra kết nối rồi thử lại.',
                    icon: Icons.error_outline,
                    action: 'Thử lại',
                    retry: _reload,
                  );
                }
                final data = snapshot.requireData;
                final maxValue = math.max(
                  data.totalRevenue.abs(),
                  data.totalProfit.abs(),
                );
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: AdminColors.surface,
                        border: Border.all(color: AdminColors.line),
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Doanh thu',
                            style: TextStyle(
                              color: AdminColors.ink,
                              fontWeight: FontWeight.w600,
                              fontSize: 16,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            money(data.totalRevenue),
                            style: TextStyle(
                              color: AdminColors.ink,
                              fontWeight: FontWeight.bold,
                              fontSize: 26,
                            ),
                          ),
                          const SizedBox(height: 14),
                          const Divider(height: 1),
                          const SizedBox(height: 14),
                          Wrap(
                            spacing: 18,
                            runSpacing: 8,
                            children: [
                              for (final (label, val) in [
                                ('Tổng đơn', data.totalRide),
                                ('Đơn hủy', data.totalCanceled),
                              ])
                                Text(
                                  '$label  $val',
                                  style: TextStyle(
                                    color: AdminColors.muted,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SectionTitle('Doanh thu và lợi nhuận'),
                    AdminPanel(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final (label, amount, tone) in [
                            ('Doanh thu', data.totalRevenue, AdminColors.blue),
                            ('Lợi nhuận', data.totalProfit, AdminColors.teal),
                          ]) ...[
                            Wrap(
                              alignment: WrapAlignment.spaceBetween,
                              spacing: 10,
                              children: [
                                Text(label),
                                Text(
                                  money(amount),
                                  style: TextStyle(
                                    color: amount < 0 ? AdminColors.red : tone,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            if (data.totalRevenue >= 0 && data.totalProfit >= 0)
                              ExcludeSemantics(
                                child: LinearProgressIndicator(
                                  value: maxValue > 0 ? amount / maxValue : 0,
                                  color: tone,
                                  backgroundColor: AdminColors.canvas,
                                  borderRadius: BorderRadius.circular(6),
                                  minHeight: 10,
                                ),
                              ),
                            const SizedBox(height: 12),
                          ],
                          const Divider(),
                          Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            spacing: 10,
                            children: [
                              const Text('Tiền chưa về'),
                              Text(
                                money(data.pendingAmount),
                                style: TextStyle(
                                  color: AdminColors.amber,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    ),
  );
}
