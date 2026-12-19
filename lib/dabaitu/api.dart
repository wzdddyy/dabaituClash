import 'package:dio/dio.dart';
import 'package:dabaitu_clash/common/common.dart';
import 'package:dabaitu_clash/dabaitu/device.dart';
import 'package:dabaitu_clash/dabaitu/pow.dart';

const dabaituApiBase = String.fromEnvironment(
  'DABAITU_API_BASE',
  defaultValue: 'https://dabaitu.org',
);

class DaBaiTuApiException implements Exception {
  final String message;
  final int? statusCode;

  const DaBaiTuApiException(this.message, {this.statusCode});

  @override
  String toString() => message;
}

class DaBaiTuApi {
  String? token;

  Dio get _dio => request.dio;

  Map<String, String> _headers({bool auth = true}) {
    return {
      'Accept': 'application/json',
      'Content-Type': 'application/json',
      ...daBaiTuDeviceHeaders(),
      if (auth && token != null && token!.isNotEmpty)
        'Authorization': 'Bearer $token',
    };
  }

  Future<dynamic> _send(Future<Response<dynamic>> Function() call) async {
    try {
      final response = await call();
      return response.data;
    } on DioException catch (error) {
      final data = error.response?.data;
      String? message;
      if (data is Map && data['detail'] != null) {
        final detail = data['detail'];
        message = detail is String ? detail : detail.toString();
      } else if (data is String && data.isNotEmpty && data.length < 300) {
        message = data;
      }
      if (message == null || message.isEmpty) {
        final status = error.response?.statusCode;
        message = status != null ? '请求失败（$status），请稍后重试' : '网络连接异常，请检查网络后重试';
      }
      throw DaBaiTuApiException(
        message,
        statusCode: error.response?.statusCode,
      );
    }
  }

  Future<Map<String, dynamic>> _map(Future<dynamic> future) async {
    final data = await future;
    if (data is Map) {
      return data.cast<String, dynamic>();
    }
    throw const DaBaiTuApiException('服务器返回数据格式异常');
  }

  Future<List<Map<String, dynamic>>> _list(Future<dynamic> future) async {
    final data = await future;
    if (data is List) {
      return [
        for (final item in data)
          if (item is Map) item.cast<String, dynamic>(),
      ];
    }
    throw const DaBaiTuApiException('服务器返回数据格式异常');
  }

  /// 登录人机验证（Code of PoW）：获取挑战并计算结果，换取一次性验证 token。
  Future<String> solveLoginCaptcha() async {
    final challenge = await _map(
      _send(
        () => _dio.post(
          '$dabaituApiBase/api/v1/captcha/challenge',
          options: Options(headers: _headers(auth: false)),
          data: const <String, dynamic>{},
        ),
      ),
    );
    final solutions = await solveChallengeAsync(challenge);
    final redeemed = await _map(
      _send(
        () => _dio.post(
          '$dabaituApiBase/api/v1/captcha/redeem',
          options: Options(headers: _headers(auth: false)),
          data: {'token': challenge['token'], 'solutions': solutions},
        ),
      ),
    );
    if (redeemed['success'] != true) {
      throw DaBaiTuApiException(
        (redeemed['message'] as String?) ?? '人机验证失败，请重试',
      );
    }
    return redeemed['token'] as String;
  }

  Future<Map<String, dynamic>> login({
    required String email,
    required String password,
    bool remember = true,
  }) async {
    final captchaToken = await solveLoginCaptcha();
    return _map(
      _send(
        () => _dio.post(
          '$dabaituApiBase/api/v1/auth/login',
          options: Options(headers: _headers(auth: false)),
          data: {
            'username': email,
            'password': password,
            'remember': remember,
            'captcha_token': captchaToken,
          },
        ),
      ),
    );
  }

  Future<Map<String, dynamic>> arithmeticCaptcha() => _map(
    _send(
      () => _dio.get(
        '$dabaituApiBase/api/v1/auth/captcha',
        options: Options(headers: _headers(auth: false)),
      ),
    ),
  );

  int solveArithmetic(String question) {
    final expression = question
        .split('=')
        .first
        .trim()
        .replaceAll('×', '*')
        .replaceAll('x', '*')
        .replaceAll('X', '*');
    final match = RegExp(r'(\d+)\s*([+*\-])\s*(\d+)').firstMatch(expression);
    if (match == null) {
      throw const DaBaiTuApiException('人机验证题目解析失败，请重试');
    }
    final a = int.parse(match.group(1)!);
    final b = int.parse(match.group(3)!);
    return switch (match.group(2)!) {
      '+' => a + b,
      '-' => a - b,
      _ => a * b,
    };
  }

  Future<Map<String, dynamic>> register({
    required String email,
    required String password,
    String? ref,
  }) async {
    final captcha = await arithmeticCaptcha();
    final answer = solveArithmetic(captcha['question'] as String? ?? '');
    return _map(
      _send(
        () => _dio.post(
          '$dabaituApiBase/api/v1/auth/register',
          options: Options(headers: _headers(auth: false)),
          data: {
            'email': email,
            'password': password,
            'captcha': captcha['captcha'],
            'captcha_answer': answer,
            if (ref != null && ref.trim().isNotEmpty) 'ref': ref.trim(),
          },
        ),
      ),
    );
  }

  Future<void> logout() async {
    await _send(
      () => _dio.post(
        '$dabaituApiBase/api/v1/auth/logout',
        options: Options(headers: _headers()),
        data: const <String, dynamic>{},
      ),
    );
  }

  Future<Map<String, dynamic>> me() => _map(
    _send(
      () => _dio.get(
        '$dabaituApiBase/api/v1/auth/me',
        options: Options(headers: _headers()),
      ),
    ),
  );

  Future<Map<String, dynamic>> subscription() => _map(
    _send(
      () => _dio.get(
        '$dabaituApiBase/api/v1/me/subscription',
        options: Options(headers: _headers()),
      ),
    ),
  );

  Future<Map<String, dynamic>> subscriptionVersion() => _map(
    _send(
      () => _dio.get(
        '$dabaituApiBase/api/v1/me/subscription/version',
        options: Options(headers: _headers()),
      ),
    ),
  );

  Future<Map<String, dynamic>> adminAlerts() => _map(
    _send(
      () => _dio.get(
        '$dabaituApiBase/api/v1/me/admin-alerts',
        options: Options(headers: _headers()),
      ),
    ),
  );

  Future<void> ackAdminAlerts(List<String> keys) async {
    if (keys.isEmpty) return;
    await _send(
      () => _dio.post(
        '$dabaituApiBase/api/v1/me/admin-alerts/ack',
        options: Options(headers: _headers()),
        data: {'keys': keys},
      ),
    );
  }

  Future<Map<String, dynamic>> reportUsage({
    required int bytes,
    int? orderId,
  }) => _map(
    _send(
      () => _dio.post(
        '$dabaituApiBase/api/v1/me/usage',
        options: Options(headers: _headers()),
        data: {'bytes': bytes, if (orderId != null) 'order_id': orderId},
      ),
    ),
  );

  Future<List<Map<String, dynamic>>> plans() => _list(
    _send(
      () => _dio.get(
        '$dabaituApiBase/api/v1/plans',
        options: Options(headers: _headers(auth: false)),
      ),
    ),
  );

  Future<List<Map<String, dynamic>>> announcements() => _list(
    _send(
      () => _dio.get(
        '$dabaituApiBase/api/v1/announcements',
        options: Options(headers: _headers(auth: false)),
      ),
    ),
  );

  Future<List<Map<String, dynamic>>> orders() => _list(
    _send(
      () => _dio.get(
        '$dabaituApiBase/api/v1/orders',
        options: Options(headers: _headers()),
      ),
    ),
  );

  Future<List<Map<String, dynamic>>> consultations() => _list(
    _send(
      () => _dio.get(
        '$dabaituApiBase/api/v1/consultations',
        options: Options(headers: _headers()),
      ),
    ),
  );

  Future<Map<String, dynamic>> createConsultation({
    required String title,
    required String content,
  }) => _map(
    _send(
      () => _dio.post(
        '$dabaituApiBase/api/v1/consultations',
        options: Options(headers: _headers()),
        data: {'title': title, 'content': content},
      ),
    ),
  );

  Future<void> deleteConsultation(int id) async {
    await _send(
      () => _dio.delete(
        '$dabaituApiBase/api/v1/consultations/$id',
        options: Options(headers: _headers()),
      ),
    );
  }

  Future<Map<String, dynamic>> adminConsultations({
    int page = 1,
    int pageSize = 50,
    String? status,
  }) => _map(
    _send(
      () => _dio.get(
        '$dabaituApiBase/api/v1/me/admin-consultations',
        options: Options(headers: _headers()),
        queryParameters: {
          'page': page,
          'page_size': pageSize,
          if (status != null && status.isNotEmpty) 'status_filter': status,
        },
      ),
    ),
  );

  Future<Map<String, dynamic>> replyConsultation(int id, String reply) => _map(
    _send(
      () => _dio.post(
        '$dabaituApiBase/api/v1/me/admin-consultations/$id/reply',
        options: Options(headers: _headers()),
        data: {'reply': reply},
      ),
    ),
  );

  Future<Map<String, dynamic>> createOrder({
    required int planId,
    String? billingCycle,
    bool useCommission = false,
  }) => _map(
    _send(
      () => _dio.post(
        '$dabaituApiBase/api/v1/orders',
        options: Options(headers: _headers()),
        data: {
          'plan_id': planId,
          if (billingCycle != null) 'billing_cycle': billingCycle,
          'use_commission': useCommission,
        },
      ),
    ),
  );

  Future<Map<String, dynamic>> renewOrder({
    required int orderId,
    required String billingCycle,
    bool useCommission = false,
  }) => _map(
    _send(
      () => _dio.post(
        '$dabaituApiBase/api/v1/orders/$orderId/renew',
        options: Options(headers: _headers()),
        data: {'billing_cycle': billingCycle, 'use_commission': useCommission},
      ),
    ),
  );

  Future<Map<String, dynamic>> upgradeOrder({
    required int orderId,
    required int planId,
    bool useCommission = false,
  }) => _map(
    _send(
      () => _dio.post(
        '$dabaituApiBase/api/v1/orders/$orderId/upgrade',
        options: Options(headers: _headers()),
        data: {'plan_id': planId, 'use_commission': useCommission},
      ),
    ),
  );

  Future<Map<String, dynamic>> downgradeOrder({
    required int orderId,
    required int planId,
  }) => _map(
    _send(
      () => _dio.post(
        '$dabaituApiBase/api/v1/orders/$orderId/downgrade',
        options: Options(headers: _headers()),
        data: {'plan_id': planId},
      ),
    ),
  );

  Future<Map<String, dynamic>> createPayment(int orderId) => _map(
    _send(
      () => _dio.post(
        '$dabaituApiBase/api/v1/orders/$orderId/pay',
        options: Options(headers: _headers()),
        data: const <String, dynamic>{},
      ),
    ),
  );

  Future<Map<String, dynamic>> startPayment({
    required String orderNo,
    required String payToken,
    required String channel,
  }) => _map(
    _send(
      () => _dio.post(
        '$dabaituApiBase/api/v1/payments/start',
        options: Options(headers: _headers(auth: false)),
        data: {
          'order_no': orderNo,
          'token': payToken,
          'channel': channel,
          'client': 'app',
        },
      ),
    ),
  );

  Future<Map<String, dynamic>> paymentOrder({
    required String orderNo,
    required String payToken,
  }) => _map(
    _send(
      () => _dio.get(
        '$dabaituApiBase/api/v1/payments/order/$orderNo',
        queryParameters: {'t': payToken},
        options: Options(headers: _headers(auth: false)),
      ),
    ),
  );

  Future<void> cancelOrder(int orderId) async {
    await _send(
      () => _dio.delete(
        '$dabaituApiBase/api/v1/orders/$orderId',
        options: Options(headers: _headers()),
      ),
    );
  }

  Future<Map<String, dynamic>> setRegion(String? region) => _map(
    _send(
      () => _dio.post(
        '$dabaituApiBase/api/v1/me/region',
        options: Options(headers: _headers()),
        data: {'region': region},
      ),
    ),
  );

  Future<Map<String, dynamic>> referral() => _map(
    _send(
      () => _dio.get(
        '$dabaituApiBase/api/v1/me/referral',
        options: Options(headers: _headers()),
      ),
    ),
  );

  Future<Map<String, dynamic>> withdraw({
    required int amountCents,
    required String qrImage,
  }) => _map(
    _send(
      () => _dio.post(
        '$dabaituApiBase/api/v1/me/referral/withdraw',
        options: Options(headers: _headers()),
        data: {'amount_cents': amountCents, 'qr_image': qrImage},
      ),
    ),
  );

  Future<Map<String, dynamic>> devices() => _map(
    _send(
      () => _dio.get(
        '$dabaituApiBase/api/v1/me/devices',
        options: Options(headers: _headers()),
      ),
    ),
  );

  Future<void> removeDevice(String deviceId) async {
    await _send(
      () => _dio.delete(
        '$dabaituApiBase/api/v1/me/devices/${Uri.encodeComponent(deviceId)}',
        options: Options(headers: _headers()),
      ),
    );
  }

  Future<Map<String, dynamic>> paymentReady() => _map(
    _send(
      () => _dio.get(
        '$dabaituApiBase/api/v1/payments/ready',
        options: Options(headers: _headers(auth: false)),
      ),
    ),
  );
}
