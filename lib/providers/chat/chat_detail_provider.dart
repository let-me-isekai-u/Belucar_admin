import 'dart:convert';
import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../models/chat/chat_conversation_dto.dart';
import '../../models/chat/chat_message_dto.dart';
import '../../models/chat/chat_message_page_dto.dart';
import '../../models/chat/chat_ride_card_dto.dart';
import '../../services/api_chat_service.dart';
import '../../services/admin_session.dart';
import '../../services/signalr_service.dart';
import 'chat_detail_tab.dart';
import '../../services/api_origin.dart';

class ChatDetailProvider extends ChangeNotifier {
  final _intent = CommandIntent();
  final _creation = CommandIntent();
  static const String _chatHubUrl = '$apiOrigin/hubs/chat';
  static const String _joinConversationMethod = 'JoinConversation';
  static const String _newMessageEventName = 'chat.message.created';
  static const String _conversationChangedEventName =
      'chat.conversation.changed';

  final String token;
  final ChatConversationDto conversation;
  final SignalRService _signalRService = SignalRService();

  ChatDetailProvider({required this.token, required this.conversation});

  /// ================= STATE =================
  ChatDetailTab _currentTab = ChatDetailTab.text;
  ChatDetailTab get currentTab => _currentTab;

  final List<ChatMessageDto> _messages = [];
  List<ChatMessageDto> get messages => List.unmodifiable(_messages);

  final List<ChatRideCardDto> _rides = [];
  List<ChatRideCardDto> get rides => List.unmodifiable(_rides);

  ChatRideCardDto? _currentRide;
  ChatRideCardDto? get currentRide => _currentRide;

  int? _selectedRideId;
  ChatRideCardDto? get selectedRide {
    if (_selectedRideId != null) {
      for (final ride in _rides) {
        if (ride.rideId == _selectedRideId) return ride;
      }
    }
    return _currentRide;
  }

  bool _isInitialLoading = false;
  bool get isInitialLoading => _isInitialLoading;

  bool _isLoadingMore = false;
  bool get isLoadingMore => _isLoadingMore;

  bool _isSendingMessage = false;
  bool get isSendingMessage => _isSendingMessage;

  bool _isCreatingRide = false;
  bool get isCreatingRide => _isCreatingRide;

  bool _isUpdatingRide = false;
  bool get isUpdatingRide => _isUpdatingRide;

  bool _isCancellingRide = false;
  bool get isCancellingRide => _isCancellingRide;

  bool _isMarkingRead = false;
  bool get isMarkingRead => _isMarkingRead;

  bool _isCheckingRideStatus = false;
  bool get isCheckingRideStatus => _isCheckingRideStatus;
  bool _isRealtimeConnecting = false;
  bool get isRealtimeConnecting => _isRealtimeConnecting;
  bool _isRealtimeConnected = false;
  bool get isRealtimeConnected => _isRealtimeConnected;

  bool _hasMore = false;
  bool get hasMore => _hasMore;

  int? _nextBeforeMessageId;
  int? get nextBeforeMessageId => _nextBeforeMessageId;

  String? _errorMessage;
  String? get errorMessage => _errorMessage;
  bool _hasRegisteredRealtimeListeners = false;
  bool _hasRegisteredRealtimeLifecycleListeners = false;
  bool _isSyncingRealtimeSnapshot = false;
  bool _isDisposed = false;
  Timer? _snapshotPollingTimer;

  bool get hasMessages => _messages.isNotEmpty;

  int get conversationId => conversation.id;

  /// Trạng thái ride đã được đối soát lại từ 2 API admin list
  int? _resolvedRideStatus;
  int? get resolvedRideStatus => _resolvedRideStatus;
  final Map<int, int> _resolvedRideStatuses = {};
  Map<int, int> get resolvedRideStatuses =>
      Map.unmodifiable(_resolvedRideStatuses);

  void safeNotify() {
    if (!_isDisposed) {
      notifyListeners();
    }
  }

  /// Ride active theo rule backend thực tế hiện tại chỉ cần:
  /// - status 1: pending
  /// - status 5: cancelled
  ///
  /// nhưng vẫn giữ fallback từ currentRide nếu chưa resolve được
  bool get hasActiveRide {
    for (final ride in _rides) {
      final status = _resolvedRideStatuses[ride.rideId] ?? ride.status;
      if (status == 1) return true;
    }
    return false;
  }

  bool get canCreateRide {
    /// Admin được phép tạo nhiều đơn trong cùng một conversation.
    /// _currentRide chỉ còn dùng để hiển thị/điều chỉnh đơn gần nhất
    /// ở tab "Đơn hiện tại", không dùng để khóa tab "Tạo đơn".
    return true;
  }

  bool get canUpdateRide {
    final ride = selectedRide;
    if (ride == null) return false;

    final status = _resolvedRideStatuses[ride.rideId];
    return !_isCheckingRideStatus && isSelectedRideLatest && status == 1;
  }

  bool get canCancelRide {
    final ride = selectedRide;
    if (ride == null) return false;

    final status = _resolvedRideStatuses[ride.rideId];
    return !_isCheckingRideStatus && status == 1;
  }

  bool get isSelectedRideLatest {
    final ride = selectedRide;
    final latestRide = _currentRide;
    if (ride == null || latestRide == null) return false;
    return ride.rideId == latestRide.rideId;
  }

  void selectRide(int rideId) {
    final exists = _rides.any((ride) => ride.rideId == rideId);
    if (!exists || _selectedRideId == rideId) return;

    _selectedRideId = rideId;
    _syncSelectedRideResolvedStatus();
    safeNotify();
  }

  /// ================= TAB =================
  void setTab(ChatDetailTab tab) {
    if (_currentTab == tab) return;
    _currentTab = tab;
    safeNotify();
  }

  /// ================= INIT =================
  Future<void> initialize() async {
    _errorMessage = null;
    _isInitialLoading = true;
    safeNotify();

    try {
      _startSnapshotPolling();

      final page = await ApiChatService.getMessages(
        token,
        conversation.id,
        take: 30,
      );

      _replaceMessages(page);
      _updateCurrentRideFromMessages();

      await _refreshResolvedRideStatus();

      if (_isDisposed) return;

      _isInitialLoading = false;
      safeNotify();

      await markAsRead();
      if (_isDisposed) return;
      await _connectRealtime();
    } catch (e) {
      _isInitialLoading = false;
      _errorMessage = e.toString();
      safeNotify();
    }
  }

  /// ================= LOAD MESSAGES =================
  Future<void> refreshMessages({bool silent = false}) async {
    if (!silent) {
      _errorMessage = null;
      safeNotify();
    }

    try {
      final previousLastMessageId = _messages.isNotEmpty
          ? _messages.last.id
          : null;

      final page = await ApiChatService.getMessages(
        token,
        conversation.id,
        take: 30,
      );

      _replaceMessages(page);
      _updateCurrentRideFromMessages();

      await _refreshResolvedRideStatus();

      final latestLastMessageId = _messages.isNotEmpty
          ? _messages.last.id
          : null;

      if (latestLastMessageId != null &&
          latestLastMessageId != previousLastMessageId) {
        await markAsRead(silent: true);
      }

      if (!silent) {
        safeNotify();
      } else if (!_isDisposed) {
        safeNotify();
      }
    } catch (e) {
      if (!silent) {
        _errorMessage = e.toString();
        safeNotify();
      }
    }
  }

  Future<void> loadMoreMessages() async {
    if (_isLoadingMore || !_hasMore || _nextBeforeMessageId == null) return;

    _isLoadingMore = true;
    _errorMessage = null;
    safeNotify();

    try {
      final page = await ApiChatService.getMessages(
        token,
        conversation.id,
        beforeMessageId: _nextBeforeMessageId,
        take: 30,
      );

      final existingIds = _messages.map((message) => message.id).toSet();
      final olderItems = page.items
          .where((message) => !existingIds.contains(message.id))
          .toList();

      _messages.insertAll(0, olderItems);

      _hasMore = page.hasMore;
      _nextBeforeMessageId = page.nextBeforeMessageId;

      _updateCurrentRideFromMessages();

      await _refreshResolvedRideStatus();

      _isLoadingMore = false;
      safeNotify();
    } catch (e) {
      _isLoadingMore = false;
      _errorMessage = e.toString();
      safeNotify();
    }
  }

  /// ================= SEND MESSAGE =================
  Future<bool> sendTextMessage(String content) async {
    final text = content.trim();
    if (text.isEmpty) return false;
    if (_isSendingMessage) return false;

    _isSendingMessage = true;
    _errorMessage = null;
    safeNotify();

    try {
      await ApiChatService.sendMessage(token, conversation.id, text);

      await refreshMessages();

      _isSendingMessage = false;
      safeNotify();
      return true;
    } catch (e) {
      _isSendingMessage = false;
      _errorMessage = e.toString();
      safeNotify();
      return false;
    }
  }

  /// ================= CREATE RIDE =================
  Future<bool> createRide(Map<String, dynamic> body) async {
    if (_isCreatingRide) return false;

    _isCreatingRide = true;
    _errorMessage = null;
    safeNotify();

    try {
      await ApiChatService.createRide(
        token,
        conversation.id,
        body,
        key: _creation.key('create:${conversation.id}', body),
      );
      _creation.complete();

      await refreshMessages();
      _selectedRideId = _currentRide?.rideId;
      _syncSelectedRideResolvedStatus();

      setTab(ChatDetailTab.updateOrder);

      _isCreatingRide = false;
      safeNotify();
      return true;
    } catch (e) {
      _isCreatingRide = false;
      _errorMessage = e.toString();
      safeNotify();
      return false;
    }
  }

  /// ================= UPDATE RIDE =================
  Future<bool> updateCurrentRide(Map<String, dynamic> body) async {
    final ride = selectedRide;
    if (ride == null) {
      _errorMessage = "Không tìm thấy đơn để cập nhật";
      safeNotify();
      return false;
    }

    if (_isUpdatingRide) return false;

    _isUpdatingRide = true;
    _errorMessage = null;
    safeNotify();

    try {
      await ApiChatService.updateRide(
        token,
        ride.rideId,
        body,
        key: _intent.key('edit:${ride.rideId}', body),
      );
      _intent.complete();

      await refreshMessages();

      setTab(ChatDetailTab.updateOrder);

      _isUpdatingRide = false;
      safeNotify();
      return true;
    } catch (e) {
      _isUpdatingRide = false;
      _errorMessage = e.toString();
      safeNotify();
      return false;
    }
  }

  /// ================= CANCEL RIDE =================
  Future<bool> cancelCurrentRide() async {
    final ride = selectedRide;
    if (ride == null) {
      _errorMessage = "Không tìm thấy đơn để huỷ";
      safeNotify();
      return false;
    }

    if (_isCancellingRide) return false;

    _isCancellingRide = true;
    _errorMessage = null;
    safeNotify();

    try {
      await ApiChatService.cancelRide(
        token,
        ride.rideId,
        key: _intent.key('cancel:${ride.rideId}'),
      );
      _intent.complete();

      /// refresh messages trước
      await refreshMessages();

      /// nếu đã hủy rồi thì vẫn để ở tab update để user nhìn thấy thông tin,
      /// hoặc bạn có thể chuyển về text nếu muốn
      setTab(ChatDetailTab.updateOrder);

      _isCancellingRide = false;
      safeNotify();
      return true;
    } catch (e) {
      _isCancellingRide = false;
      _errorMessage = e.toString();
      safeNotify();
      return false;
    }
  }

  /// ================= MARK READ =================
  Future<void> markAsRead({bool silent = false}) async {
    if (_isMarkingRead) return;

    _isMarkingRead = true;
    if (!silent) {
      safeNotify();
    }

    try {
      await ApiChatService.markAsRead(token, conversation.id);
    } catch (_) {
      /// không block UI nếu mark read lỗi
    } finally {
      _isMarkingRead = false;
      if (!silent) {
        safeNotify();
      }
    }
  }

  /// ================= HELPERS =================
  void clearError() {
    _errorMessage = null;
    safeNotify();
  }

  void _replaceMessages(ChatMessagePageDto page) {
    // A latest-page refresh must not discard previously loaded history.
    if (_messages.isNotEmpty &&
        page.items.isNotEmpty &&
        _messages.last.id > page.items.last.id) {
      return;
    }
    if (_messages.isNotEmpty &&
        page.items.isNotEmpty &&
        _messages.last.id >= page.items.first.id &&
        _messages.first.id < page.items.first.id) {
      _messages.removeWhere(
        (m) => m.id >= page.items.first.id && m.id <= page.items.last.id,
      );
      _messages.addAll(page.items);
      _messages.sort((a, b) => a.id.compareTo(b.id));
      return;
    }
    _messages
      ..clear()
      ..addAll(page.items);

    _hasMore = page.hasMore;
    _nextBeforeMessageId = page.nextBeforeMessageId;
  }

  void _addIncomingMessage(ChatMessageDto incoming) {
    if (incoming.conversationId != conversation.id) {
      return;
    }

    final exists = _messages.any((m) => m.id == incoming.id);
    if (exists) return;

    final ordered = _messages.isEmpty || _messages.last.id < incoming.id;
    _messages.add(incoming);
    if (!ordered) {
      _messages.sort((a, b) => a.id.compareTo(b.id));
    }
    if (incoming.messageType == 3 || incoming.messageType == 4) {
      _updateCurrentRideFromMessages();
    }
    safeNotify();
  }

  Future<void> _connectRealtime() async {
    if (_isDisposed || _isRealtimeConnected || _isRealtimeConnecting) return;

    _isRealtimeConnecting = true;
    safeNotify();

    try {
      _signalRService.ensureConnection(hubUrl: _chatHubUrl, accessToken: token);

      if (!_hasRegisteredRealtimeLifecycleListeners) {
        _registerRealtimeLifecycleListeners();
        _hasRegisteredRealtimeLifecycleListeners = true;
      }

      if (!_hasRegisteredRealtimeListeners) {
        _registerRealtimeListeners();
        _hasRegisteredRealtimeListeners = true;
      }

      await _signalRService.connect(hubUrl: _chatHubUrl, accessToken: token);

      if (_isDisposed) {
        await _signalRService.disconnect();
        return;
      }

      await _signalRService.invoke(
        _joinConversationMethod,
        args: [conversation.id],
      );

      _isRealtimeConnected = true;
      _isRealtimeConnecting = false;
      safeNotify();
    } catch (e) {
      _isRealtimeConnected = false;
      _isRealtimeConnecting = false;
      debugPrint('Không kết nối được chat trực tiếp.');
      safeNotify();
    }
  }

  void _registerRealtimeLifecycleListeners() {
    _signalRService.onReconnecting(({error}) {
      _isRealtimeConnected = false;
      _isRealtimeConnecting = true;
      safeNotify();
    });

    _signalRService.onReconnected(({connectionId}) async {
      if (_isDisposed) return;
      try {
        await _signalRService.invoke(
          _joinConversationMethod,
          args: [conversation.id],
        );
        _isRealtimeConnected = true;
        _isRealtimeConnecting = false;
        safeNotify();

        await refreshMessages(silent: true);
      } catch (e) {
        _isRealtimeConnected = false;
        _isRealtimeConnecting = false;
        debugPrint('Không thể nối lại chat trực tiếp.');
        safeNotify();
      }
    });

    _signalRService.onClose(({error}) {
      _isRealtimeConnected = false;
      _isRealtimeConnecting = false;
      safeNotify();
    });
  }

  void _registerRealtimeListeners() {
    _signalRService.off(_newMessageEventName);
    _signalRService.off(_conversationChangedEventName);

    _signalRService.on(_newMessageEventName, (arguments) async {
      if (_isDisposed || arguments == null || arguments.isEmpty) return;

      final raw = arguments.first;
      final parsedMessage = _tryParseRealtimeMessage(raw);

      if (parsedMessage == null) {
        await _syncRealtimeSnapshot();
        return;
      }

      _addIncomingMessage(parsedMessage);

      if (parsedMessage.messageType == 3 || parsedMessage.messageType == 4) {
        await _refreshResolvedRideStatus();
      }

      if (parsedMessage.conversationId == conversation.id) {
        await markAsRead();
      }
    });

    _signalRService.on(_conversationChangedEventName, (arguments) async {
      if (_isDisposed) return;
      await _syncRealtimeSnapshot();
    });
  }

  ChatMessageDto? _tryParseRealtimeMessage(dynamic raw) {
    dynamic decoded = raw;

    if (decoded is String) {
      try {
        decoded = jsonDecode(decoded);
      } catch (_) {
        return null;
      }
    }

    if (decoded is! Map) return null;

    final rootMap = Map<String, dynamic>.from(decoded);
    final candidates = <Map<String, dynamic>>[
      rootMap,
      if (rootMap['data'] is Map)
        Map<String, dynamic>.from(rootMap['data'] as Map),
      if (rootMap['message'] is Map)
        Map<String, dynamic>.from(rootMap['message'] as Map),
    ];

    for (final candidate in candidates) {
      try {
        final message = ChatMessageDto.fromJson(candidate);
        if (message.id > 0 && message.conversationId > 0) {
          return message;
        }
      } catch (_) {}
    }

    return null;
  }

  Future<void> _syncRealtimeSnapshot() async {
    if (_isDisposed || _isSyncingRealtimeSnapshot) return;

    _isSyncingRealtimeSnapshot = true;
    try {
      await refreshMessages(silent: true);
    } finally {
      _isSyncingRealtimeSnapshot = false;
    }
  }

  void _startSnapshotPolling() {
    _snapshotPollingTimer?.cancel();
    _snapshotPollingTimer = Timer.periodic(const Duration(seconds: 3), (
      timer,
    ) async {
      // SignalR delivers updates. Keep a periodic reconciliation for missed events.
      if ((_isRealtimeConnected && timer.tick % 10 != 0) ||
          _isDisposed ||
          _isInitialLoading ||
          _isLoadingMore ||
          _isSendingMessage ||
          _isCreatingRide ||
          _isUpdatingRide ||
          _isCancellingRide ||
          _isSyncingRealtimeSnapshot) {
        return;
      }

      await _syncRealtimeSnapshot();
    });
  }

  Future<void> disconnectRealtime() async {
    try {
      _signalRService.off(_newMessageEventName);
      _signalRService.off(_conversationChangedEventName);
      await _signalRService.disconnect();
    } catch (_) {}

    _hasRegisteredRealtimeListeners = false;
    _hasRegisteredRealtimeLifecycleListeners = false;
    _isRealtimeConnected = false;
    _isRealtimeConnecting = false;
    safeNotify();
  }

  void _updateCurrentRideFromMessages() {
    _rides
      ..clear()
      ..addAll(_extractRides(_messages));
    _currentRide = _rides.isNotEmpty ? _rides.first : null;

    if (_selectedRideId == null ||
        !_rides.any((ride) => ride.rideId == _selectedRideId)) {
      _selectedRideId = _currentRide?.rideId;
    }

    _syncSelectedRideResolvedStatus();
  }

  List<ChatRideCardDto> _extractRides(List<ChatMessageDto> messages) {
    final extracted = <ChatRideCardDto>[];
    final seenRideIds = <int>{};

    for (final message in messages.reversed) {
      if ((message.messageType == 3 || message.messageType == 4) &&
          message.ride != null) {
        final ride = message.ride!;
        if (ride.rideId <= 0 || seenRideIds.contains(ride.rideId)) {
          continue;
        }
        seenRideIds.add(ride.rideId);
        extracted.add(ride);
      }
    }

    return extracted;
  }

  int _statusRequest = 0;
  Future<void> _refreshResolvedRideStatus() async {
    final request = ++_statusRequest;
    if (_rides.isEmpty) {
      _isCheckingRideStatus = false;
      _resolvedRideStatuses.clear();
      _resolvedRideStatus = null;
      return;
    }

    _isCheckingRideStatus = true;
    safeNotify();

    try {
      final resolvedStatuses = await ApiChatService.rideStatuses(
        conversation.id,
      );
      if (_isDisposed || request != _statusRequest) return;
      _resolvedRideStatuses
        ..clear()
        ..addAll(resolvedStatuses);
      _syncSelectedRideResolvedStatus();
    } catch (_) {
      if (_isDisposed || request != _statusRequest) return;
      _resolvedRideStatuses.clear();
      _syncSelectedRideResolvedStatus();
    } finally {
      if (request == _statusRequest) {
        _isCheckingRideStatus = false;
        safeNotify();
      }
    }
  }

  void _syncSelectedRideResolvedStatus() {
    final ride = selectedRide;
    if (ride == null) {
      _resolvedRideStatus = null;
      return;
    }

    _resolvedRideStatus = _resolvedRideStatuses[ride.rideId] ?? ride.status;
  }

  @override
  void dispose() {
    _isDisposed = true;
    _snapshotPollingTimer?.cancel();
    disconnectRealtime();
    super.dispose();
  }
}
