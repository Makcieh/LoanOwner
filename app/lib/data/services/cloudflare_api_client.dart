import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import '../../domain/models/models.dart';
import '../../ui/core/utils/formatters.dart';
import 'scan_upload.dart' if (dart.library.js_interop) 'scan_upload_web.dart';

class ScannerUsage {
  const ScannerUsage({
    required this.dailyLimit, required this.minuteLimit, required this.requests,
    required this.resetAt, required this.startedAt, required this.retryAfterSeconds,
  });

  final int dailyLimit;
  final int minuteLimit;
  final int requests;
  final DateTime resetAt;
  final DateTime? startedAt;
  final int retryAfterSeconds;

  static ScannerUsage? fromJson(dynamic data) {
    if (data is! Map<String, dynamic>) return null;
    return ScannerUsage(
      dailyLimit: data['dailyLimit'] as int,
      minuteLimit: data['minuteLimit'] as int,
      requests: data['requests'] as int,
      resetAt: DateTime.fromMillisecondsSinceEpoch(data['resetAt'] as int),
      startedAt: data['startedAt'] == null ? null : DateTime.fromMillisecondsSinceEpoch(data['startedAt'] as int),
      retryAfterSeconds: data['retryAfterSeconds'] as int? ?? 0,
    );
  }
}

class ApiException implements Exception {
  const ApiException(this.message, {this.statusCode, this.usage});

  final String message;
  final int? statusCode;
  final ScannerUsage? usage;

  @override
  String toString() => 'ApiException($statusCode): $message';
}

class CloudflareApiClient {
  CloudflareApiClient({
    required this.baseUrl,
    http.Client? httpClient,
  }) : _client = httpClient ?? http.Client();

  final String baseUrl;
  final http.Client _client;
  String? token;

  bool get isConfigured => baseUrl.trim().isNotEmpty;

  Uri _uri(String path, [Map<String, String>? query]) {
    final cleanBase = baseUrl.endsWith('/') ? baseUrl.substring(0, baseUrl.length - 1) : baseUrl;
    final uri = Uri.parse('$cleanBase$path');
    return query == null ? uri : uri.replace(queryParameters: query);
  }

  Map<String, String> _headers({bool withJson = false}) {
    final headers = <String, String>{
      'Accept': 'application/json',
    };
    if (withJson) {
      headers['Content-Type'] = 'application/json; charset=UTF-8';
    }
    if (token != null && token!.isNotEmpty) {
      headers['Authorization'] = 'Bearer $token';
    }
    return headers;
  }

  Map<String, dynamic> _decodeResponse(http.Response response) {
    Map<String, dynamic> decoded = <String, dynamic>{};
    if (response.body.isNotEmpty) {
      try {
        final raw = jsonDecode(response.body);
        if (raw is Map<String, dynamic>) {
          decoded = raw;
        }
      } catch (_) {
        if (response.statusCode < 200 || response.statusCode >= 300) {
          throw ApiException(
            'Server returned an unexpected response (${response.statusCode})',
            statusCode: response.statusCode,
          );
        }
      }
    }

    if (response.statusCode >= 200 && response.statusCode < 300) {
      return decoded;
    }
    final errMsg = decoded['error'] as String? ?? 'Request failed (${response.statusCode})';
    throw ApiException(errMsg, statusCode: response.statusCode, usage: ScannerUsage.fromJson(decoded['usage']));
  }

  Future<(String, UserProfile)> signIn({required String email, required String password}) async {
    final res = await _client.post(
      _uri('/api/auth/signin'),
      headers: _headers(withJson: true),
      body: jsonEncode({'email': email, 'password': password}),
    );
    final data = _decodeResponse(res);
    final authToken = data['token'] as String;
    token = authToken;
    return (authToken, UserProfile.fromJson(data['user'] as Map<String, dynamic>));
  }

  Future<(String, UserProfile)> signUp({
    required String fullName,
    required String email,
    required String password,
  }) async {
    final res = await _client.post(
      _uri('/api/auth/signup'),
      headers: _headers(withJson: true),
      body: jsonEncode({'fullName': fullName, 'email': email, 'password': password}),
    );
    final data = _decodeResponse(res);
    final authToken = data['token'] as String;
    token = authToken;
    return (authToken, UserProfile.fromJson(data['user'] as Map<String, dynamic>));
  }

  Future<UserProfile> fetchMe() async {
    final res = await _client.get(_uri('/api/auth/me'), headers: _headers());
    final data = _decodeResponse(res);
    return UserProfile.fromJson(data['user'] as Map<String, dynamic>);
  }

  Future<(PortfolioSummary, List<LandPlot>)> fetchLands() async {
    final res = await _client.get(_uri('/api/lands'), headers: _headers());
    final data = _decodeResponse(res);
    final summary = PortfolioSummary.fromJson(data['summary'] as Map<String, dynamic>);
    final lands = (data['lands'] as List<dynamic>)
        .whereType<Map<String, dynamic>>()
        .map(LandPlot.fromJson)
        .toList();
    return (summary, lands);
  }

  Future<LandPlot> createLand({
    required String name,
    required String purpose,
    required String category,
    String planType = 'loan',
    String? planetType,
    String externalLoanId = '',
    String lenderName = '',
    String startDate = '',
    double protectionFeeRate = 0,
    double protectionFeeAmount = 0,
    double penaltiesAmount = 0,
    required String structureType,
    required double totalAmount,
    double? principalAmount,
    int termMonths = 1,
    double? monthlyDue,
    double interestRate = 0,
    double processingFeeRate = 0,
    String processingFeeMode = 'none',
    int? billingDay,
    bool isZeroInterest = false,
    double shippingFee = 0,
    double voucherDiscount = 0,
    String shopName = '',
    double lateFeeRate = 0,
    bool monthlyDueOverride = false,
    required String dueDate,
    required List<LandProduct> products,
    List<MonthlyBill> bills = const [],
    required List<Map<String, dynamic>> owners,
  }) async {
    final res = await _client.post(
      _uri('/api/lands'),
      headers: _headers(withJson: true),
      body: jsonEncode({
        'name': name,
        'purpose': purpose,
        'category': category,
        'planType': planType,
        'planetType': ?planetType,
        'externalLoanId': externalLoanId,
        'lenderName': lenderName,
        'startDate': startDate,
        'protectionFeeRate': protectionFeeRate,
        'protectionFeeAmount': roundPesos(protectionFeeAmount),
        'penaltiesAmount': roundPesos(penaltiesAmount),
        'structureType': structureType,
        'totalAmount': roundPesos(totalAmount),
        'principalAmount': roundPesos(principalAmount ?? totalAmount),
        'termMonths': termMonths,
        if (monthlyDue != null) 'monthlyDue': roundPesos(monthlyDue),
        'interestRate': interestRate,
        'processingFeeRate': processingFeeRate,
        'processingFeeMode': processingFeeMode,
        'billingDay': ?billingDay,
        'isZeroInterest': isZeroInterest,
        'shippingFee': roundPesos(shippingFee),
        'voucherDiscount': roundPesos(voucherDiscount),
        'shopName': shopName,
        'lateFeeRate': lateFeeRate,
        'monthlyDueOverride': monthlyDueOverride,
        'dueDate': dueDate,
        'products': products.map((p) => p.toApiJson()).toList(),
        'bills': bills.map((b) => b.toApiJson()).toList(),
        'owners': owners,
      }),
    );
    final data = _decodeResponse(res);
    return LandPlot.fromJson(data['land'] as Map<String, dynamic>);
  }

  Future<LandPlot> importScannedBill({
    String? landId,
    String? landName,
    required String provider,
    required int billingDay,
    bool replaceExisting = false,
    required List<LandProduct> items,
    required List<MonthlyBill> bills,
    List<ScannedLoanSummary> loans = const [],
  }) async {
    final res = await _client.post(
      _uri('/api/lands/import-bill'),
      headers: _headers(withJson: true),
      body: jsonEncode({
        'landId': ?landId,
        'landName': ?landName,
        'provider': provider,
        'billingDay': billingDay,
        'replaceExisting': replaceExisting,
        'items': items.map((p) => p.toApiJson()).toList(),
        'bills': bills.map((b) => b.toApiJson()).toList(),
        if (loans.isNotEmpty) 'loans': loans.map((l) => l.toApiJson()).toList(),
      }),
    );
    final data = _decodeResponse(res);
    return LandPlot.fromJson(data['land'] as Map<String, dynamic>);
  }

  Future<LandPlot> upsertMonthlyBill(String landId, MonthlyBill bill) async {
    final res = await _client.post(
      _uri('/api/lands/$landId/bills'),
      headers: _headers(withJson: true),
      body: jsonEncode(bill.toApiJson()),
    );
    final data = _decodeResponse(res);
    return LandPlot.fromJson(data['land'] as Map<String, dynamic>);
  }

  Future<LandPlot> deleteMonthlyBill(String landId, String billId) async {
    final res = await _client.delete(
      _uri('/api/lands/$landId/bills/$billId'),
      headers: _headers(),
    );
    final data = _decodeResponse(res);
    return LandPlot.fromJson(data['land'] as Map<String, dynamic>);
  }

  Future<({bool configured, ScannerUsage? usage})> fetchScannerStatus() async {
    final res = await _client.get(_uri('/api/scanner/status'), headers: _headers());
    final data = _decodeResponse(res);
    return (configured: data['visionConfigured'] as bool? ?? false, usage: ScannerUsage.fromJson(data['usage']));
  }

  Future<ScannedBillResult> parseBillRemote({
    String providerHint = 'spaylater',
    String? rawText,
    List<({String base64, String mimeType})> images = const [],
    Future<void>? cancelScan,
    void Function(double)? onUpload,
  }) async {
    final abort = Completer<void>();
    void stopRequest() {
      if (!abort.isCompleted) abort.complete();
    }
    cancelScan?.then((_) => stopRequest());
    final request = http.AbortableRequest(
      'POST',
      _uri('/api/scanner/parse-bill'),
      abortTrigger: abort.future,
    )
      ..headers.addAll(_headers(withJson: true))
      ..body = jsonEncode({
        'providerHint': providerHint,
        if (rawText != null && rawText.trim().isNotEmpty) 'rawText': rawText,
        if (images.isNotEmpty)
          'images': images
              .map((img) => {'base64': img.base64, 'mimeType': img.mimeType})
              .toList(),
      });
    // Include upload and response streaming. Pasted text can fall back to the
    // on-device parser immediately if the server is slow.
    final timeout = images.isEmpty
        ? const Duration(seconds: 5)
        : Duration(seconds: providerHint == 'gloan' ? 35 : 65);
    final pending = images.isNotEmpty && onUpload != null
        ? sendScan(_client, request, onUpload)
        : _client.send(request).then(http.Response.fromStream);
    final res = await pending.timeout(
      timeout,
      onTimeout: () {
        stopRequest();
        throw ApiException(
          providerHint == 'tiktok'
              ? 'The scan took too long. Your screenshots are still selected. Retry on a stronger connection or use Paste text.'
              : 'Scanning timed out. Retry with one cropped screenshot or use Paste Bill Text.',
          statusCode: 504,
        );
      },
    );
    final data = _decodeResponse(res);
    final result = ScannedBillResult.fromJson(
      data['result'] as Map<String, dynamic>,
      source: data['source'] as String? ?? 'gemini-vision',
    );
    if (images.isNotEmpty && providerHint == 'gloan' && result.loans.isEmpty) {
      throw const ApiException(
        'No GLoan account found. Include the due date, Total Amount Due, Amount Paid and Payment Schedule.',
      );
    }
    return result;
  }

  Future<LandPlot> updateLand(
    String landId,
    Map<String, dynamic> patch,
  ) async {
    final res = await _client.patch(
      _uri('/api/lands/$landId'),
      headers: _headers(withJson: true),
      body: jsonEncode(patch),
    );
    final data = _decodeResponse(res);
    return LandPlot.fromJson(data['land'] as Map<String, dynamic>);
  }

  Future<void> deleteLand(String landId) async {
    final res = await _client.delete(_uri('/api/lands/$landId'), headers: _headers());
    _decodeResponse(res);
  }

  Future<LandPlot> addProductToLand(String landId, LandProduct product) async {
    final res = await _client.post(
      _uri('/api/lands/$landId/products'),
      headers: _headers(withJson: true),
      body: jsonEncode(product.toApiJson()),
    );
    final data = _decodeResponse(res);
    return LandPlot.fromJson(data['land'] as Map<String, dynamic>);
  }

  Future<LandPlot> deleteProductFromLand(String landId, String productId) async {
    final res = await _client.delete(
      _uri('/api/lands/$landId/products/$productId'),
      headers: _headers(),
    );
    final data = _decodeResponse(res);
    return LandPlot.fromJson(data['land'] as Map<String, dynamic>);
  }

  Future<List<PaymentRecord>> fetchPayments({String? landId}) async {
    final res = await _client.get(
      _uri('/api/payments', landId == null ? null : {'landId': landId}),
      headers: _headers(),
    );
    final data = _decodeResponse(res);
    return (data['payments'] as List<dynamic>)
        .whereType<Map<String, dynamic>>()
        .map(PaymentRecord.fromJson)
        .toList();
  }

  Future<Map<String, dynamic>> logPayment({
    required String landId,
    String? caretakerId,
    required double amount,
    required String method,
    required String referenceNote,
    String? billMonth,
    Map<String, double>? ownerPayments,
  }) async {
    final res = await _client.post(
      _uri('/api/payments'),
      headers: _headers(withJson: true),
      body: jsonEncode({
        'landId': landId,
        'caretakerId': ?caretakerId,
        'amount': roundPesos(amount),
        'method': method,
        'referenceNote': referenceNote,
        if (billMonth != null && billMonth.isNotEmpty) 'billMonth': billMonth,
        'ownerPayments': ?ownerPayments,
      }),
    );
    return _decodeResponse(res);
  }

  Future<void> deletePayment(String paymentId) async {
    final res = await _client.delete(_uri('/api/payments/$paymentId'), headers: _headers());
    _decodeResponse(res);
  }

  Future<(CaretakersSummary, List<Caretaker>)> fetchOwners() async {
    final res = await _client.get(_uri('/api/owners'), headers: _headers());
    final data = _decodeResponse(res);
    return (
      CaretakersSummary.fromJson(data['summary'] as Map<String, dynamic>),
      (data['caretakers'] as List<dynamic>)
          .whereType<Map<String, dynamic>>()
          .map(Caretaker.fromJson)
          .toList(),
    );
  }

  Future<Caretaker> inviteOwner({
    required String name,
    String roleTitle = 'Co-owner',
    String avatarKey = 'gardener',
    String colorTone = 'secondary',
  }) async {
    final res = await _client.post(
      _uri('/api/owners'),
      headers: _headers(withJson: true),
      body: jsonEncode({
        'name': name,
        'roleTitle': roleTitle,
        'avatarKey': avatarKey,
        'colorTone': colorTone,
      }),
    );
    final data = _decodeResponse(res);
    return Caretaker.fromJson(data['caretaker'] as Map<String, dynamic>);
  }

  Future<void> updateOwner(
    String caretakerId, {
    String? name,
    String? roleTitle,
    String? avatarKey,
    String? colorTone,
  }) async {
    final res = await _client.patch(
      _uri('/api/owners/$caretakerId'),
      headers: _headers(withJson: true),
      body: jsonEncode({
        'name': ?name,
        'roleTitle': ?roleTitle,
        'avatarKey': ?avatarKey,
        'colorTone': ?colorTone,
      }),
    );
    _decodeResponse(res);
  }

  Future<void> deleteOwner(String caretakerId) async {
    final res = await _client.delete(_uri('/api/owners/$caretakerId'), headers: _headers());
    _decodeResponse(res);
  }

  Future<void> setLoanOwner(String landId, String caretakerId) async {
    final res = await _client.post(
      _uri('/api/lands/$landId/loan-owner'),
      headers: _headers(withJson: true),
      body: jsonEncode({'caretakerId': caretakerId}),
    );
    _decodeResponse(res);
  }

  Future<void> assignOwnerToLand({
    required String landId,
    required String caretakerId,
    required double shareAmount,
  }) async {
    final res = await _client.post(
      _uri('/api/lands/$landId/owners'),
      headers: _headers(withJson: true),
      body: jsonEncode({
        'caretakerId': caretakerId,
        'shareAmount': roundPesos(shareAmount),
      }),
    );
    _decodeResponse(res);
  }

  Future<void> removeOwnerFromLand({
    required String landId,
    required String caretakerId,
  }) async {
    final res = await _client.delete(
      _uri('/api/lands/$landId/owners/$caretakerId'),
      headers: _headers(),
    );
    _decodeResponse(res);
  }

  Future<List<QuestItem>> fetchQuests() async {
    final res = await _client.get(_uri('/api/quests'), headers: _headers());
    final data = _decodeResponse(res);
    return (data['quests'] as List<dynamic>)
        .whereType<Map<String, dynamic>>()
        .map(QuestItem.fromJson)
        .toList();
  }

  Future<void> claimQuest(String questId) async {
    final res = await _client.post(_uri('/api/quests/$questId/claim'), headers: _headers());
    _decodeResponse(res);
  }

  Future<(List<UpgradeItem>, List<UpgradeItem>)> fetchUpgrades() async {
    final res = await _client.get(_uri('/api/upgrades'), headers: _headers());
    final data = _decodeResponse(res);
    final caretakers = (data['caretakers'] as List<dynamic>)
        .whereType<Map<String, dynamic>>()
        .map(UpgradeItem.fromJson)
        .toList();
    final landmarks = (data['landmarks'] as List<dynamic>)
        .whereType<Map<String, dynamic>>()
        .map(UpgradeItem.fromJson)
        .toList();
    return (caretakers, landmarks);
  }

  Future<void> unlockUpgrade(String upgradeId) async {
    final res = await _client.post(_uri('/api/upgrades/$upgradeId/unlock'), headers: _headers());
    _decodeResponse(res);
  }

  Future<void> equipUpgrade(String upgradeId) async {
    final res = await _client.post(_uri('/api/upgrades/$upgradeId/equip'), headers: _headers());
    _decodeResponse(res);
  }

  Future<(List<CalendarEvent>, List<UpcomingDueItem>, double)> fetchCalendar({
    int? year,
    int? month,
  }) async {
    final now = DateTime.now();
    final y = year ?? now.year;
    final m = month ?? now.month;
    final res = await _client.get(
      _uri('/api/calendar', {'year': '$y', 'month': '$m'}),
      headers: _headers(),
    );
    final data = _decodeResponse(res);
    final events = (data['events'] as List<dynamic>)
        .whereType<Map<String, dynamic>>()
        .map(CalendarEvent.fromJson)
        .toList();
    final upcoming = (data['upcomingDueDates'] as List<dynamic>)
        .whereType<Map<String, dynamic>>()
        .map(UpcomingDueItem.fromJson)
        .toList();
    final dueTotal = roundPesos((data['dueTotalInMonth'] as num?) ?? 0);
    return (events, upcoming, dueTotal);
  }

  Future<MonthlyInsights> fetchInsights() async {
    final res = await _client.get(_uri('/api/insights'), headers: _headers());
    final data = _decodeResponse(res);
    return MonthlyInsights.fromJson(data);
  }

  Future<(List<AppNotification>, NotificationPreferences)> fetchNotifications() async {
    final res = await _client.get(_uri('/api/notifications'), headers: _headers());
    final data = _decodeResponse(res);
    final list = (data['notifications'] as List<dynamic>)
        .whereType<Map<String, dynamic>>()
        .map(AppNotification.fromJson)
        .toList();
    final prefs = NotificationPreferences.fromJson(
      data['preferences'] as Map<String, dynamic>? ?? const {},
    );
    return (list, prefs);
  }

  Future<void> markAllNotificationsRead() async {
    final res = await _client.post(_uri('/api/notifications/read-all'), headers: _headers());
    _decodeResponse(res);
  }

  Future<void> markNotificationRead(String id) async {
    final res = await _client.patch(_uri('/api/notifications/$id/read'), headers: _headers());
    _decodeResponse(res);
  }

  Future<NotificationPreferences> updateNotificationPreferences(NotificationPreferences prefs) async {
    final res = await _client.patch(
      _uri('/api/notifications/preferences'),
      headers: _headers(withJson: true),
      body: jsonEncode({
        'notifyDue3Days': prefs.notifyDue3Days,
        'notifyCoOwnerNudge': prefs.notifyCoOwnerNudge,
        'notifyWeeklyStreak': prefs.notifyWeeklyStreak,
        'systemNotificationsEnabled': prefs.systemNotificationsEnabled,
      }),
    );
    final data = _decodeResponse(res);
    return NotificationPreferences.fromJson(data['preferences'] as Map<String, dynamic>);
  }
}
