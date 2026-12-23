import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/friend.dart' show Subscription;
import 'billing_service.dart';
import 'entitlement_service.dart';

/// Actions that are limited per calendar month on the free plan.
enum LimitedAction {
  host(2),
  join(4),
  chat(5);

  const LimitedAction(this.freePerMonth);
  final int freePerMonth;
}

/// New accounts have no limits for this long. Not a store trial: no payment
/// method is asked for and nothing is charged when it ends.
const kTrialLength = Duration(days: 23);

/// Works out the plan from what the server says and the trial end date.
Subscription planFor(Entitlement e, DateTime trialEndsAt, DateTime now) {
  if (e.isProAt(now)) return const Subscription(plan: 'pro', daysLeft: 0);
  final left = trialEndsAt.difference(now);
  if (left <= Duration.zero) {
    return const Subscription(plan: 'free', daysLeft: 0);
  }
  return Subscription(
    plan: 'trial',
    daysLeft: (left.inMinutes / Duration.minutesPerDay).ceil(),
  );
}

/// Which games and chats counted towards this month's free limits. Each id
/// counts once, so asking to join the same game again is not a second join.
class MonthlyUsage {
  MonthlyUsage(this.month, [Map<LimitedAction, Set<String>>? ids])
      : _ids = ids ?? {};

  factory MonthlyUsage.fromMap(Map<String, dynamic> m) => MonthlyUsage(
        m['month'] as String? ?? '',
        {
          for (final a in LimitedAction.values)
            a: {...(m[a.name] as List? ?? const []).whereType<String>()},
        },
      );

  static String monthOf(DateTime t) =>
      '${t.year}-${t.month.toString().padLeft(2, '0')}';

  final String month;
  final Map<LimitedAction, Set<String>> _ids;

  int used(LimitedAction a) => _ids[a]?.length ?? 0;

  bool allows(LimitedAction a, String? id) =>
      (id != null && (_ids[a]?.contains(id) ?? false)) ||
      used(a) < a.freePerMonth;

  void add(LimitedAction a, String id) => (_ids[a] ??= {}).add(id);

  void remove(LimitedAction a, String id) => _ids[a]?.remove(id);

  Map<String, dynamic> toMap() => {
        'month': month,
        for (final a in LimitedAction.values) a.name: [...?_ids[a]],
      };
}

/// The signed-in account's plan and free-plan limits.
///
/// The counts here only drive the screens. The server has to enforce the
/// limits too, because a modified app could skip these checks.
class PlanService {
  PlanService._();
  static final PlanService instance = PlanService._();

  /// 'loading' until the first answer from [EntitlementService].
  final plan = const Subscription(plan: 'loading', daysLeft: 0).obs;
  final entitlement = const Entitlement(isPro: false).obs;

  String? _uid;
  DateTime? _localTrialEnd;
  MonthlyUsage _usage = MonthlyUsage('');
  StreamSubscription<Entitlement>? _sub;
  bool _rechecked = false;
  Timer? _proEnd;
  AppLifecycleListener? _lifecycle;

  /// Follows [uid]'s plan. Safe to call again for the same account.
  Future<void> start(String uid) async {
    if (_uid == uid) return;
    await stop();
    _uid = uid;
    final sp = await SharedPreferences.getInstance();
    if (_uid != uid) return;

    final trialKey = 'trial_end_v1_$uid';
    final saved = DateTime.tryParse(sp.getString(trialKey) ?? '');
    _localTrialEnd = saved ?? DateTime.now().add(kTrialLength);
    if (saved == null) {
      await sp.setString(trialKey, _localTrialEnd!.toIso8601String());
    }
    try {
      final raw = sp.getString(_usageKey(uid));
      if (raw != null) {
        _usage = MonthlyUsage.fromMap(jsonDecode(raw) as Map<String, dynamic>);
      }
    } catch (e) {
      debugPrint('PlanService usage load error: $e');
    }
    if (_uid != uid) return;

    // Timers don't run reliably while the app is in the background.
    _lifecycle = AppLifecycleListener(onResume: refreshPlan);
    _sub = EntitlementService.instance.watch().listen((e) {
      entitlement.value = e;
      refreshPlan();
      // Catches purchases the server hasn't confirmed yet, such as one paid
      // for just before the app was closed.
      if (!e.isPro && !_rechecked) {
        _rechecked = true;
        BillingService.instance.recheckPurchases();
      }
    }, onError: (e) => debugPrint('PlanService entitlement error: $e'));
  }

  Future<void> stop() async {
    _uid = null;
    _localTrialEnd = null;
    _usage = MonthlyUsage('');
    _rechecked = false;
    _proEnd?.cancel();
    _lifecycle?.dispose();
    _lifecycle = null;
    await _sub?.cancel();
    _sub = null;
    entitlement.value = const Entitlement(isPro: false);
    plan.value = const Subscription(plan: 'loading', daysLeft: 0);
  }

  /// Recomputes the plan, for example when the app is reopened on a later day.
  void refreshPlan() {
    final end = entitlement.value.trialEndsAt ?? _localTrialEnd;
    if (end == null) return;
    final now = DateTime.now();
    plan.value = planFor(entitlement.value, end, now);

    // Turns Pro off on time while the app is open.
    _proEnd?.cancel();
    final proEnd = entitlement.value.expiresAt;
    if (entitlement.value.isProAt(now) && proEnd != null) {
      _proEnd = Timer(proEnd.difference(now), refreshPlan);
    }
  }

  bool get _limited {
    refreshPlan();
    return plan.value.plan == 'free';
  }

  MonthlyUsage get _thisMonth {
    final month = MonthlyUsage.monthOf(DateTime.now());
    if (_usage.month != month) _usage = MonthlyUsage(month);
    return _usage;
  }

  /// Whether the plan allows [action] now. [id] is the game or player it is
  /// about, when known.
  bool allows(LimitedAction action, [String? id]) =>
      !_limited || _thisMonth.allows(action, id);

  /// Records that [action] happened. Counted on every plan, so that a trial
  /// ending mid-month doesn't hand out a second allowance.
  Future<void> record(LimitedAction action, String id) async {
    final uid = _uid;
    if (uid == null) return;
    final usage = _thisMonth..add(action, id);
    final sp = await SharedPreferences.getInstance();
    await sp.setString(_usageKey(uid), jsonEncode(usage.toMap()));
  }

  /// Gives a join back when the host declines it, as the server does.
  Future<void> forgetJoin(String gameId) async {
    final uid = _uid;
    if (uid == null) return;
    final usage = _thisMonth..remove(LimitedAction.join, gameId);
    final sp = await SharedPreferences.getInstance();
    await sp.setString(_usageKey(uid), jsonEncode(usage.toMap()));
  }

  static String _usageKey(String uid) => 'plan_usage_v1_$uid';
}
