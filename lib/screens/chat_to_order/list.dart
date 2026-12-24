import '../admin_ui.dart';
import '../work_tools.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../models/chat/chat_conversation_dto.dart';
import '../../providers/chat/chat_conversation_list_provider.dart';
import 'chat_detail_screen.dart';

String foldVietnamese(String input) {
  const groups = [
    'aáàảãạăắằẳẵặâấầẩẫậ',
    'eéèẻẽẹêếềểễệ',
    'iíìỉĩị',
    'oóòỏõọôốồổỗộơớờởỡợ',
    'uúùủũụưứừửữự',
    'yýỳỷỹỵ',
    'dđ',
  ];
  var text = input.trim().toLowerCase().replaceAll(
    RegExp(r'[\u0300-\u036f]'),
    '',
  );
  for (final group in groups) {
    text = text.replaceAll(RegExp('[$group]'), group[0]);
  }
  return text;
}

class MessageListScreen extends StatelessWidget {
  final String token;

  const MessageListScreen({
    super.key,
    required this.token,
    this.unread = false,
  });
  final bool unread;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) => ChatConversationListProvider(token: token)..initialize(),
      child: ConversationInbox(unread: unread),
    );
  }
}

class ConversationInbox extends StatefulWidget {
  const ConversationInbox({super.key, this.unread = false});
  final bool unread;
  @override
  State<ConversationInbox> createState() => _ConversationInboxState();
}

class _ConversationInboxState extends State<ConversationInbox> {
  final _search = TextEditingController();
  late bool _unread = widget.unread;
  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _clear() {
    _search.clear();
    setState(() => _unread = false);
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<ChatConversationListProvider>();
    final all = provider.conversations;
    final count = all.where((chat) => chat.unreadCount > 0).length;
    final query = foldVietnamese(_search.text);
    final digits = query.replaceAll(RegExp(r'[^0-9]'), '');
    final conversations = all
        .where(
          (chat) =>
              (!_unread || chat.unreadCount > 0) &&
              (query.isEmpty ||
                  foldVietnamese(chat.customerName).contains(query) ||
                  (digits.isNotEmpty &&
                      chat.customerPhone
                          .replaceAll(RegExp(r'[^0-9]'), '')
                          .contains(digits))),
        )
        .toList();
    return Scaffold(
      appBar: AppBar(
        title: const Text('Chat khách hàng'),
        actions: [
          IconButton(
            tooltip: 'Tải lại',
            onPressed: provider.isLoading ? null : provider.loadConversations,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: AdminBody(
        child: RefreshIndicator(
          onRefresh: provider.refreshConversations,
          child: ListView.builder(
            physics: const AlwaysScrollableScrollPhysics(),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            itemCount: conversations.length + 1,
            itemBuilder: (context, i) {
              if (i == 0) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
                      controller: _search,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        labelText: 'Tên hoặc số điện thoại',
                        prefixIcon: const Icon(Icons.search_rounded),
                        suffixIcon: _search.text.isEmpty
                            ? null
                            : IconButton(
                                tooltip: 'Xóa tìm kiếm',
                                icon: const Icon(Icons.close),
                                onPressed: () {
                                  setState(_search.clear);
                                },
                              ),
                      ),
                    ),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: FilterChip(
                        label: Text('Chưa đọc ($count)'),
                        selected: _unread,
                        onSelected: (value) => setState(() => _unread = value),
                      ),
                    ),
                    if (provider.isLoading && all.isEmpty)
                      const LoadingRows()
                    else if (provider.isLoading)
                      const LinearProgressIndicator()
                    else if (provider.errorMessage != null)
                      StateMessage(
                        'Không tải được tin nhắn',
                        icon: Icons.cloud_off_outlined,
                        detail: all.isEmpty
                            ? 'Hãy kiểm tra kết nối rồi thử lại.'
                            : 'Bạn đang xem danh sách đã tải trước đó.',
                        retry: provider.loadConversations,
                        action: 'Thử lại',
                      )
                    else if (conversations.isEmpty)
                      if (all.isEmpty)
                        StateMessage(
                          'Chưa có cuộc trò chuyện nào',
                          retry: provider.loadConversations,
                        )
                      else ...[
                        StateMessage(
                          query.isEmpty
                              ? 'Bạn đã đọc hết tin nhắn'
                              : 'Không tìm thấy cuộc trò chuyện',
                          icon: Icons.forum_outlined,
                        ),
                        OutlinedButton(
                          onPressed: _clear,
                          child: const Text('Xóa bộ lọc'),
                        ),
                      ],
                  ],
                );
              }
              return Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Card(
                  clipBehavior: Clip.antiAlias,
                  child: _buildMessageItem(
                    context,
                    conversations[i - 1],
                    token: provider.token,
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildMessageItem(
    BuildContext context,
    ChatConversationDto chat, {
    required String token,
  }) {
    final hasUnread = chat.unreadCount > 0;
    final name = chat.customerName.trim().isEmpty
        ? 'Khách hàng'
        : chat.customerName.trim();
    final preview = _buildPreview(chat);

    return InkWell(
      onTap: () async {
        final listProvider = context.read<ChatConversationListProvider>();
        final navigator = Navigator.of(context);

        await navigator.push(
          MaterialPageRoute(
            builder: (context) =>
                ChatDetailScreen(token: token, conversation: chat),
          ),
        );

        if (!mounted) return;
        await listProvider.refreshConversations(silent: true);
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Stack(
              children: [
                CircleAvatar(
                  radius: 22,
                  backgroundColor: AdminColors.mint,
                  child: Text(
                    _avatarText(name),
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: AdminColors.teal,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: hasUnread
                                ? FontWeight.bold
                                : FontWeight.w500,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        _formatTime(chat.lastMessageAt),
                        style: TextStyle(
                          fontSize: 12,
                          color: hasUnread
                              ? AdminColors.teal
                              : AdminColors.muted,
                          fontWeight: hasUnread
                              ? FontWeight.w600
                              : FontWeight.normal,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          preview,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13,
                            color: hasUnread
                                ? AdminColors.ink
                                : AdminColors.muted,
                            fontWeight: hasUnread
                                ? FontWeight.w500
                                : FontWeight.normal,
                          ),
                        ),
                      ),
                      if (hasUnread)
                        Container(
                          margin: const EdgeInsets.only(left: 8),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: AdminColors.mint,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            chat.unreadCount.toString(),
                            style: TextStyle(
                              color: AdminColors.teal,
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                    ],
                  ),
                  if ((chat.customerPhone).trim().isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      chat.customerPhone,
                      style: TextStyle(fontSize: 12, color: AdminColors.muted),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _avatarText(String name) {
    if (name.trim().isEmpty) return '?';
    return name.trim().characters.first.toUpperCase();
  }

  String _buildPreview(ChatConversationDto chat) {
    switch (chat.lastMessageType) {
      case 3:
        return "[Tạo đơn] ${chat.lastMessagePreview}";
      case 4:
        return "[Cập nhật đơn] ${chat.lastMessagePreview}";
      case 1:
      default:
        return chat.lastMessagePreview.trim().isEmpty
            ? "Chưa có tin nhắn"
            : chat.lastMessagePreview;
    }
  }

  String _formatTime(DateTime? dateTime) {
    if (dateTime == null) return '';

    final now = DateTime.now();
    final local = dateTime.toLocal();
    final difference = DateTime.utc(
      now.year,
      now.month,
      now.day,
    ).difference(DateTime.utc(local.year, local.month, local.day));

    if (difference.inDays == 0) {
      return DateFormat('HH:mm').format(local);
    } else if (difference.inDays == 1) {
      return "Hôm qua";
    } else {
      return DateFormat('dd/MM').format(local);
    }
  }
}
