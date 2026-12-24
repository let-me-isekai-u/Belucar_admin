import '../admin_ui.dart';
import '../work_tools.dart';
import '../../services/admin_session.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/chat/chat_conversation_dto.dart';
import '../../providers/chat/chat_detail_provider.dart';
import '../../providers/chat/chat_detail_tab.dart';
import 'chat_page/create_order_screen.dart';
import 'chat_page/text_screen.dart';
import 'chat_page/update_order_screen.dart';

class ChatDetailScreen extends StatelessWidget {
  final String token;
  final ChatConversationDto conversation;

  const ChatDetailScreen({
    super.key,
    required this.token,
    required this.conversation,
  });

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) =>
          ChatDetailProvider(token: token, conversation: conversation)
            ..initialize(),
      child: const _ChatDetailView(),
    );
  }
}

class _ChatDetailView extends StatefulWidget {
  const _ChatDetailView();
  @override
  State<_ChatDetailView> createState() => _DetailState();
}

class _DetailState extends State<_ChatDetailView> {
  final visited = <ChatDetailTab>{ChatDetailTab.text};
  final dirty = <ChatDetailTab>{};
  int creation = 0, edition = 0;
  void mark(ChatDetailTab tab, bool value) {
    if (!mounted || dirty.contains(tab) == value) return;
    setState(() => value ? dirty.add(tab) : dirty.remove(tab));
  }

  void _saved(ChatDetailTab tab) {
    setState(() {
      dirty.remove(tab);
      if (tab == ChatDetailTab.createOrder) {
        creation++;
        visited.remove(tab);
      } else {
        edition++;
      }
    });
  }

  bool get manage => AdminSession.allowed('ManageCustomerChat');

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<ChatDetailProvider>();
    final conversation = provider.conversation;

    final active = manage ? provider.currentTab : ChatDetailTab.text;
    visited.add(active);
    final busy =
        provider.isCreatingRide ||
        provider.isUpdatingRide ||
        provider.isCancellingRide ||
        provider.isSendingMessage;
    return DraftGuard(
      dirty: dirty.isNotEmpty,
      busy: busy,
      child: Scaffold(
        appBar: AppBar(
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                conversation.customerName.trim().isEmpty
                    ? 'Khách hàng'
                    : conversation.customerName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              if (conversation.customerPhone.trim().isNotEmpty)
                Text(
                  conversation.customerPhone,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w400,
                  ),
                ),
            ],
          ),
          toolbarHeight: MediaQuery.textScalerOf(
            context,
          ).scale(52).clamp(60, 120),
          actions: [
            PhoneActions(conversation.customerPhone),
            if (manage)
              IconButton(
                tooltip: provider.currentTab == ChatDetailTab.text
                    ? 'Tạo đơn'
                    : 'Tin nhắn',
                icon: Icon(
                  provider.currentTab == ChatDetailTab.text
                      ? Icons.assignment_add
                      : Icons.chat,
                ),
                onPressed: () {
                  if (provider.currentTab == ChatDetailTab.text) {
                    provider.setTab(ChatDetailTab.createOrder);
                  } else {
                    provider.setTab(ChatDetailTab.text);
                  }
                },
              ),
          ],
        ),
        body: Column(
          children: [
            if (manage) _buildTabIndicator(context, provider),
            if (provider.errorMessage != null)
              Container(
                width: double.infinity,
                color: Colors.red.withValues(alpha: 0.08),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                child: Text(
                  provider.errorMessage!,
                  style: TextStyle(color: AdminColors.red, fontSize: 13),
                ),
              ),
            Expanded(
              child: provider.isInitialLoading
                  ? const Center(child: CircularProgressIndicator())
                  : IndexedStack(
                      index: active.index,
                      children: [
                        for (final tab in ChatDetailTab.values)
                          if (visited.contains(tab))
                            TickerMode(
                              enabled: active == tab,
                              child: _renderBody(context, provider, tab),
                            )
                          else
                            const SizedBox.shrink(),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTabIndicator(BuildContext context, ChatDetailProvider provider) {
    return Container(
      color: AdminColors.canvas,
      child: Row(
        children: [
          _tabButton(
            title: "Tin nhắn",
            tab: ChatDetailTab.text,
            provider: provider,
          ),
          _tabButton(
            title: "Tạo đơn",
            tab: ChatDetailTab.createOrder,
            provider: provider,
          ),
          _tabButton(
            title: "Đơn hiện tại",
            tab: ChatDetailTab.updateOrder,
            provider: provider,
          ),
        ],
      ),
    );
  }

  Widget _tabButton({
    required String title,
    required ChatDetailTab tab,
    required ChatDetailProvider provider,
  }) {
    final isActive = provider.currentTab == tab;

    return Expanded(
      child: InkWell(
        onTap: () => provider.setTab(tab),
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: isActive ? AdminColors.teal : Colors.transparent,
                width: 2,
              ),
            ),
          ),
          child: Text(
            title,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: isActive ? AdminColors.teal : AdminColors.muted,
              fontWeight: isActive ? FontWeight.bold : FontWeight.normal,
            ),
          ),
        ),
      ),
    );
  }

  Widget _renderBody(
    BuildContext context,
    ChatDetailProvider provider,
    ChatDetailTab tab,
  ) {
    switch (tab) {
      case ChatDetailTab.text:
        return TextScreen(
          messages: provider.messages,
          isSending: provider.isSendingMessage,
          hasMore: provider.hasMore,
          isLoadingMore: provider.isLoadingMore,
          onLoadMore: provider.loadMoreMessages,
          onRefresh: provider.refreshMessages,
          canReply: AdminSession.allowed('ReplyCustomerChat'),
          onDirty: (value) => mark(tab, value),
          onSendMessage: provider.sendTextMessage,
        );

      case ChatDetailTab.createOrder:
        return CreateOrderScreen(
          key: ValueKey(creation),
          onDirty: () => mark(tab, true),
          token: provider.token,
          currentRide: provider.currentRide,
          canCreateRide: provider.canCreateRide,
          isCreating: provider.isCreatingRide,
          onCreateRide: (data) async {
            final ok = await provider.createRide(data);
            if (ok && context.mounted) {
              _saved(tab);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text("Tạo đơn thành công")),
              );
            }
          },
        );

      case ChatDetailTab.updateOrder:
        return UpdateOrderScreen(
          key: ValueKey(edition),
          onDirty: () => mark(tab, true),
          discard: () async {
            if (dirty.contains(tab) && !await confirmDiscard(context)) {
              return false;
            }
            if (!mounted) return false;
            setState(() {
              dirty.remove(tab);
              edition++;
            });
            return true;
          },
          token: provider.token,
          rides: provider.rides,
          latestRideId: provider.currentRide?.rideId,
          currentRide: provider.selectedRide,
          resolvedRideStatus: provider.resolvedRideStatus,
          isCheckingRideStatus: provider.isCheckingRideStatus,
          canUpdateRide: provider.canUpdateRide,
          canCancelRide: provider.canCancelRide,
          isUpdating: provider.isUpdatingRide,
          isCancelling: provider.isCancellingRide,
          onSelectRide: (id) async {
            if (id == provider.selectedRide?.rideId) return;
            if (dirty.contains(tab) && !await confirmDiscard(context)) return;
            if (!mounted) return;
            mark(tab, false);
            provider.selectRide(id);
          },
          onUpdateRide: (id, data) async {
            final ok = await provider.updateCurrentRide(data);
            if (ok && context.mounted) {
              _saved(tab);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text("Cập nhật đơn thành công")),
              );
            }
            return ok;
          },
          onCancelRide: (id) async {
            final ok = await provider.cancelCurrentRide();
            if (ok && context.mounted) {
              _saved(tab);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text("Huỷ đơn thành công")),
              );
            }
          },
        );
    }
  }
}
