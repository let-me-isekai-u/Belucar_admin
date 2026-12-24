import '../../admin_ui.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../models/chat/chat_message_dto.dart';

class TextScreen extends StatefulWidget {
  final List<ChatMessageDto> messages;
  final bool isSending;
  final bool hasMore;
  final bool isLoadingMore;
  final Future<void> Function() onLoadMore;
  final Future<void> Function() onRefresh;
  final Future<bool> Function(String content) onSendMessage;
  final bool canReply;
  final ValueChanged<bool>? onDirty;

  const TextScreen({
    super.key,
    required this.messages,
    required this.onSendMessage,
    this.canReply = true,
    this.onDirty,
    required this.onLoadMore,
    required this.onRefresh,
    this.isSending = false,
    this.hasMore = false,
    this.isLoadingMore = false,
  });

  @override
  State<TextScreen> createState() => _TextScreenState();
}

class _TextScreenState extends State<TextScreen> {
  int _newCount = 0;
  bool _sending = false;
  final TextEditingController _controller = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _controller.addListener(
      () => widget.onDirty?.call(_controller.text.trim().isNotEmpty),
    );
    _scrollController.addListener(_onScrollLoadMore);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scrollToBottom(jump: true);
    });
  }

  @override
  void didUpdateWidget(covariant TextScreen oldWidget) {
    super.didUpdateWidget(oldWidget);

    final oldLastId = oldWidget.messages.isNotEmpty
        ? oldWidget.messages.last.id
        : null;
    final newLastId = widget.messages.isNotEmpty
        ? widget.messages.last.id
        : null;

    if (newLastId != null && newLastId != oldLastId) {
      if (oldLastId != null &&
          _scrollController.hasClients &&
          _scrollController.position.extentAfter > 100) {
        _newCount += widget.messages.reversed
            .takeWhile((m) => m.id > oldLastId)
            .length;
      } else {
        _scrollToBottom();
      }
    } else if (widget.messages.isNotEmpty &&
        oldWidget.messages.isNotEmpty &&
        widget.messages.first.id < oldWidget.messages.first.id &&
        _scrollController.hasClients) {
      final previous = _scrollController.position.extentAfter;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scrollController.hasClients) {
          final p = _scrollController.position;
          _scrollController.jumpTo(
            (p.maxScrollExtent - previous).clamp(0.0, p.maxScrollExtent),
          );
        }
      });
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _scrollController.removeListener(_onScrollLoadMore);
    _scrollController.dispose();
    super.dispose();
  }

  void _onScrollLoadMore() {
    if (!_scrollController.hasClients) return;
    if (_newCount > 0 && _scrollController.position.extentAfter < 36) {
      setState(() => _newCount = 0);
    }
    if (widget.hasMore &&
        !widget.isLoadingMore &&
        _scrollController.position.pixels <= 80) {
      widget.onLoadMore();
    }
  }

  Future<void> _handleSend() async {
    final text = _controller.text.trim();
    if (text.isEmpty || widget.isSending) return;
    if (_sending) return;
    _sending = true;
    try {
      final ok = await widget.onSendMessage(text);
      if (!mounted || !ok) return;
      if (_controller.text.trim() == text) _controller.clear();
      _scrollToBottom();
    } finally {
      _sending = false;
    }
  }

  void _scrollToBottom({bool jump = false}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      final target = _scrollController.position.maxScrollExtent;
      if (jump) {
        _scrollController.jumpTo(target);
      } else {
        _scrollController.animateTo(
          target,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AdminColors.canvas,
      child: Column(
        children: [
          Expanded(
            child: RefreshIndicator(
              onRefresh: widget.onRefresh,
              child: widget.messages.isEmpty
                  ? _buildEmptyState()
                  : _buildMessageList(),
            ),
          ),
          if (_newCount > 0)
            TextButton.icon(
              onPressed: () => _scrollToBottom(),
              icon: const Icon(Icons.arrow_downward),
              label: Text('$_newCount tin mới'),
            ),
          if (widget.canReply)
            _buildComposer()
          else
            const SafeArea(
              top: false,
              child: Padding(
                padding: EdgeInsets.all(14),
                child: Text('Bạn chỉ có quyền xem tin nhắn.'),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return ListView(
      controller: _scrollController,
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        SizedBox(height: MediaQuery.of(context).size.height * 0.2),
        Center(
          child: Column(
            children: [
              Icon(
                Icons.chat_bubble_outline,
                size: 48,
                color: AdminColors.muted,
              ),
              SizedBox(height: 12),
              Text(
                "Chưa có tin nhắn nào",
                style: TextStyle(color: AdminColors.muted, fontSize: 15),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildMessageList() {
    return ListView.builder(
      controller: _scrollController,
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      itemCount: widget.messages.length + (widget.isLoadingMore ? 1 : 0),
      itemBuilder: (context, index) {
        if (widget.isLoadingMore && index == 0) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 10),
            child: Center(
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          );
        }
        final adjustedIndex = widget.isLoadingMore ? index - 1 : index;
        final message = widget.messages[adjustedIndex];
        return _buildMessageItem(message);
      },
    );
  }

  Widget _buildMessageItem(ChatMessageDto message) {
    if (message.messageType == 3 || message.messageType == 4) {
      return _buildRideCard(message);
    }
    return _buildTextMessage(message);
  }

  Widget _buildTextMessage(ChatMessageDto message) {
    final isAdmin = message.senderType == 2;
    final isSystem = message.senderType == 3;

    if (isSystem) {
      return Center(
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 12),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.05),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(
            message.content,
            style: TextStyle(
              fontSize: 12,
              color: AdminColors.muted,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      );
    }

    return Align(
      alignment: isAdmin ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.75,
        ),
        child: Column(
          crossAxisAlignment: isAdmin
              ? CrossAxisAlignment.end
              : CrossAxisAlignment.start,
          children: [
            if (!isAdmin)
              Padding(
                padding: const EdgeInsets.only(left: 4, bottom: 4),
                child: Text(
                  message.senderName,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: Colors.blueGrey,
                  ),
                ),
              ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: isAdmin ? AdminColors.mint : AdminColors.surface,
                border: Border.all(
                  color: isAdmin ? AdminColors.mint : AdminColors.line,
                ),
                borderRadius: BorderRadius.only(
                  topLeft: const Radius.circular(16),
                  topRight: const Radius.circular(16),
                  bottomLeft: Radius.circular(isAdmin ? 16 : 4),
                  bottomRight: Radius.circular(isAdmin ? 4 : 16),
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.04),
                    blurRadius: 4,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: isAdmin
                    ? CrossAxisAlignment.end
                    : CrossAxisAlignment.start,
                children: [
                  Text(
                    message.content,
                    style: TextStyle(fontSize: 15, color: AdminColors.ink),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    message.createdAt == null
                        ? ''
                        : DateFormat(
                            'HH:mm',
                          ).format(message.createdAt!.toLocal()),
                    style: TextStyle(fontSize: 10, color: AdminColors.muted),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRideCard(ChatMessageDto message) {
    final ride = message.ride;
    if (ride == null) {
      return const InfoLine(
        Icons.info_outline,
        'Không có thông tin chi tiết đơn.',
      );
    }

    final isCancelled = ride.status == 5;
    final accentColor = isCancelled ? AdminColors.red : AdminColors.teal;

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 16),
      decoration: BoxDecoration(
        color: AdminColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: accentColor.withValues(alpha: 0.2)),
        boxShadow: [
          BoxShadow(
            color: accentColor.withValues(alpha: 0.08),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          // Header của Card
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            decoration: BoxDecoration(
              color: accentColor.withValues(alpha: 0.05),
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(16),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  isCancelled ? Icons.cancel : Icons.local_taxi,
                  size: 18,
                  color: accentColor,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    isCancelled ? 'Đã hủy · ${ride.code}' : 'Đơn ${ride.code}',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                      color: accentColor,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  message.createdAt == null
                      ? ''
                      : DateFormat(
                          'HH:mm',
                        ).format(message.createdAt!.toLocal()),
                  style: TextStyle(fontSize: 11, color: AdminColors.muted),
                ),
              ],
            ),
          ),

          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                _rideInfoRow(
                  Icons.radio_button_checked,
                  Colors.green,
                  "Từ: ${ride.fromAddress}",
                ),
                const Padding(
                  padding: EdgeInsets.only(left: 10),
                  child: SizedBox(
                    height: 10,
                    child: VerticalDivider(thickness: 1),
                  ),
                ),
                _rideInfoRow(
                  Icons.location_on,
                  Colors.red,
                  "Đến: ${ride.toAddress}",
                ),
                const Divider(height: 24),
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  runSpacing: 10,
                  spacing: 10,
                  children: [
                    _rideInfoItem(
                      Icons.people_outline,
                      "${ride.quantity} khách",
                    ),
                    _rideInfoItem(
                      Icons.access_time,
                      ride.pickupTime == null
                          ? 'Chưa có giờ đón'
                          : DateFormat(
                              'HH:mm dd/MM',
                            ).format(ride.pickupTime!.toLocal()),
                    ),
                    Text(
                      _formatMoney(ride.finalPrice),
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: AdminColors.teal,
                        fontSize: 15,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _rideInfoRow(IconData icon, Color color, String text) {
    return Row(
      children: [
        Icon(icon, size: 16, color: color),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
          ),
        ),
      ],
    );
  }

  Widget _rideInfoItem(IconData icon, String text) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: AdminColors.muted),
        const SizedBox(width: 4),
        Text(text, style: TextStyle(fontSize: 12, color: AdminColors.ink)),
      ],
    );
  }

  Widget _buildComposer() {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
      decoration: BoxDecoration(
        color: AdminColors.surface,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, -2),
          ),
        ],
      ),
      child: SafeArea(
        child: Row(
          children: [
            Expanded(
              child: Container(
                decoration: BoxDecoration(
                  color: AdminColors.surface,
                  border: Border.all(color: AdminColors.line),
                  borderRadius: BorderRadius.circular(24),
                ),
                child: TextField(
                  controller: _controller,
                  minLines: 1,
                  maxLines: 4,
                  decoration: InputDecoration(
                    hintText: "Nhập tin nhắn...",
                    filled: false,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    hintStyle: TextStyle(
                      color: AdminColors.muted,
                      fontSize: 14,
                    ),
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 10,
                    ),
                    border: InputBorder.none,
                  ),
                  onSubmitted: (_) => _handleSend(),
                ),
              ),
            ),
            const SizedBox(width: 10),
            IconButton.filled(
              style: IconButton.styleFrom(backgroundColor: AdminColors.solid),
              tooltip: 'Gửi tin nhắn',
              onPressed: widget.isSending ? null : _handleSend,
              icon: widget.isSending
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(
                      Icons.send_rounded,
                      color: Colors.white,
                      size: 20,
                    ),
            ),
          ],
        ),
      ),
    );
  }

  String _formatMoney(double value) =>
      '${NumberFormat('#,###', 'vi_VN').format(value)} đ';
}
