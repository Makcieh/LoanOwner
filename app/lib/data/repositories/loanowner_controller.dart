import 'dart:async';
import 'package:flutter/material.dart';
import '../../domain/models/models.dart';
import '../../domain/services/bill_text_parser.dart';
import '../services/cloudflare_api_client.dart';
import '../services/demo_world_store.dart';
import '../services/local_storage.dart';

class LoanOwnerController extends ChangeNotifier {
  LoanOwnerController({
    CloudflareApiClient? apiClient,
    DemoWorldStore? demoStore,
    LocalStorage? storage,
    bool startAuthenticated = false,
    bool persist = false,
  })  : _api = apiClient ??
            CloudflareApiClient(
              baseUrl: const String.fromEnvironment('API_BASE_URL', defaultValue: ''),
            ),
        _demo = demoStore ?? DemoWorldStore(),
        _storage = storage ?? LocalStorage(),
        _isAuthenticated = startAuthenticated,
        _persist = persist {
    final now = DateTime.now();
    _calendarYear = now.year;
    _calendarMonth = now.month;
    _syncFromDemo();
  }

  final CloudflareApiClient _api;
  final DemoWorldStore _demo;
  final LocalStorage _storage;
  final bool _persist;

  bool _isAuthenticated;
  bool _usingLiveApi = false;
  bool _isLoading = false;
  bool _initialized = false;
  String? _errorMessage;
  ThemeMode _themeMode = ThemeMode.light;
  late int _calendarYear;
  late int _calendarMonth;
  bool _hasSavedDemoAccount = false;

  late UserProfile _user;
  late PortfolioSummary _summary;
  late List<LandPlot> _lands;
  late List<PaymentRecord> _payments;
  late CaretakersSummary _caretakersSummary;
  late List<Caretaker> _caretakers;
  late List<QuestItem> _quests;
  late List<UpgradeItem> _caretakerUpgrades;
  late List<UpgradeItem> _landmarkUpgrades;
  late List<CalendarEvent> _calendarEvents;
  late List<UpcomingDueItem> _upcomingDueDates;
  late double _dueTotalInMonth;
  late MonthlyInsights _insights;
  late List<AppNotification> _notifications;
  late NotificationPreferences _preferences;

  bool get isAuthenticated => _isAuthenticated;
  bool get usingLiveApi => _usingLiveApi;
  bool get isApiConfigured => _api.isConfigured;
  bool get isLoading => _isLoading;
  bool get initialized => _initialized;
  String? get errorMessage => _errorMessage;
  ThemeMode get themeMode => _themeMode;
  int get calendarYear => _calendarYear;
  int get calendarMonth => _calendarMonth;

  UserProfile get user => _user;
  PortfolioSummary get summary => _summary;
  List<LandPlot> get lands => List.unmodifiable(_lands);
  LandPlot? payLaterHub(String provider) {
    if (provider.trim().isEmpty) return null;
    final key = PayLaterProvider.normalize(provider).toLowerCase();
    return _lands.where((l) => l.isPayLater && l.payLaterProvider.toLowerCase() == key).firstOrNull;
  }
  List<PlanetSummary> get planets {
    final out = <PlanetSummary>[];
    for (final pt in const ['sloan', 'gloan']) {
      final matching = _lands.where((l) => l.effectivePlanetType == pt).toList();
      if (matching.isNotEmpty) {
        out.add(PlanetSummary.fromLands(pt, matching));
      }
    }
    return out;
  }

  PlanetSummary planetFor(String planetType) {
    final matching = _lands.where((l) => l.effectivePlanetType == planetType).toList();
    return PlanetSummary.fromLands(planetType, matching);
  }
  List<PaymentRecord> get payments => List.unmodifiable(_payments);
  CaretakersSummary get caretakersSummary => _caretakersSummary;
  List<Caretaker> get caretakers => List.unmodifiable(_caretakers);
  List<QuestItem> get quests => List.unmodifiable(_quests);
  List<UpgradeItem> get caretakerUpgrades => List.unmodifiable(_caretakerUpgrades);
  List<UpgradeItem> get landmarkUpgrades => List.unmodifiable(_landmarkUpgrades);
  List<CalendarEvent> get calendarEvents => List.unmodifiable(_calendarEvents);
  List<UpcomingDueItem> get upcomingDueDates => List.unmodifiable(_upcomingDueDates);
  double get dueTotalInMonth => _dueTotalInMonth;
  MonthlyInsights get insights => _insights;
  List<AppNotification> get notifications => List.unmodifiable(_notifications);
  NotificationPreferences get preferences => _preferences;
  int get unreadNotificationsCount => _notifications.where((n) => !n.isRead).length;

  Future<void> initialize() async {
    if (_initialized) return;
    _initialized = true;
    if (!_persist) return;

    final savedTheme = await _storage.loadThemeMode();
    if (savedTheme != null) {
      _themeMode = savedTheme;
    }

    if (_api.isConfigured) {
      final token = await _storage.loadAuthToken();
      if (token != null) {
        _api.token = token;
        try {
          _user = await _api.fetchMe();
          _usingLiveApi = true;
          _isAuthenticated = true;
          await refreshAll();
        } catch (_) {
          _api.token = null;
          _usingLiveApi = false;
          _isAuthenticated = false;
          await _storage.saveAuthToken(null);
        }
      }
    } else {
      final snapshot = await _storage.loadDemoSnapshot();
      if (snapshot != null && _demo.restoreSnapshot(snapshot)) {
        _hasSavedDemoAccount = true;
        _syncFromDemo();
      }
      if (!_isAuthenticated) {
        final wasSignedIn = await _storage.loadDemoAuthenticated();
        if (wasSignedIn && _hasSavedDemoAccount) {
          _isAuthenticated = true;
        }
      }
    }

    notifyListeners();
  }

  void _saveDemoIfEnabled() {
    if (!_persist || _usingLiveApi) return;
    _hasSavedDemoAccount = true;
    unawaited(_storage.saveDemoSnapshot(_demo.exportSnapshot()));
    unawaited(_storage.saveDemoAuthenticated(_isAuthenticated));
  }

  LandPlot? findLand(String id) {
    for (final land in _lands) {
      if (land.id == id) return land;
    }
    return null;
  }

  List<PaymentRecord> paymentsForLand(String landId) =>
      _payments.where((p) => p.landId == landId).toList();

  Future<Map<String, double>> spayLaterShares(LandPlot land, MonthlyBill bill) async {
    // The dashboard only loads the latest 100 transactions. Get the complete
    // payment history for a partial statement before assigning its balance.
    final history = _usingLiveApi && bill.paidAmount > 0
        ? await _api.fetchPayments(landId: land.id)
        : paymentsForLand(land.id);
    return unpaidBillShares(land, bill, history);
  }

  void toggleThemeMode() {
    _themeMode = _themeMode == ThemeMode.light ? ThemeMode.dark : ThemeMode.light;
    if (_persist) {
      unawaited(_storage.saveThemeMode(_themeMode));
    }
    notifyListeners();
  }

  void clearError() {
    if (_errorMessage == null) return;
    _errorMessage = null;
    notifyListeners();
  }

  String _friendlyError(Object e, String fallback) {
    if (e is ApiException) return e.message;
    if (e is StateError) return e.message;
    if (e is ArgumentError) return '${e.message ?? fallback}';
    return fallback;
  }

  void _syncFromDemo() {
    _demo.syncDueNotifications();
    _user = _demo.user;
    _lands = _demo.lands;
    _summary = _demo.computePortfolioSummary();
    _payments = _demo.payments;
    _caretakers = _demo.caretakers;
    _caretakersSummary = _demo.computeCaretakersSummary();
    _quests = _demo.quests;
    _caretakerUpgrades = _demo.caretakerUpgrades;
    _landmarkUpgrades = _demo.landmarkUpgrades;
    final (events, upcoming, dueTotal) = _demo.computeCalendar(
      year: _calendarYear,
      month: _calendarMonth,
    );
    _calendarEvents = events;
    _upcomingDueDates = upcoming;
    _dueTotalInMonth = dueTotal;
    _insights = _demo.computeInsights();
    _notifications = _demo.notifications;
    _preferences = _demo.preferences;
  }

  Future<bool> signIn({required String email, required String password}) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();
    try {
      if (_api.isConfigured) {
        final (token, user) = await _api.signIn(email: email, password: password);
        _user = user;
        _usingLiveApi = true;
        _isAuthenticated = true;
        if (_persist) {
          await _storage.saveAuthToken(token);
        }
        await refreshAll();
        return true;
      }

      final normalizedEmail = email.trim().toLowerCase();
      final matchesExisting =
          _hasSavedDemoAccount && _demo.user.email.toLowerCase() == normalizedEmail;
      if (!matchesExisting) {
        final localName = normalizedEmail.contains('@')
            ? normalizedEmail.split('@').first.replaceAll('.', ' ')
            : 'Loan Owner';
        _demo.reset(fullName: localName, email: normalizedEmail);
      }
      _isAuthenticated = true;
      _syncFromDemo();
      _saveDemoIfEnabled();
      return true;
    } catch (e) {
      _errorMessage = _friendlyError(e, 'Unable to sign in right now.');
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<bool> signUp({
    required String fullName,
    required String email,
    required String password,
  }) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();
    try {
      if (_api.isConfigured) {
        final (token, user) = await _api.signUp(
          fullName: fullName,
          email: email,
          password: password,
        );
        _user = user;
        _usingLiveApi = true;
        _isAuthenticated = true;
        if (_persist) {
          await _storage.saveAuthToken(token);
        }
        await refreshAll();
        return true;
      }
      _demo.reset(fullName: fullName, email: email.trim().toLowerCase());
      _isAuthenticated = true;
      _syncFromDemo();
      _saveDemoIfEnabled();
      return true;
    } catch (e) {
      _errorMessage = _friendlyError(e, 'Unable to create account.');
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  void signOut() {
    _api.token = null;
    _usingLiveApi = false;
    _isAuthenticated = false;
    _errorMessage = null;
    if (_persist) {
      unawaited(_storage.saveAuthToken(null));
      unawaited(_storage.saveDemoAuthenticated(false));
    }
    notifyListeners();
  }

  Future<void> selectCalendarMonth(int year, int month) async {
    final normalized = DateTime(year, month, 1);
    _calendarYear = normalized.year;
    _calendarMonth = normalized.month;
    if (_usingLiveApi) {
      try {
        final (events, upcoming, dueTotal) = await _api.fetchCalendar(
          year: _calendarYear,
          month: _calendarMonth,
        );
        _calendarEvents = events;
        _upcomingDueDates = upcoming;
        _dueTotalInMonth = dueTotal;
      } catch (e) {
        _errorMessage = _friendlyError(e, 'Could not load calendar month.');
      }
    } else {
      final (events, upcoming, dueTotal) = _demo.computeCalendar(
        year: _calendarYear,
        month: _calendarMonth,
      );
      _calendarEvents = events;
      _upcomingDueDates = upcoming;
      _dueTotalInMonth = dueTotal;
    }
    notifyListeners();
  }

  Future<void> refreshAll() async {
    if (!_usingLiveApi) {
      _syncFromDemo();
      notifyListeners();
      return;
    }
    try {
      final results = await Future.wait([
        _api.fetchMe(),
        _api.fetchLands(),
        _api.fetchPayments(),
        _api.fetchOwners(),
        _api.fetchQuests(),
        _api.fetchUpgrades(),
        _api.fetchCalendar(year: _calendarYear, month: _calendarMonth),
        _api.fetchInsights(),
        _api.fetchNotifications(),
      ]);
      _user = results[0] as UserProfile;
      final (summary, lands) = results[1] as (PortfolioSummary, List<LandPlot>);
      _summary = summary;
      _lands = lands;
      _payments = results[2] as List<PaymentRecord>;
      final (ctSummary, caretakers) = results[3] as (CaretakersSummary, List<Caretaker>);
      _caretakersSummary = ctSummary;
      _caretakers = caretakers;
      _quests = results[4] as List<QuestItem>;
      final (cUpgrades, lUpgrades) = results[5] as (List<UpgradeItem>, List<UpgradeItem>);
      _caretakerUpgrades = cUpgrades;
      _landmarkUpgrades = lUpgrades;
      final (calEvents, upcoming, dueTotal) =
          results[6] as (List<CalendarEvent>, List<UpcomingDueItem>, double);
      _calendarEvents = calEvents;
      _upcomingDueDates = upcoming;
      _dueTotalInMonth = dueTotal;
      _insights = results[7] as MonthlyInsights;
      final (notifs, prefs) = results[8] as (List<AppNotification>, NotificationPreferences);
      _notifications = notifs;
      _preferences = prefs;
    } catch (e) {
      _errorMessage = _friendlyError(e, 'Could not sync with Cloudflare API');
    }
    notifyListeners();
  }

  Future<LandPlot> createLand({
    required String name,
    required String purpose,
    required String category,
    String? planType,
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
    int? termMonths,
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
    required List<LandOwnerShare> owners,
  }) async {
    final resolvedPlanType = planType ??
        (category == 'savings' || structureType == 'orchard' ? 'savings' : 'loan');
    if (_usingLiveApi) {
      final created = await _api.createLand(
        name: name,
        purpose: purpose,
        category: category,
        planType: resolvedPlanType,
        planetType: planetType,
        externalLoanId: externalLoanId,
        lenderName: lenderName,
        startDate: startDate,
        protectionFeeRate: protectionFeeRate,
        protectionFeeAmount: protectionFeeAmount,
        penaltiesAmount: penaltiesAmount,
        structureType: structureType,
        totalAmount: totalAmount,
        principalAmount: principalAmount,
        termMonths: termMonths ?? 1,
        monthlyDue: monthlyDue,
        interestRate: interestRate,
        processingFeeRate: processingFeeRate,
        processingFeeMode: processingFeeMode,
        billingDay: billingDay,
        isZeroInterest: isZeroInterest,
        shippingFee: shippingFee,
        voucherDiscount: voucherDiscount,
        shopName: shopName,
        lateFeeRate: lateFeeRate,
        monthlyDueOverride: monthlyDueOverride,
        dueDate: dueDate,
        products: products,
        bills: bills,
        owners: owners
            .map((o) => {
                  'caretakerId': o.caretakerId,
                  'shareAmount': o.shareAmount,
                  'roleLabel': o.roleLabel,
                })
            .toList(),
      );
      await refreshAll();
      return created;
    }
    final created = _demo.createLand(
      name: name,
      purpose: purpose,
      category: category,
      planType: resolvedPlanType,
      planetType: planetType,
      externalLoanId: externalLoanId,
      lenderName: lenderName,
      startDate: startDate,
      protectionFeeRate: protectionFeeRate,
      protectionFeeAmount: protectionFeeAmount,
      penaltiesAmount: penaltiesAmount,
      structureType: structureType,
      totalAmount: totalAmount,
      principalAmount: principalAmount,
      termMonths: termMonths,
      monthlyDue: monthlyDue,
      interestRate: interestRate,
      processingFeeRate: processingFeeRate,
      processingFeeMode: processingFeeMode,
      billingDay: billingDay,
      isZeroInterest: isZeroInterest,
      shippingFee: shippingFee,
      voucherDiscount: voucherDiscount,
      shopName: shopName,
      lateFeeRate: lateFeeRate,
      monthlyDueOverride: monthlyDueOverride,
      dueDate: dueDate,
      products: products,
      bills: bills,
      owners: owners,
    );
    _syncFromDemo();
    _saveDemoIfEnabled();
    notifyListeners();
    return created;
  }

  Future<({bool configured, ScannerUsage? usage})?> scannerStatus() async {
    if (!_usingLiveApi) return (configured: false, usage: null);
    try {
      return await _api.fetchScannerStatus().timeout(const Duration(seconds: 5));
    } catch (_) {
      // A failed status check does not mean that scanning is disabled.
      return null;
    }
  }

  Future<ScannedBillResult> scanBill({
    String providerHint = 'spaylater',
    String? rawText,
    List<({String base64, String mimeType})> images = const [],
    Future<void>? cancelScan,
    void Function(double)? onUpload,
  }) async {
    if (images.isNotEmpty) {
      if (!_usingLiveApi) {
        throw const ApiException(
          'Automatic image scanning requires connecting to your Cloudflare Workers API with GEMINI_API_KEY configured. You can use Paste Bill Text right now for instant offline parsing!',
        );
      }
      return _api.parseBillRemote(
        providerHint: providerHint,
        rawText: rawText,
        images: images,
        cancelScan: cancelScan,
        onUpload: onUpload,
      );
    }
    final trimmed = (rawText ?? '').trim();
    if (trimmed.isEmpty) {
      throw const ApiException('Paste bill text or upload a screenshot to scan.');
    }
    if (_usingLiveApi) {
      try {
        return await _api.parseBillRemote(providerHint: providerHint, rawText: trimmed, cancelScan: cancelScan);
      } catch (error) {
        if (providerHint == 'tiktok' && error is ApiException && error.statusCode == 422) rethrow;
        return BillTextParser.parse(trimmed, providerHint: providerHint);
      }
    }
    return BillTextParser.parse(trimmed, providerHint: providerHint);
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
    if (_usingLiveApi) {
      final land = await _api.importScannedBill(
        landId: landId,
        landName: landName,
        provider: provider,
        billingDay: billingDay,
        replaceExisting: replaceExisting,
        items: items,
        bills: bills,
        loans: loans,
      );
      await refreshAll();
      return land;
    }
    final land = _demo.importScannedBill(
      landId: landId,
      landName: landName,
      provider: provider,
      billingDay: billingDay,
      replaceExisting: replaceExisting,
      items: items,
      bills: bills,
      loans: loans,
    );
    _syncFromDemo();
    _saveDemoIfEnabled();
    notifyListeners();
    return land;
  }

  Future<LandPlot> upsertMonthlyBill(String landId, MonthlyBill bill) async {
    if (_usingLiveApi) {
      final updated = await _api.upsertMonthlyBill(landId, bill);
      await refreshAll();
      return updated;
    }
    final updated = _demo.upsertMonthlyBill(landId, bill);
    _syncFromDemo();
    _saveDemoIfEnabled();
    notifyListeners();
    return updated;
  }

  Future<LandPlot> deleteMonthlyBill(String landId, String billId) async {
    if (_usingLiveApi) {
      final updated = await _api.deleteMonthlyBill(landId, billId);
      await refreshAll();
      return updated;
    }
    final updated = _demo.deleteMonthlyBill(landId, billId);
    _syncFromDemo();
    _saveDemoIfEnabled();
    notifyListeners();
    return updated;
  }

  Future<LandPlot> updateLand(
    String landId, {
    String? name,
    String? purpose,
    String? planType,
    String? structureType,
    double? totalAmount,
    double? principalAmount,
    int? termMonths,
    double? monthlyDue,
    double? interestRate,
    double? processingFeeRate,
    String? processingFeeMode,
    int? billingDay,
    bool? isZeroInterest,
    double? shippingFee,
    double? voucherDiscount,
    String? shopName,
    double? lateFeeRate,
    bool? monthlyDueOverride,
    String? dueDate,
  }) async {
    if (_usingLiveApi) {
      final updated = await _api.updateLand(landId, {
        'name': ?name,
        'purpose': ?purpose,
        'planType': ?planType,
        'structureType': ?structureType,
        'totalAmount': ?totalAmount,
        'principalAmount': ?principalAmount,
        'termMonths': ?termMonths,
        'monthlyDue': ?monthlyDue,
        'interestRate': ?interestRate,
        'processingFeeRate': ?processingFeeRate,
        'processingFeeMode': ?processingFeeMode,
        'billingDay': ?billingDay,
        'isZeroInterest': ?isZeroInterest,
        'shippingFee': ?shippingFee,
        'voucherDiscount': ?voucherDiscount,
        'shopName': ?shopName,
        'lateFeeRate': ?lateFeeRate,
        'monthlyDueOverride': ?monthlyDueOverride,
        'dueDate': ?dueDate,
      });
      await refreshAll();
      return updated;
    }
    final updated = _demo.updateLand(
      landId,
      name: name,
      purpose: purpose,
      planType: planType,
      structureType: structureType,
      totalAmount: totalAmount,
      principalAmount: principalAmount,
      termMonths: termMonths,
      monthlyDue: monthlyDue,
      interestRate: interestRate,
      processingFeeRate: processingFeeRate,
      processingFeeMode: processingFeeMode,
      billingDay: billingDay,
      isZeroInterest: isZeroInterest,
      shippingFee: shippingFee,
      voucherDiscount: voucherDiscount,
      shopName: shopName,
      lateFeeRate: lateFeeRate,
      monthlyDueOverride: monthlyDueOverride,
      dueDate: dueDate,
    );
    _syncFromDemo();
    _saveDemoIfEnabled();
    notifyListeners();
    return updated;
  }

  Future<void> deleteLand(String landId) async {
    if (_usingLiveApi) {
      await _api.deleteLand(landId);
      await refreshAll();
      return;
    }
    _demo.deleteLand(landId);
    _syncFromDemo();
    _saveDemoIfEnabled();
    notifyListeners();
  }

  Future<LandPlot> addProductToLand(String landId, LandProduct product) async {
    if (_usingLiveApi) {
      final updated = await _api.addProductToLand(landId, product);
      await refreshAll();
      return updated;
    }
    final updated = _demo.addProductToLand(landId, product);
    _syncFromDemo();
    _saveDemoIfEnabled();
    notifyListeners();
    return updated;
  }

  Future<LandPlot> deleteProductFromLand(String landId, String productId) async {
    if (_usingLiveApi) {
      final updated = await _api.deleteProductFromLand(landId, productId);
      await refreshAll();
      return updated;
    }
    final updated = _demo.deleteProductFromLand(landId, productId);
    _syncFromDemo();
    _saveDemoIfEnabled();
    notifyListeners();
    return updated;
  }

  Future<(LandPlot, int, bool)> logPayment({
    required String landId,
    String? caretakerId,
    required double amount,
    required String method,
    String referenceNote = '',
    String? billMonth,
    Map<String, double>? ownerPayments,
  }) async {
    if (_usingLiveApi) {
      final res = await _api.logPayment(
        landId: landId,
        caretakerId: caretakerId,
        amount: amount,
        method: method,
        referenceNote: referenceNote,
        billMonth: billMonth,
        ownerPayments: ownerPayments,
      );
      await refreshAll();
      final land = LandPlot.fromJson(res['land'] as Map<String, dynamic>);
      final wp = res['worldProgress'] as Map<String, dynamic>;
      return (
        land,
        (wp['xpEarned'] as num).toInt(),
        wp['stageUpgraded'] as bool? ?? false,
      );
    }
    final result = _demo.logPayment(
      landId: landId,
      caretakerId: caretakerId,
      amount: amount,
      method: method,
      referenceNote: referenceNote,
      billMonth: billMonth,
      ownerPayments: ownerPayments,
    );
    _syncFromDemo();
    _saveDemoIfEnabled();
    notifyListeners();
    return result;
  }

  Future<void> deletePayment(String paymentId) async {
    if (_usingLiveApi) {
      await _api.deletePayment(paymentId);
      await refreshAll();
      return;
    }
    _demo.deletePayment(paymentId);
    _syncFromDemo();
    _saveDemoIfEnabled();
    notifyListeners();
  }

  Future<Caretaker> inviteCaretaker(
    String name, {
    String roleTitle = 'Co-owner',
    String avatarKey = 'gardener',
    String colorTone = 'secondary',
  }) async {
    if (_usingLiveApi) {
      final ct = await _api.inviteOwner(
        name: name,
        roleTitle: roleTitle,
        avatarKey: avatarKey,
        colorTone: colorTone,
      );
      await refreshAll();
      return ct;
    }
    final ct = _demo.inviteCaretaker(
      name,
      roleTitle: roleTitle,
      avatarKey: avatarKey,
      colorTone: colorTone,
    );
    _syncFromDemo();
    _saveDemoIfEnabled();
    notifyListeners();
    return ct;
  }

  Future<void> updateCaretaker(
    String caretakerId, {
    String? name,
    String? roleTitle,
    String? avatarKey,
    String? colorTone,
  }) async {
    if (_usingLiveApi) {
      await _api.updateOwner(
        caretakerId,
        name: name,
        roleTitle: roleTitle,
        avatarKey: avatarKey,
        colorTone: colorTone,
      );
      await refreshAll();
      return;
    }
    _demo.updateCaretaker(
      caretakerId,
      name: name,
      roleTitle: roleTitle,
      avatarKey: avatarKey,
      colorTone: colorTone,
    );
    _syncFromDemo();
    _saveDemoIfEnabled();
    notifyListeners();
  }

  Future<void> deleteCaretaker(String caretakerId) async {
    if (_usingLiveApi) {
      await _api.deleteOwner(caretakerId);
      await refreshAll();
      return;
    }
    _demo.deleteCaretaker(caretakerId);
    _syncFromDemo();
    _saveDemoIfEnabled();
    notifyListeners();
  }

  Future<void> setLoanOwner(String landId, String caretakerId) async {
    if (_usingLiveApi) {
      await _api.setLoanOwner(landId, caretakerId);
      await refreshAll();
      return;
    }
    _demo.setLoanOwner(landId, caretakerId);
    _syncFromDemo();
    _saveDemoIfEnabled();
    notifyListeners();
  }

  Future<void> assignOwnerToLand(String landId, Caretaker caretaker, double shareAmount) async {
    if (_usingLiveApi) {
      await _api.assignOwnerToLand(
        landId: landId,
        caretakerId: caretaker.id,
        shareAmount: shareAmount,
      );
      await refreshAll();
      return;
    }
    _demo.assignOwnerToLand(landId, caretaker, shareAmount);
    _syncFromDemo();
    _saveDemoIfEnabled();
    notifyListeners();
  }

  Future<void> removeOwnerFromLand(String landId, String caretakerId) async {
    if (_usingLiveApi) {
      await _api.removeOwnerFromLand(landId: landId, caretakerId: caretakerId);
      await refreshAll();
      return;
    }
    _demo.removeOwnerFromLand(landId, caretakerId);
    _syncFromDemo();
    _saveDemoIfEnabled();
    notifyListeners();
  }

  Future<int> claimQuest(String questId) async {
    if (_usingLiveApi) {
      final quest = _quests.firstWhere((q) => q.id == questId);
      await _api.claimQuest(questId);
      await refreshAll();
      return quest.xpReward;
    }
    final xp = _demo.claimQuest(questId);
    _syncFromDemo();
    _saveDemoIfEnabled();
    notifyListeners();
    return xp;
  }

  Future<bool> unlockUpgrade(String upgradeId) async {
    if (_usingLiveApi) {
      try {
        await _api.unlockUpgrade(upgradeId);
        await refreshAll();
        return true;
      } catch (e) {
        _errorMessage = _friendlyError(e, 'Unable to unlock upgrade');
        notifyListeners();
        return false;
      }
    }
    final ok = _demo.unlockUpgrade(upgradeId);
    _syncFromDemo();
    _saveDemoIfEnabled();
    notifyListeners();
    return ok;
  }

  Future<void> equipUpgrade(String upgradeId) async {
    if (_usingLiveApi) {
      await _api.equipUpgrade(upgradeId);
      await refreshAll();
      return;
    }
    _demo.equipUpgrade(upgradeId);
    _syncFromDemo();
    _saveDemoIfEnabled();
    notifyListeners();
  }

  Future<void> markAllNotificationsRead() async {
    if (_usingLiveApi) {
      await _api.markAllNotificationsRead();
      await refreshAll();
      return;
    }
    _demo.markAllNotificationsRead();
    _syncFromDemo();
    _saveDemoIfEnabled();
    notifyListeners();
  }

  Future<void> markNotificationRead(String id) async {
    if (_usingLiveApi) {
      await _api.markNotificationRead(id);
      await refreshAll();
      return;
    }
    _demo.markNotificationRead(id);
    _syncFromDemo();
    _saveDemoIfEnabled();
    notifyListeners();
  }

  Future<void> updatePreferences(NotificationPreferences next) async {
    if (_usingLiveApi) {
      _preferences = await _api.updateNotificationPreferences(next);
      if (next.notifyDue3Days) {
        await refreshAll();
        return;
      }
      notifyListeners();
      return;
    }
    _demo.updatePreferences(next);
    _syncFromDemo();
    _saveDemoIfEnabled();
    notifyListeners();
  }
}

class LoanOwnerScope extends InheritedNotifier<LoanOwnerController> {
  const LoanOwnerScope({
    super.key,
    required LoanOwnerController controller,
    required super.child,
  }) : super(notifier: controller);

  static LoanOwnerController of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<LoanOwnerScope>();
    assert(scope != null, 'No LoanOwnerScope found in context');
    return scope!.notifier!;
  }
}
