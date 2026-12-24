import '../models/chat/chat_conversation_dto.dart';
import '../models/chat/chat_message_page_dto.dart';
import '../models/chat/chat_ride_card_dto.dart';
import 'admin_session.dart';

class ApiChatService {
  static Future<dynamic> _call(
    String method,
    String path, {
    Map<String, dynamic>? body,
    Map<String, String>? query,
    String? key,
  }) async {
    final response = await AdminSession.request(
      method,
      '/api/chat/admin/$path',
      body: body,
      query: query,
      key: key,
    );
    return AdminSession.requireObject(response)['data'];
  }

  static Future<List<ChatConversationDto>> getConversations(
    String token,
  ) async {
    final rows = await _call('GET', 'conversations') as List;
    return rows.map((e) => ChatConversationDto.fromJson(e)).toList();
  }

  static Future<ChatMessagePageDto> getMessages(
    String token,
    int conversationId, {
    int? beforeMessageId,
    int take = 30,
  }) async => ChatMessagePageDto.fromJson(
    await _call(
      'GET',
      'conversations/$conversationId/messages',
      query: {
        if (beforeMessageId != null) 'beforeMessageId': '$beforeMessageId',
        'take': '$take',
      },
    ),
  );

  static Future<Map<int, int>> rideStatuses(int conversation) async {
    final data = await _call(
      'GET',
      'conversations/$conversation/rides',
      query: {'pageSize': '100'},
    );
    return {
      for (final row in data['items'] as List)
        row['rideId'] as int: row['status'] as int,
    };
  }

  static Future<void> sendMessage(String token, int id, String content) async {
    await _call(
      'POST',
      'conversations/$id/messages',
      body: {'content': content},
    );
  }

  static Future<ChatRideCardDto> createRide(
    String token,
    int id,
    Map<String, dynamic> body, {
    required String key,
  }) async => ChatRideCardDto.fromJson(
    await _call('POST', 'conversations/$id/create-ride', body: body, key: key),
  );

  static Future<ChatRideCardDto> updateRide(
    String token,
    int id,
    Map<String, dynamic> body, {
    required String key,
  }) async => ChatRideCardDto.fromJson(
    await _call('PUT', 'rides/$id', body: body, key: key),
  );

  static Future<ChatRideCardDto> cancelRide(
    String token,
    int id, {
    required String key,
  }) async => ChatRideCardDto.fromJson(
    await _call('PUT', 'rides/$id/cancel', body: {}, key: key),
  );

  static Future<void> markAsRead(String token, int id) async {
    await _call('POST', 'conversations/$id/mark-read');
  }
}
