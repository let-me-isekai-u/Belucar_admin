import 'package:flutter/material.dart';
import '../services/admin_session.dart';
import 'admin_ui.dart';
import 'work_tools.dart';

typedef AdminPage<T> = ({List<T> items, bool hasNext});

class PagedAdminList<T> extends StatefulWidget {
  const PagedAdminList({
    super.key,
    required this.title,
    required this.empty,
    required this.load,
    required this.itemBuilder,
    this.groupBy,
    this.filter,
    this.compare,
  });
  final String title, empty;
  final Widget? filter;
  final Future<AdminPage<T>> Function(int page) load;
  final Widget Function(BuildContext context, T item, VoidCallback refresh)
  itemBuilder;
  final String Function(T item)? groupBy;
  final Comparator<T>? compare;

  @override
  State<PagedAdminList<T>> createState() => _PagedAdminListState<T>();
}

class _PagedAdminListState<T> extends State<PagedAdminList<T>> {
  final _scroll = ScrollController();
  final _items = <T>[];
  int _page = 1;
  bool _busy = false;
  bool _refreshing = false;
  bool _hasNext = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_more);
    _load();
  }

  void _more() {
    if (_scroll.position.extentAfter < 180 &&
        _error == null &&
        _hasNext &&
        !_busy) {
      _load();
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _refresh() => _load(refresh: true);
  Future<void> _load({bool refresh = false}) async {
    if (_busy) return;
    final page = refresh ? 1 : _page;
    setState(() {
      _busy = true;
      _refreshing = refresh;
      _error = null;
    });
    try {
      final result = await widget
          .load(page)
          .timeout(const Duration(seconds: 25));
      if (!mounted) return;
      if (refresh) _items.clear();
      _items.addAll(result.items);
      if (widget.compare != null) _items.sort(widget.compare);
      _page = page + 1;
      _hasNext = result.hasNext;
      if (refresh && _scroll.hasClients) _scroll.jumpTo(0);
    } on AdminApiError catch (e) {
      if (!mounted) return;
      if (e.status == 401 || e.status == 403) {
        _items.clear();
        _page = 1;
      }
      _error = e.message;
    } catch (_) {
      _error = 'Không tải được dữ liệu. Hãy thử lại.';
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        if (_refreshing && _error != null && _items.isNotEmpty) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Không thể cập nhật. Đang hiển thị dữ liệu cũ.'),
              action: SnackBarAction(
                label: 'Thử lại',
                onPressed: () {
                  if (mounted) _refresh();
                },
              ),
            ),
          );
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final group = widget.groupBy;
    final counts = <String, int>{};
    if (group != null) {
      for (final item in _items) {
        counts.update(group(item), (n) => n + 1, ifAbsent: () => 1);
      }
    }
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        actions: [
          if (widget.filter != null) widget.filter!,
          IconButton(
            tooltip: 'Tải lại',
            onPressed: _busy ? null : _refresh,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: AdminBody(
        child: RefreshIndicator(
          onRefresh: _refresh,
          child: ListView.builder(
            physics: const AlwaysScrollableScrollPhysics(),
            controller: _scroll,
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 24),
            itemCount: _items.length + 1,
            itemBuilder: (context, index) {
              if (index == _items.length) {
                if (_busy) {
                  if (_items.isEmpty) return const LoadingRows();
                  return const Padding(
                    padding: EdgeInsets.all(28),
                    child: Center(child: CircularProgressIndicator()),
                  );
                }
                if (_error != null) {
                  return StateMessage(
                    'Không thể tải danh sách',
                    detail: _error,
                    icon: Icons.error_outline,
                    retry: _refreshing || _items.isEmpty ? _refresh : _load,
                    action: 'Thử lại',
                  );
                }
                if (_items.isEmpty && !_hasNext) {
                  return StateMessage(widget.empty, retry: _refresh);
                }
                if (_hasNext) {
                  return OutlinedButton(
                    onPressed: _load,
                    child: const Text('Xem thêm'),
                  );
                }
                return const SizedBox.shrink();
              }
              final item = _items[index];
              final date = group?.call(item);
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (date != null &&
                        (index == 0 || group!(_items[index - 1]) != date))
                      Padding(
                        padding: const EdgeInsets.fromLTRB(2, 6, 2, 10),
                        child: Text(
                          '$date  ·  ${counts[date]} đơn',
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            color: AdminColors.muted,
                          ),
                        ),
                      ),
                    widget.itemBuilder(context, item, _refresh),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
