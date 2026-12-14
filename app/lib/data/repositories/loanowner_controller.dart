import 'package:flutter/material.dart';
import '../../domain/models/models.dart';
import '../services/cloudflare_api_client.dart';
import '../services/demo_world_store.dart';

class LoanOwnerController extends ChangeNotifier {
  LoanOwnerController({
    CloudflareApiClient? apiClient,
    DemoWorldStore? demoStore,
    bool startAuthenticated = true,
  })  : _api = apiClient ??
            CloudflareApiClient(
              baseUrl: const String.fromEnvironment('API_BASE_URL', defaultValue: ''),
            ),
        _demo = demoStore ?? DemoWorldStore(),
        _isAuthenticated = startAuthenticated {
    _syncFromDemo();
  }

  final CloudflareApiClient _api;
  final DemoWorldStore _demo;

  bool _isAuthenticated;
  bool _usingLiveApi = false;
  bool _isLoading = false;
  String? _errorMessage;
  ThemeMode _themeMode = ThemeMode.light;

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
  late int _dueTotalInMonth;
  late MonthlyInsights _insights;
  late List<AppNotification> _notifications;
  late NotificationPreferences _preferences;

  bool get isAuthenticated => _isAuthenticated;
  bool get usingLiveApi => _usingLiveApi;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;
  ThemeMode get themeMode => _themeMode;

  UserProfile get user => _user;
  PortfolioSummary get summary => _summary;
  List<LandPlot> get lands => List.unmodifiable(_lands);
  List<PaymentRecord> get payments => List.unmodifiable(_payments);
  CaretakersSummary get caretakersSummary => _caretakersSummary;
  List<Caretaker> get caretakers => List.unmodifiable(_caretakers);
  List<QuestItem> get quests => List.unmodifiable(_quests);
  List<UpgradeItem> get caretakerUpgrades => List.unmodifiable(_caretakerUpgrades);
  List<UpgradeItem> get landmarkUpgrades => List.unmodifiable(_landmarkUpgrades);
  List<CalendarEvent> get calendarEvents => List.unmodifiable(_calendarEvents);
  List<UpcomingDueItem> get upcomingDueDates => List.unmodifiable(_upcomingDueDates);
  int get dueTotalInMonth => _dueTotalInMonth;
  MonthlyInsights get insights => _insights;
  List<AppNotification> get notifications => List.unmodifiable(_notifications);
  NotificationPreferences get preferences => _preferences;
  int get unreadNotificationsCount => _notifications.where((n) => !n.isRead).length;

  LandPlot? findLand(String id) {
    for (final land in _lands) {
      if (land.id == id) return land;
    }
    return null;
  }

  List<PaymentRecord> paymentsForLand(String landId) =>
      _payments.where((p) => p.landId == landId).toList();

  void toggleThemeMode() {
    _themeMode = _themeMode == ThemeMode.light ? ThemeMode.dark : ThemeMode.light;
    notifyListeners();
  }

  void clearError() {
    _errorMessage = null;
    notifyListeners();
  }

  void _syncFromDemo() {
    _user = _demo.user;
    _lands = _demo.lands;
    _summary = _demo.computePortfolioSummary();
    _payments = _demo.payments;
    _caretakers = _demo.caretakers;
    _caretakersSummary = _demo.computeCaretakersSummary();
    _quests = _demo.quests;
    _caretakerUpgrades = _demo.caretakerUpgrades;
    _landmarkUpgrades = _demo.landmarkUpgrades;
    final (events, upcoming, dueTotal) = _demo.computeCalendar();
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
        final (_, user) = await _api.signIn(email: email, password: password);
        _user = user;
        _usingLiveApi = true;
        _isAuthenticated = true;
        await refreshAll();
        return true;
      }
      _demo.reset(email: email);
      _syncFromDemo();
      _isAuthenticated = true;
      return true;
    } catch (e) {
      if (_api.isConfigured) {
        _errorMessage = e is ApiException ? e.message : 'Unable to sign in right now.';
        return false;
      }
      _isAuthenticated = true;
      return true;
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
        final (_, user) = await _api.signUp(fullName: fullName, email: email, password: password);
        _user = user;
        _usingLiveApi = true;
        _isAuthenticated = true;
        await refreshAll();
        return true;
      }
      _demo.reset(fullName: fullName, email: email);
      _syncFromDemo();
      _isAuthenticated = true;
      return true;
    } catch (e) {
      _errorMessage = e is ApiException ? e.message : 'Unable to create account.';
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> signInDemo() async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();
    try {
      if (_api.isConfigured) {
        try {
          final (_, user) = await _api.signInDemo();
          _user = user;
          _usingLiveApi = true;
          _isAuthenticated = true;
          await refreshAll();
          return;
        } catch (_) {
          // Graceful fallback to local demo mode if backend is offline
          _usingLiveApi = false;
        }
      }
      _demo.reset();
      _syncFromDemo();
      _isAuthenticated = true;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  void signOut() {
    _api.token = null;
    _usingLiveApi = false;
    _isAuthenticated = false;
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
        _api.fetchCalendar(),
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
          results[6] as (List<CalendarEvent>, List<UpcomingDueItem>, int);
      _calendarEvents = calEvents;
      _upcomingDueDates = upcoming;
      _dueTotalInMonth = dueTotal;
      _insights = results[7] as MonthlyInsights;
      final (notifs, prefs) = results[8] as (List<AppNotification>, NotificationPreferences);
      _notifications = notifs;
      _preferences = prefs;
    } catch (e) {
      _errorMessage = e is ApiException ? e.message : 'Could not sync with Cloudflare API';
    }
    notifyListeners();
  }

  Future<LandPlot> createLand({
    required String name,
    required String purpose,
    required String category,
    required String structureType,
    required int totalAmount,
    required String dueDate,
    required List<LandProduct> products,
    required List<LandOwnerShare> owners,
  }) async {
    if (_usingLiveApi) {
      final created = await _api.createLand(
        name: name,
        purpose: purpose,
        category: category,
        structureType: structureType,
        totalAmount: totalAmount,
        dueDate: dueDate,
        products: products,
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
      structureType: structureType,
      totalAmount: totalAmount,
      dueDate: dueDate,
      products: products,
      owners: owners,
    );
    _syncFromDemo();
    notifyListeners();
    return created;
  }

  Future<(LandPlot, int, bool)> logPayment({
    required String landId,
    String? caretakerId,
    required int amount,
    required String method,
    String referenceNote = '',
  }) async {
    if (_usingLiveApi) {
      final res = await _api.logPayment(
        landId: landId,
        caretakerId: caretakerId,
        amount: amount,
        method: method,
        referenceNote: referenceNote,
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
    );
    _syncFromDemo();
    notifyListeners();
    return result;
  }

  Future<Caretaker> inviteCaretaker(String name, {String roleTitle = 'Co-owner'}) async {
    if (_usingLiveApi) {
      final ct = await _api.inviteOwner(name: name, roleTitle: roleTitle);
      await refreshAll();
      return ct;
    }
    final ct = _demo.inviteCaretaker(name, roleTitle: roleTitle);
    _syncFromDemo();
    notifyListeners();
    return ct;
  }

  Future<void> assignOwnerToLand(String landId, Caretaker caretaker, int shareAmount) async {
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
        _errorMessage = e is ApiException ? e.message : 'Unable to unlock upgrade';
        notifyListeners();
        return false;
      }
    }
    final ok = _demo.unlockUpgrade(upgradeId);
    _syncFromDemo();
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
    notifyListeners();
  }

  Future<void> updatePreferences(NotificationPreferences next) async {
    if (_usingLiveApi) {
      _preferences = await _api.updateNotificationPreferences(next);
      notifyListeners();
      return;
    }
    _demo.updatePreferences(next);
    _syncFromDemo();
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
