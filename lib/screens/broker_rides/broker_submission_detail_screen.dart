import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../services/admin_session.dart';
import '../../services/broker_submission_api.dart';
import 'broker_place_field.dart';
import '../admin_ui.dart';
import '../work_tools.dart';

class BrokerSubmissionDetailScreen extends StatefulWidget {
  const BrokerSubmissionDetailScreen({
    super.key,
    required this.id,
    required this.canReview,
  });
  final int id;
  final bool canReview;

  @override
  State<BrokerSubmissionDetailScreen> createState() =>
      _BrokerSubmissionDetailScreenState();
}

class _BrokerSubmissionDetailScreenState
    extends State<BrokerSubmissionDetailScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _note = TextEditingController();
  final _quantity = TextEditingController(text: '1');
  final _pickup = TextEditingController();
  final _clock = DateFormat('dd/MM/yyyy HH:mm');
  final _feedback = GlobalKey();
  bool _submitted = false;
  bool _dirty = false;
  BrokerSubmission? _item;
  BrokerPlace? _from;
  BrokerPlace? _to;
  List<String>? _groups;
  Map<String, dynamic>? _checked;
  int? _type;
  bool _busy = true;
  bool _needsCheck = false;
  bool _canReview = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _canReview = widget.canReview;
    _load();
  }

  @override
  void dispose() {
    _name.dispose();
    _note.dispose();
    _quantity.dispose();
    _pickup.dispose();
    super.dispose();
  }

  Future<void> _load({bool verifyDecision = false}) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final item = await BrokerSubmissionApi.detail(widget.id);
      if (!mounted) return;
      setState(() {
        _item = item;
        _needsCheck = false;
        if (verifyDecision) {
          _groups = null;
          _checked = null;
          _error = item.status == 0
              ? 'Đơn vẫn đang chờ duyệt. Hãy kiểm tra thông tin trước khi gửi lại.'
              : 'Đã cập nhật trạng thái từ máy chủ.';
        }
      });
    } catch (error) {
      if (mounted) {
        setState(
          () => _error = error is AdminApiError
              ? error.message
              : 'Không đọc được dữ liệu đơn. Vui lòng thử lại.',
        );
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        if (_error != null || _groups != null) {
          _reveal(_feedback.currentContext);
        }
      }
    }
  }

  void _invalidatePreview() {
    _dirty = true;
    setState(() {
      _groups = null;
      _checked = null;
      _error = null;
    });
  }

  String? _pickupError(String? value) {
    try {
      final date = _clock.parseStrict(value ?? '', true);
      if (date.isAfter(DateTime.now().toUtc().add(const Duration(hours: 7)))) {
        return null;
      }
      return 'Giờ đón phải ở trong tương lai.';
    } on FormatException {
      return 'Nhập ngày giờ theo dd/MM/yyyy HH:mm.';
    }
  }

  Future<void> _choosePickup() async {
    final now = DateTime.now().toUtc().add(const Duration(hours: 7));
    final today = DateTime(now.year, now.month, now.day);
    final lastDay = DateTime(today.year + 2, today.month, today.day);
    final entered = _clock.tryParseStrict(_pickup.text, true);
    final preset =
        entered != null &&
            entered.isAfter(now) &&
            !DateTime(entered.year, entered.month, entered.day).isAfter(lastDay)
        ? entered
        : now;
    final date = await showDatePicker(
      context: context,
      initialDate: DateTime(preset.year, preset.month, preset.day),
      firstDate: today,
      lastDate: lastDay,
    );
    if (!mounted || date == null) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: preset.hour, minute: preset.minute),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (!mounted || time == null) return;
    _pickup.text = _clock.format(
      DateTime(date.year, date.month, date.day, time.hour, time.minute),
    );
    _invalidatePreview();
  }

  bool _validate() {
    final form = _form.currentState;
    if (form == null) return false;
    if (!_submitted) setState(() => _submitted = true);
    final invalid = form.validateGranularly();
    if (invalid.isEmpty) return true;
    _reveal(invalid.first.context);
    return false;
  }

  void _reveal(BuildContext? target) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && target != null && target.mounted) {
        Scrollable.ensureVisible(
          target,
          alignment: .25,
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 220),
        );
      }
    });
  }

  Future<void> _preview() async {
    if (_busy || _needsCheck) return;
    FocusScope.of(context).unfocus();
    if (!_validate()) return;
    final from = _from;
    final to = _to;
    if (from == null || to == null || from.id == to.id) {
      _reveal(_feedback.currentContext);
      setState(() => _error = 'Chọn hai địa chỉ khác nhau từ danh sách gợi ý.');
      return;
    }
    final payload = <String, dynamic>{
      'customerName': _name.text.trim(),
      if (_note.text.trim().isNotEmpty) 'note': _note.text.trim(),
      'type': _type!,
      'quantity': _type == 4 ? 1 : int.parse(_quantity.text.trim()),
      'pickupTime': DateFormat(
        "yyyy-MM-dd'T'HH:mm",
      ).format(_clock.parseStrict(_pickup.text, true)),
      'fromPlaceId': from.id,
      'toPlaceId': to.id,
    };
    setState(() {
      _busy = true;
      _error = null;
      _groups = null;
      _checked = null;
    });
    try {
      final groups = await BrokerSubmissionApi.preview(widget.id, from, to);
      if (!mounted) return;
      setState(() {
        _groups = groups;
        _checked = payload;
      });
    } on AdminApiError catch (error) {
      if (!mounted) return;
      if (error.code == 'ride_not_pending_review' || error.status == 401) {
        await _load(verifyDecision: true);
      } else {
        setState(() => _error = error.message);
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'Không đọc được kết quả xem trước. Vui lòng thử lại.',
        );
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        if (_error != null || _groups != null) {
          _reveal(_feedback.currentContext);
        }
      }
    }
  }

  String get _tripSummary {
    final type = switch (_type) {
      1 => 'Xe ghép',
      2 => 'Bao xe 5 chỗ',
      3 => 'Bao xe 7 chỗ',
      _ => 'Chở hàng',
    };
    return _type == 4 ? type : '$type · ${_quantity.text} người';
  }

  Future<void> _approve() async {
    final data = _checked;
    if (_busy || _needsCheck || data == null || !_validate()) {
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: const Text('Duyệt và đăng đơn'),
        content: Text(
          'Đơn ${_item!.code} · ${_name.text.trim()}\n$_tripSummary\n${_pickup.text} (giờ Việt Nam)\n\n${_from!.label} → ${_to!.label}'
          '${data['note'] == null ? '' : '\n\nGhi chú cho tài xế\n${data['note']}'}'
          '\n\n${_groups!.join(' • ')}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Quay lại'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Xác nhận duyệt'),
          ),
        ],
      ),
    );
    if (mounted && confirmed == true) await _decide('approve', data);
  }

  Future<void> _reject() async {
    if (_busy || _needsCheck) return;
    var reason = '';
    final result = await showDialog<String>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          scrollable: true,
          title: Text('Từ chối đơn ${_item!.code}'),
          content: TextField(
            maxLines: 3,
            maxLength: 500,
            decoration: const InputDecoration(labelText: 'Lý do từ chối'),
            onChanged: (value) => setDialogState(() => reason = value.trim()),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Quay lại'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xffA32638),
              ),
              onPressed: reason.isEmpty
                  ? null
                  : () => Navigator.pop(context, reason),
              child: const Text('Xác nhận từ chối'),
            ),
          ],
        ),
      ),
    );
    if (mounted && result != null) await _decide('reject', {'reason': result});
  }

  Future<void> _decide(String action, Map<String, dynamic> data) async {
    if (_busy || _needsCheck || !_canReview) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final item = await BrokerSubmissionApi.decide(widget.id, action, data);
      final expected = action == 'approve' ? 1 : 6;
      if (item.id != widget.id ||
          item.status != expected ||
          (expected == 1 && item.brokerRideId == null)) {
        throw const FormatException('Unconfirmed decision');
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            action == 'approve' ? 'Đã duyệt và đăng đơn.' : 'Đã từ chối đơn.',
          ),
        ),
      );
      Navigator.pop(context, true);
    } on AdminApiError catch (error) {
      if (!mounted) return;
      if (error.code == 'ride_not_pending_review' ||
          error.status == 401 ||
          error.status == 0 ||
          error.status >= 500) {
        await _verify();
      } else {
        setState(() {
          if (error.status == 403 && error.code == 'forbidden') {
            _canReview = false;
          }
          _groups = null;
          _checked = null;
          _error = error.message;
        });
      }
    } catch (_) {
      if (mounted) await _verify();
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        if (_error != null || _groups != null) {
          _reveal(_feedback.currentContext);
        }
      }
    }
  }

  Future<void> _verify() async {
    setState(() => _needsCheck = true);
    await _load(verifyDecision: true);
  }

  @override
  Widget build(BuildContext context) {
    final item = _item;
    final cargo = _type == 4;
    final editable = !_busy && !_needsCheck;
    final pending = item?.status == 0 && _canReview;
    return DraftGuard(
      dirty: pending && _dirty,
      busy: _busy && item != null,
      child: Scaffold(
        appBar: AppBar(
          title: Text(item == null ? 'Chi tiết đơn' : 'Đơn ${item.code}'),
        ),
        body: AdminBody(
          child: SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_busy && item == null) const LinearProgressIndicator(),
                if (item != null) ...[
                  AdminPanel(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            Text(
                              'Đơn tài xế gửi',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            StatusLabel(item.statusLabel, switch (item.status) {
                              0 => AdminColors.amber,
                              1 => AdminColors.teal,
                              _ => AdminColors.red,
                            }),
                          ],
                        ),
                        const SizedBox(height: 8),
                        InfoLine(
                          Icons.person_outline,
                          item.text('createdDriverName'),
                          label: 'Tài xế',
                        ),
                        InfoLine(
                          Icons.map_outlined,
                          item.text('operatingRegionName'),
                          label: 'Vùng lúc gửi',
                        ),
                        const SizedBox(height: 4),
                        SelectableText(
                          "SĐT khách · ${item.text('customerPhone')}",
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        PhoneActions(item.text('customerPhone')),
                        if (item.text('note').trim().isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: AdminColors.canvas,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: SelectableText(item.text('note')),
                          ),
                        ],
                        const Divider(),
                        ValuePair(
                          'Giá chào',
                          money(item.offer),
                          'Tiền cắt',
                          money(item.earn),
                        ),
                        if (item.brokerRideId != null)
                          InfoLine(
                            Icons.confirmation_number_outlined,
                            'Mã nội bộ chuyến đã duyệt · ${item.brokerRideId}',
                          ),
                        if (item.text('rejectionReason').isNotEmpty)
                          InfoLine(
                            Icons.info_outline,
                            "Lý do từ chối · ${item.text('rejectionReason')}",
                            color: AdminColors.red,
                          ),
                      ],
                    ),
                  ),
                  if (item.status == 0 && !_canReview)
                    const InfoLine(
                      Icons.visibility_outlined,
                      'Bạn chỉ có quyền xem đơn.',
                    ),
                ],
                if (pending) ...[
                  const SectionTitle('Hoàn thiện đơn'),
                  const SizedBox(height: 4),
                  Form(
                    key: _form,
                    autovalidateMode: _submitted
                        ? AutovalidateMode.onUserInteraction
                        : AutovalidateMode.disabled,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        TextFormField(
                          controller: _name,
                          enabled: editable,
                          maxLength: 50,
                          textInputAction: TextInputAction.next,
                          decoration: const InputDecoration(
                            labelText: 'Tên khách',
                            prefixIcon: Icon(Icons.person_outline),
                          ),
                          textCapitalization: TextCapitalization.words,
                          validator: (value) => (value?.trim().isEmpty ?? true)
                              ? 'Nhập tên khách.'
                              : null,
                          onChanged: (_) => _invalidatePreview(),
                        ),
                        DropdownButtonFormField<int>(
                          initialValue: _type,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Loại chuyến',
                            prefixIcon: Icon(Icons.directions_car_outlined),
                          ),
                          items: const [
                            DropdownMenuItem(value: 1, child: Text('Xe ghép')),
                            DropdownMenuItem(
                              value: 2,
                              child: Text('Bao xe 5 chỗ'),
                            ),
                            DropdownMenuItem(
                              value: 3,
                              child: Text('Bao xe 7 chỗ'),
                            ),
                            DropdownMenuItem(value: 4, child: Text('Chở hàng')),
                          ],
                          onChanged: !editable
                              ? null
                              : (value) {
                                  _type = value;
                                  _invalidatePreview();
                                },
                          validator: (value) =>
                              value == null ? 'Chọn loại chuyến.' : null,
                        ),
                        if (!cargo) ...[
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: _quantity,
                            enabled: editable,
                            keyboardType: TextInputType.number,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                            ],
                            decoration: const InputDecoration(
                              labelText: 'Số người',
                              prefixIcon: Icon(Icons.people_outline),
                            ),
                            onChanged: (_) => _invalidatePreview(),
                            validator: (value) {
                              final n = int.tryParse(value ?? '');
                              final max = _type == 2
                                  ? 5
                                  : _type == 3
                                  ? 7
                                  : 2147483647;
                              return n == null || n < 1 || n > max
                                  ? 'Số người không hợp lệ cho loại chuyến.'
                                  : null;
                            },
                          ),
                        ],
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: _pickup,
                          keyboardType: TextInputType.datetime,
                          enabled: editable,
                          validator: _pickupError,
                          onChanged: (_) => _invalidatePreview(),
                          decoration: InputDecoration(
                            labelText: cargo
                                ? 'Giờ lấy hàng (giờ Việt Nam)'
                                : 'Giờ đón (giờ Việt Nam)',
                            hintText: 'dd/MM/yyyy HH:mm',
                            suffixIcon: IconButton(
                              tooltip: 'Chọn ngày giờ',
                              onPressed: editable ? _choosePickup : null,
                              icon: const Icon(Icons.calendar_month_outlined),
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'Nhập ít nhất 2 ký tự rồi chọn địa chỉ từ gợi ý.',
                          style: TextStyle(
                            color: AdminColors.muted,
                            fontSize: 13,
                          ),
                        ),
                        const SizedBox(height: 12),
                        BrokerPlaceField(
                          key: const ValueKey('pickup-place'),
                          label: cargo ? 'Điểm lấy hàng' : 'Điểm đón',
                          enabled: editable,
                          onChanged: (value) {
                            _from = value;
                            _invalidatePreview();
                          },
                        ),
                        const SizedBox(height: 12),
                        BrokerPlaceField(
                          key: const ValueKey('dropoff-place'),
                          label: cargo ? 'Điểm giao hàng' : 'Điểm trả',
                          enabled: editable,
                          onChanged: (value) {
                            _to = value;
                            _invalidatePreview();
                          },
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: _note,
                          enabled: editable,
                          minLines: 2,
                          maxLines: 4,
                          maxLength: 500,
                          decoration: InputDecoration(
                            labelText: 'Ghi chú cho tài xế',
                            alignLabelWithHint: true,
                            hintText: cargo
                                ? 'Ví dụ: Hàng dễ vỡ, giữ thùng thẳng đứng.'
                                : 'Ví dụ: Khách có hai vali lớn.',
                            helperText:
                                'Không bắt buộc. Tài xế có thể xem trước khi nhận chuyến. Không nhập thông tin liên hệ của khách.',
                            helperMaxLines: 5,
                          ),
                          onChanged: (_) => _invalidatePreview(),
                          validator: (value) =>
                              (value?.trim().length ?? 0) > 500
                              ? 'Ghi chú tối đa 500 ký tự.'
                              : null,
                        ),
                      ],
                    ),
                  ),
                ],
                SizedBox(key: _feedback, height: 12),
                if (_busy && item != null) const LinearProgressIndicator(),
                if (_error case final message?)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Semantics(
                      liveRegion: true,
                      child: Text(
                        message,
                        style: TextStyle(
                          color: item != null && item.status != 0
                              ? AdminColors.teal
                              : AdminColors.red,
                        ),
                      ),
                    ),
                  ),
                if (!_busy && (_needsCheck || item == null))
                  OutlinedButton(
                    onPressed: () => _load(verifyDecision: _needsCheck),
                    child: Text(
                      _needsCheck ? 'Kiểm tra trạng thái' : 'Tải lại',
                    ),
                  ),
                if (pending && !_needsCheck) ...[
                  if (_groups case final groups?) ...[
                    AdminPanel(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'Nhóm đăng dự kiến',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const SizedBox(height: 6),
                          for (final group in groups) Text('• $group'),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                  ] else ...[
                    FilledButton(
                      onPressed: editable ? _preview : null,
                      child: const Text('Xem trước nhóm đăng'),
                    ),
                    const SizedBox(height: 10),
                  ],
                  FilledButton(
                    onPressed: editable && _checked != null ? _approve : null,
                    child: const Text('Duyệt và đăng'),
                  ),
                  const SizedBox(height: 12),
                  TextButton(
                    onPressed: editable ? _reject : null,
                    style: TextButton.styleFrom(
                      foregroundColor: AdminColors.red,
                    ),
                    child: const Text('Từ chối'),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
