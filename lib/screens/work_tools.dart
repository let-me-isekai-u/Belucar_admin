import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import 'admin_ui.dart';

Future<bool> confirmDiscard(BuildContext context) async =>
    await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Bỏ phần đang soạn?'),
        content: const Text('Nội dung chưa lưu sẽ mất khi rời màn hình này.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Tiếp tục soạn'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Bỏ thay đổi'),
          ),
        ],
      ),
    ) ??
    false;

class DraftGuard extends StatelessWidget {
  const DraftGuard({
    super.key,
    required this.dirty,
    required this.busy,
    required this.child,
  });
  final bool busy, dirty;
  final Widget child;
  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !dirty && !busy,
    onPopInvokedWithResult: (didPop, _) async {
      if (didPop || busy) return;
      if (await confirmDiscard(context) && context.mounted) {
        Navigator.pop(context);
      }
    },
    child: child,
  );
}

class PhoneActions extends StatelessWidget {
  const PhoneActions(this.number, {super.key});
  final String number;
  @override
  Widget build(BuildContext context) {
    final digits = number.replaceAll(RegExp(r'[\s().-]'), '');
    if (!RegExp(r'^\+?\d{7,15}$').hasMatch(digits)) {
      return const SizedBox.shrink();
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: 'Gọi $number',
          icon: const Icon(Icons.call_outlined),
          onPressed: () async {
            try {
              if (await launchUrl(Uri(scheme: 'tel', path: digits))) return;
            } on Exception {
              /* No dialer */
            }
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Không mở được ứng dụng gọi điện.'),
                ),
              );
            }
          },
        ),
        IconButton(
          tooltip: 'Sao chép $number',
          icon: const Icon(Icons.copy_outlined, size: 20),
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: digits));
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Đã sao chép số điện thoại.')),
              );
            }
          },
        ),
      ],
    );
  }
}

class LoadingRows extends StatelessWidget {
  const LoadingRows({super.key});
  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Đang tải danh sách',
    liveRegion: true,
    child: Column(
      children: List.generate(
        3,
        (_) => Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: AdminPanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final width in [0.38, 0.88, 0.68])
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 7),
                    child: FractionallySizedBox(
                      widthFactor: width,
                      child: Container(
                        height: 12,
                        decoration: BoxDecoration(
                          color: Theme.of(
                            context,
                          ).colorScheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

typedef Region = ({int id, String name});

class WorkFilter extends StatelessWidget {
  const WorkFilter({
    super.key,
    required this.values,
    required this.onChange,
    this.regions = const [],
    this.submissions = false,
    this.status = false,
  });
  final Map<String, String> values;
  final ValueChanged<Map<String, String>> onChange;
  final List<Region> regions;
  final bool submissions, status;

  @override
  Widget build(BuildContext context) => Badge.count(
    count: values.length,
    isLabelVisible: values.isNotEmpty,
    child: IconButton(
      tooltip: 'Tìm và lọc',
      icon: const Icon(Icons.manage_search_rounded),
      onPressed: () async {
        final result = await showModalBottomSheet<Map<String, String>>(
          context: context,
          isScrollControlled: true,
          useSafeArea: true,
          builder: (_) => _FilterForm(this),
        );
        if (result != null && context.mounted) onChange(result);
      },
    ),
  );
}

class _FilterForm extends StatefulWidget {
  const _FilterForm(this.filter);
  final WorkFilter filter;
  @override
  State<_FilterForm> createState() => _FilterFormState();
}

class _FilterFormState extends State<_FilterForm> {
  late final draft = Map.of(widget.filter.values);
  void apply() =>
      Navigator.pop(context, draft..removeWhere((k, v) => v.isEmpty));
  @override
  Widget build(BuildContext context) {
    final day = DateTime.tryParse(draft['day'] ?? '');
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        20,
        20,
        20,
        20 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Tìm và lọc',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context, <String, String>{}),
                child: const Text('Xóa bộ lọc'),
              ),
            ],
          ),
          for (final (key, label) in [
            (
              'keyword',
              widget.filter.submissions
                  ? 'Mã đơn hoặc SĐT khách'
                  : 'Mã chuyến, tên hoặc SĐT khách',
            ),
            ('driver', 'Tên hoặc SĐT tài xế'),
          ])
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: TextFormField(
                initialValue: draft[key],
                maxLength: 100,
                decoration: InputDecoration(labelText: label, counterText: ''),
                onChanged: (v) => draft[key] = v.trim(),
                onFieldSubmitted: (_) => apply(),
                textInputAction: TextInputAction.search,
              ),
            ),
          if (widget.filter.status)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: DropdownButtonFormField<String>(
                initialValue: draft['status'] ?? '',
                decoration: const InputDecoration(labelText: 'Trạng thái'),
                items: [
                  for (final entry in const {
                    '': 'Tất cả',
                    '1': 'Chờ tài xế',
                    '2': 'Đã có tài xế',
                    '3': 'Đang di chuyển',
                    '4': 'Đã hoàn thành',
                    '5': 'Đã hủy',
                  }.entries)
                    DropdownMenuItem(
                      value: entry.key,
                      child: Text(entry.value),
                    ),
                ],
                onChanged: (v) => draft['status'] = v ?? '',
              ),
            ),
          if (widget.filter.regions.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: draft['regionId'] ?? '',
                decoration: const InputDecoration(labelText: 'Vùng hoạt động'),
                items: [
                  const DropdownMenuItem(
                    value: '',
                    child: Text('Tất cả vùng được giao'),
                  ),
                  for (final r in widget.filter.regions)
                    DropdownMenuItem(
                      value: '${r.id}',
                      child: Text(r.name, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: (v) => draft['regionId'] = v ?? '',
              ),
            ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.calendar_today_outlined),
            title: Text(
              widget.filter.submissions ? 'Ngày gửi đơn' : 'Ngày đón khách',
            ),
            subtitle: Text(
              day == null ? 'Mọi ngày' : DateFormat('dd/MM/yyyy').format(day),
            ),
            trailing: day == null
                ? null
                : IconButton(
                    tooltip: 'Bỏ ngày',
                    icon: const Icon(Icons.clear),
                    onPressed: () => setState(() => draft.remove('day')),
                  ),
            onTap: () async {
              final date = await showDatePicker(
                context: context,
                initialDate: day ?? DateTime.now(),
                firstDate: DateTime(2000),
                lastDate: DateTime(2100),
              );
              if (mounted && date != null) {
                setState(
                  () => draft['day'] = DateFormat('yyyy-MM-dd').format(date),
                );
              }
            },
          ),
          SafeArea(
            top: false,
            child: FilledButton(
              onPressed: apply,
              child: const Text('Xem kết quả'),
            ),
          ),
        ],
      ),
    );
  }
}
