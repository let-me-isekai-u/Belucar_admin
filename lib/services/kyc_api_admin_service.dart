import 'dart:convert';

import 'package:http/http.dart' as http;
import 'admin_session.dart';

class KycApiAdminService {
  static const _brokerRidesPath = '/api/admin/broker-rides';

  static Future<http.Response> getPendingApprovalBrokerRides({
    int page = 1,
    int pageSize = 20,
    Map<String, String> filters = const {},
  }) => AdminSession.request(
    'GET',
    '$_brokerRidesPath/pending-approval',
    query: {...filters, 'page': '$page', 'pageSize': '$pageSize'},
  );

  static Future<http.Response> getBrokerRideDetail({
    required int brokerRideId,
  }) => AdminSession.request('GET', '$_brokerRidesPath/$brokerRideId');

  static Future<http.Response> approveBrokerRide({
    required int brokerRideId,
    String? key,
  }) => AdminSession.request(
    'POST',
    '$_brokerRidesPath/$brokerRideId/approve',
    key: key ?? AdminSession.commandKey(),
  );

  static Future<http.Response> rejectBrokerRide({
    required int brokerRideId,
    required String reason,
    String? key,
  }) => AdminSession.request(
    'POST',
    '$_brokerRidesPath/$brokerRideId/reject',
    body: {'reason': reason.trim()},
    key: key ?? AdminSession.commandKey(),
  );

  static String extractErrorMessage(
    http.Response response, {
    String fallback = 'Có lỗi xảy ra, vui lòng thử lại.',
  }) {
    if (response.body.trim().isEmpty) {
      return fallback;
    }

    try {
      final dynamic decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is! Map<String, dynamic>) {
        return fallback;
      }

      final directMessage = _firstNonEmptyString(<dynamic>[
        decoded['message'],
        decoded['error'],
        decoded['title'],
      ]);
      if (directMessage != null) {
        return directMessage;
      }

      final dynamic data = decoded['data'];
      if (data is Map<String, dynamic>) {
        final dataMessage = _firstNonEmptyString(<dynamic>[
          data['message'],
          data['error'],
          data['title'],
        ]);
        if (dataMessage != null) {
          return dataMessage;
        }
      }

      final dynamic errors = decoded['errors'];
      if (errors is List && errors.isNotEmpty) {
        return errors.first.toString();
      }
      if (errors is Map<String, dynamic> && errors.isNotEmpty) {
        final firstValue = errors.values.first;
        if (firstValue is List && firstValue.isNotEmpty) {
          return firstValue.first.toString();
        }
        return firstValue.toString();
      }
    } catch (_) {
      return fallback;
    }

    return fallback;
  }

  static String? _firstNonEmptyString(List<dynamic> values) {
    for (final value in values) {
      final text = value?.toString().trim() ?? '';
      if (text.isNotEmpty) {
        return text;
      }
    }
    return null;
  }
}
