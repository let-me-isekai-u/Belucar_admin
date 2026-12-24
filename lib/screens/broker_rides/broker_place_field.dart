import 'dart:async';

import 'package:flutter/material.dart';

import '../../services/broker_submission_api.dart';
import '../admin_ui.dart';

class BrokerPlaceField extends StatefulWidget {
  const BrokerPlaceField({
    super.key,
    required this.label,
    required this.enabled,
    required this.onChanged,
  });

  final String label;
  final bool enabled;
  final ValueChanged<BrokerPlace?> onChanged;

  @override
  State<BrokerPlaceField> createState() => _BrokerPlaceFieldState();
}

class _BrokerPlaceFieldState extends State<BrokerPlaceField> {
  final _controller = TextEditingController();
  Timer? _debounce;
  int _revision = 0;
  List<BrokerPlace> _places = [];
  bool _selected = false;
  bool _loading = false;
  String? _error;

  void _search(String value) {
    widget.onChanged(null);
    _debounce?.cancel();
    final revision = ++_revision;
    final input = value.trim();
    setState(() {
      _places = [];
      _selected = false;
      _error = null;
      _loading = input.length >= 2;
    });
    if (!_loading) return;
    _debounce = Timer(const Duration(milliseconds: 350), () async {
      try {
        final places = await BrokerSubmissionApi.places(input);
        if (!mounted || revision != _revision) return;
        setState(() {
          _places = places;
          _error = places.isEmpty ? 'Không tìm thấy địa chỉ phù hợp.' : null;
          _loading = false;
        });
      } catch (_) {
        if (!mounted || revision != _revision) return;
        setState(() {
          _loading = false;
          _error = 'Không tải được gợi ý. Sửa nội dung để tìm lại.';
        });
      }
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      TextField(
        controller: _controller,
        enabled: widget.enabled,
        onChanged: _search,
        decoration: InputDecoration(
          labelText: widget.label,
          hintText: 'Nhập địa chỉ',
          prefixIcon: Icon(Icons.location_on_outlined),
          suffixIcon: _selected
              ? Icon(
                  Icons.check_circle,
                  color: AdminColors.teal,
                  semanticLabel: 'Đã chọn địa chỉ',
                )
              : null,
          errorText: _error,
        ),
      ),
      if (_loading) const LinearProgressIndicator(),
      if (widget.enabled)
        for (final place in _places)
          ListTile(
            tileColor: AdminColors.surface,
            leading: const Icon(Icons.location_on_outlined),
            title: Text(place.label),
            onTap: () {
              _revision++;
              _debounce?.cancel();
              _controller.text = place.label;
              FocusScope.of(context).unfocus();
              setState(() {
                _places = [];
                _selected = true;
              });
              widget.onChanged(place);
            },
          ),
    ],
  );
}
