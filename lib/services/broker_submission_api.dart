import 'admin_session.dart';

class BrokerSubmission {
  const BrokerSubmission(this.data);
  final Map<String, dynamic> data;

  int get id => data['id'] as int;
  int get status => data['status'] as int;
  int? get brokerRideId => data['brokerRideId'] as int?;
  String get code => data['code'] as String;
  String text(String name) => data[name]?.toString() ?? '';
  num get offer => data['offerPrice'] as num;
  num get earn => data['creatorEarn'] as num;

  String get statusLabel => switch (status) {
    0 => 'Chờ duyệt',
    1 => 'Đã duyệt',
    5 => 'Đã hủy',
    6 => 'Đã từ chối',
    _ => 'Trạng thái chưa xác định',
  };
}

typedef BrokerPlace = ({String id, String label});

class BrokerSubmissionApi {
  static const path = '/api/admin/broker-ride-submissions';
  static const ridesPath = '/api/admin/mobile/broker-rides';
  static const pageSize = 20;

  static Future<Map<String, dynamic>> _get(
    String url, [
    Map<String, String>? query,
  ]) async => AdminSession.requireObject(
    await AdminSession.request('GET', url, query: query),
  );

  static Future<({List<Map<String, dynamic>> items, bool hasNext})> list({
    required int status,
    required int page,
    required bool submissions,
    Map<String, String> filters = const {},
  }) async {
    final data = await _get(submissions ? path : ridesPath, {
      ...filters,
      'status': '$status',
      'page': '$page',
      'pageSize': '$pageSize',
    });
    final items = (data['items'] as List).cast<Map<String, dynamic>>();
    return (
      items: items,
      hasNext: page * pageSize < (data['totalCount'] as int),
    );
  }

  static Future<BrokerSubmission> detail(int id) async =>
      BrokerSubmission(await _get('$path/$id'));

  static Future<Map<String, dynamic>> ride(int id, {bool regular = false}) =>
      _get(regular ? '/api/admin/mobile/rides/$id' : '$ridesPath/$id');

  static Future<List<BrokerPlace>> places(String input) async {
    final data = await _get('/api/track-asia/autocomplete', {
      'input': input,
      'size': '6',
    });
    return [
      for (final item
          in (data['data'] as List).whereType<Map<String, dynamic>>())
        if (item['placeId'] is String &&
            (item['placeId'] as String).trim().isNotEmpty)
          (id: item['placeId'] as String, label: _placeLabel(item)),
    ];
  }

  static String _placeLabel(Map<String, dynamic> item) {
    for (final value in [item['display'], item['address'], item['name']]) {
      if (value is String && value.trim().isNotEmpty) return value;
    }
    return 'Địa chỉ không có tên';
  }

  static Future<List<String>> preview(
    int id,
    BrokerPlace from,
    BrokerPlace to,
  ) async {
    final data = await _get('$path/$id/publication-preview', {
      'fromPlaceId': from.id,
      'toPlaceId': to.id,
    });
    final region = data['regionName'] as String;
    return [
      'Nhóm chung $region',
      ...((data['provinceNames'] as List).cast<String>()).map(
        (name) => 'Nhóm $name',
      ),
    ];
  }

  static Future<BrokerSubmission> decide(
    int id,
    String action,
    Map<String, dynamic> body,
  ) async => BrokerSubmission(
    AdminSession.requireObject(
      await AdminSession.request('POST', '$path/$id/$action', body: body),
    ),
  );
}
