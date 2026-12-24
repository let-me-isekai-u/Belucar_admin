import 'dart:convert';
import '../admin_session.dart';
import 'package:http/http.dart' as http;

import '../../../models/role_1/ride_detail.dart';
import '../api_origin.dart';

class RideDetailRole1Service {
  static const String baseUrl = "$apiOrigin/api";

  static Future<http.Response> getRideDetailRole1({
    required String accessToken,
    required int rideId,
    required int rideSource,
  }) async {
    final url = Uri.parse("$baseUrl/AdminApi/rides/$rideId/$rideSource");

    return AdminSession.request('GET', url.path);
  }

  static Future<RideDetail> getRideDetailRole1Item({
    required String accessToken,
    required int rideId,
    required int rideSource,
  }) async {
    final response = await getRideDetailRole1(
      accessToken: accessToken,
      rideId: rideId,
      rideSource: rideSource,
    );

    if (response.statusCode != 200) {
      throw Exception("Không thể tải chi tiết chuyến: ${response.statusCode}");
    }

    final decoded = jsonDecode(response.body);

    if (decoded is Map<String, dynamic>) {
      final dynamic data = decoded['data'];

      if (data is Map<String, dynamic>) {
        return RideDetail.fromJson(data);
      }
    }

    throw Exception("Dữ liệu chi tiết chuyến không hợp lệ");
  }
}
