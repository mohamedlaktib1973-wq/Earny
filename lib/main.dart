// Earny Rewards - phase 1: runs fully on the phone (no server yet).
// Real: Roblox username lookup, avatar, profile-code verification, AdMob rewarded ads (TEST ids).
// Local only (phase 2 moves these to Firebase): points, daily bonus, wheel, redeem requests.
import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

// ===== Economy settings (example values) =====
const int pointsPerAd = 10;
const int pointsPerRobux = 100; // 500 points = 5 Robux
const int robuxStep = 5; // redeem in multiples of 5 Robux
const int minRobux = 5;
const int dailyAdLimit = 30;
const int adCooldownSeconds = 5; // wait between one ad and the next
const int redeemCooldownHours = 24; // wait between two redeem requests
const int maxRobuxSlider = 200;
// An ad only counts if the reward arrives after at least this much watch time.
const Duration minAdWatch = Duration(seconds: 3);
const List<int> dailyRewards = [10, 15, 20, 25, 30, 40, 60];
const List<int> wheelValues = [5, 10, 20, 5, 10, 20, 5, 10];
const Map<int, int> wheelWeights = {5: 50, 10: 35, 20: 15};

// Google's public TEST rewarded ad unit. Replace with your own before publishing.
// While AdMob has not approved the account, keep this true (Google test ads, no revenue).
// When AdMob approves the account, change it to false to use your real ad unit.
const bool useTestAds = true;
const String rewardedAdUnit = useTestAds
    ? 'ca-app-pub-3940256099942544/5224354917'
    : 'ca-app-pub-8405143266485968/4437330531';

const List<List<String>> countries = [
  ['MA', 'المغرب', 'Morocco'],
  ['DZ', 'الجزائر', 'Algeria'],
  ['TN', 'تونس', 'Tunisia'],
  ['EG', 'مصر', 'Egypt'],
  ['SA', 'السعودية', 'Saudi Arabia'],
  ['AE', 'الإمارات', 'UAE'],
  ['KW', 'الكويت', 'Kuwait'],
  ['QA', 'قطر', 'Qatar'],
  ['IQ', 'العراق', 'Iraq'],
  ['JO', 'الأردن', 'Jordan'],
  ['LB', 'لبنان', 'Lebanon'],
  ['LY', 'ليبيا', 'Libya'],
  ['US', 'أمريكا', 'United States'],
  ['FR', 'فرنسا', 'France'],
  ['DE', 'ألمانيا', 'Germany'],
  ['GB', 'بريطانيا', 'United Kingdom'],
  ['OTHER', 'دولة أخرى', 'Other'],
];

const Map<String, Map<String, String>> tr = {
  'ar': {
    'welcome': 'أهلًا بك',
    'welcomeSub': 'سجّل الدخول بحساب روبلوكس لتبدأ بجمع النقاط.',
    'uname': 'اسم المستخدم في روبلوكس',
    'find': 'بحث عن الحساب',
    'notFound': 'اكتب اسم مستخدم من 3 أحرف على الأقل (حروف وأرقام و_ فقط).',
    'badName': 'لم نجد هذا الحساب في روبلوكس.',
    'networkErr': 'تعذر الاتصال. تحقق من الإنترنت وأعد المحاولة.',
    'deviceLock': 'هذا الجهاز مرتبط بحساب آخر. يُسمح بحساب واحد لكل جهاز.',
    'isThis': 'هل هذا حسابك؟',
    'confirm': 'نعم، هذا حسابي',
    'another': 'حساب آخر',
    'verifyTitle': 'تحقق من ملكية الحساب',
    'verifyTxt': 'ضع هذا الرمز في وصف ملفك (About) في روبلوكس، ثم اضغط تحقق. يمكنك حذفه بعد ذلك.',
    'verify': 'تحقق',
    'verifyFail': 'لم نجد الرمز في وصف ملفك. احفظ الوصف وانتظر قليلًا ثم أعد المحاولة.',
    'google': 'ربط الحساب بجوجل',
    'googleSoon': 'قريبًا في المرحلة الثانية',
    'about': 'عرّفنا بك',
    'aboutSub': 'مرة واحدة فقط.',
    'gender': 'الجنس',
    'boy': 'ولد',
    'girl': 'بنت',
    'country': 'الدولة',
    'pick': 'اختر الدولة',
    'start': 'ابدأ',
    'needAll': 'اختر الجنس والدولة أولًا.',
    'home': 'الرئيسية',
    'wheel': 'العجلة',
    'redeem': 'استبدال',
    'me': 'حسابي',
    'points': 'نقطة',
    'watch': 'شاهد إعلانًا واربح',
    'adsToday': 'إعلانات اليوم',
    'limit': 'وصلت للحد اليومي. عد غدًا.',
    'adNotReady': 'الإعلان غير جاهز بعد. جرّب بعد لحظات.',
    'daily': 'المكافأة اليومية',
    'day': 'يوم',
    'claim': 'استلم المكافأة',
    'claimed': 'تم الاستلام. عد غدًا.',
    'streak': 'أيام متتالية',
    'wheelTitle': 'عجلة الحظ',
    'wheelTxt': 'دورة واحدة يوميًا بعد مشاهدة إعلان.',
    'spinBtn': 'شاهد إعلانًا ولف العجلة',
    'spun': 'استخدمت دورتك اليوم. عد غدًا.',
    'won': 'ربحت {n} نقطة',
    'rate': 'السعر',
    'rateTxt': '{n} نقطة = 5 روبوكس',
    'gpUrl': 'رابط الـ Gamepass',
    'gpHelp': 'أنشئ Gamepass في تجربتك بسعر يساوي المبلغ المطلوب، ثم الصق رابطه.',
    'amount': 'المبلغ المطلوب (روبوكس)',
    'submit': 'أرسل الطلب',
    'badUrl': 'الرابط يجب أن يكون من roblox.com/game-pass/…',
    'minErr': 'الحد الأدنى {n} روبوكس.',
    'doneTitle': 'تمت العملية بنجاح',
    'doneMsg': 'تم استلام طلبك. يجب أن تنتظر بضعة أيام حتى يصل إليك.',
    'ok': 'حسنًا',
    'wait': 'انتظر',
    'autoAdded': 'تمت إضافة {n} نقطة تلقائيًا',
    'verifying': 'جارٍ التحقق من الجهاز…',
    'aboutTxt': 'Earny Rewards غير تابع لشركة Roblox ولا مدعوم منها.',
    'noPts': 'رصيدك لا يكفي.',
    'sent': 'تم إرسال الطلب وخصم النقاط. تتم المراجعة يدويًا.',
    'history': 'طلباتك',
    'none': 'لا توجد طلبات بعد.',
    'pending': 'قيد المراجعة',
    'paid': 'تم الدفع',
    'rejected': 'مرفوض',
    'logout': 'تسجيل الخروج',
    'linked': 'مرتبط',
    'notLinked': 'غير مرتبط',
    'account': 'الحساب',
    'settings': 'الإعدادات',
    'theme': 'خلفية التطبيق',
    'light': 'فاتح',
    'dark': 'داكن',
    'system': 'حسب الهاتف',
    'notif': 'الإشعارات',
    'noNotif': 'لا توجد إشعارات.',
    'notifSet': 'تفعيل الإشعارات',
    'nDaily': 'مكافأتك اليومية جاهزة. استلمها الآن!',
    'nPaid': 'تم دفع طلبك ({n} روبوكس).',
    'nWon': 'ربحت {n} نقطة من العجلة.',
    'language': 'English',
    'stepErr': 'يجب أن يكون المبلغ من مضاعفات {n} روبوكس.',
    'adSkipped': 'أغلقت الإعلان قبل نهايته، فلم تُضَف نقاط.',
    'langSet': 'اللغة',
    'hapticSet': 'اهتزاز عند استلام النقاط',
    'clearNotifs': 'مسح الإشعارات',
    'help': 'كيف يعمل التطبيق؟',
    'helpTxt': 'كل إعلان تشاهده للنهاية = {a} نقاط تُضاف تلقائيًا. الحد اليومي {b} إعلانًا. كل 500 نقطة = 5 روبوكس، والحد الأدنى للاستبدال {c} روبوكس. تتم مراجعة طلبات الاستبدال يدويًا.',
    'aboutApp': 'عن التطبيق',
  },
  'en': {
    'welcome': 'Welcome',
    'welcomeSub': 'Sign in with your Roblox account to start earning points.',
    'uname': 'Roblox username',
    'find': 'Find account',
    'notFound': 'Enter a username of 3+ characters (letters, numbers, _ only).',
    'badName': 'We could not find this Roblox account.',
    'networkErr': 'Connection failed. Check your internet and try again.',
    'deviceLock': 'This device is linked to another account. One account per device is allowed.',
    'isThis': 'Is this your account?',
    'confirm': 'Yes, it is mine',
    'another': 'Different account',
    'verifyTitle': 'Verify account ownership',
    'verifyTxt': 'Put this code in your Roblox profile description (About), then tap Verify. You can remove it afterwards.',
    'verify': 'Verify',
    'verifyFail': 'Code not found in your description. Save it, wait a moment and try again.',
    'google': 'Link Google account',
    'googleSoon': 'Coming in phase 2',
    'about': 'Tell us about you',
    'aboutSub': 'Asked once only.',
    'gender': 'Gender',
    'boy': 'Boy',
    'girl': 'Girl',
    'country': 'Country',
    'pick': 'Select country',
    'start': 'Start',
    'needAll': 'Choose gender and country first.',
    'home': 'Home',
    'wheel': 'Wheel',
    'redeem': 'Redeem',
    'me': 'Account',
    'points': 'points',
    'watch': 'Watch an ad and earn',
    'adsToday': 'Ads today',
    'limit': 'Daily limit reached. Come back tomorrow.',
    'adNotReady': 'Ad is not ready yet. Try again in a moment.',
    'daily': 'Daily bonus',
    'day': 'Day',
    'claim': 'Claim bonus',
    'claimed': 'Claimed. Come back tomorrow.',
    'streak': 'day streak',
    'wheelTitle': 'Lucky wheel',
    'wheelTxt': 'One spin a day after watching an ad.',
    'spinBtn': 'Watch an ad and spin',
    'spun': "You used today's spin. Come back tomorrow.",
    'won': 'You won {n} points',
    'rate': 'Rate',
    'rateTxt': '{n} points = 5 Robux',
    'gpUrl': 'Gamepass link',
    'gpHelp': 'Create a Gamepass in your experience priced at the amount you want, then paste its link.',
    'amount': 'Amount you want (Robux)',
    'submit': 'Submit request',
    'badUrl': 'Link must look like roblox.com/game-pass/…',
    'minErr': 'Minimum is {n} Robux.',
    'doneTitle': 'Request completed successfully',
    'doneMsg': 'Your request was received. Please wait a few days for it to arrive.',
    'ok': 'OK',
    'wait': 'Wait',
    'autoAdded': '{n} points added automatically',
    'verifying': 'Verifying device…',
    'aboutTxt': 'Earny Rewards is not affiliated with or endorsed by Roblox.',
    'noPts': 'Not enough points.',
    'sent': 'Request sent and points deducted. It is reviewed manually.',
    'history': 'Your requests',
    'none': 'No requests yet.',
    'pending': 'Pending',
    'paid': 'Paid',
    'rejected': 'Rejected',
    'logout': 'Sign out',
    'linked': 'Linked',
    'notLinked': 'Not linked',
    'account': 'Account',
    'settings': 'Settings',
    'theme': 'App background',
    'light': 'Light',
    'dark': 'Dark',
    'system': 'System',
    'notif': 'Notifications',
    'noNotif': 'No notifications.',
    'notifSet': 'Enable notifications',
    'nDaily': 'Your daily bonus is ready. Claim it now!',
    'nPaid': 'Your request was paid ({n} Robux).',
    'nWon': 'You won {n} points on the wheel.',
    'language': 'العربية',
    'stepErr': 'Amount must be a multiple of {n} Robux.',
    'adSkipped': 'You closed the ad before it ended, so no points were added.',
    'langSet': 'Language',
    'hapticSet': 'Vibrate when points are added',
    'clearNotifs': 'Clear notifications',
    'help': 'How does it work?',
    'helpTxt': 'Every ad you watch to the end = {a} points, added automatically. Daily limit is {b} ads. Every 500 points = 5 Robux, and the minimum redemption is {c} Robux. Redemption requests are reviewed manually.',
    'aboutApp': 'About the app',
  },
};

String t(String k, [int? n]) {
  final s = tr[app.lang]![k] ?? k;
  return n == null ? s : s.replaceAll('{n}', '$n');
}

String dayKey(DateTime d) => d.toIso8601String().substring(0, 10);
String today() => dayKey(DateTime.now());
String yesterday() => dayKey(DateTime.now().subtract(const Duration(days: 1)));

// ===== App state, saved on the phone =====
class AppState extends ChangeNotifier {
  SharedPreferences? _p;
  String lang = 'ar', theme = 'system';
  String name = '', avatarUrl = '', gender = '', country = '';
  String lastDaily = '', lastWheel = '', adsDay = '', device = '';
  int userId = 0, points = 0, ads = 0, streak = 0, unread = 0, lastAdAt = 0;
  bool google = false, notifOn = true, loggedIn = false, haptic = true, ready = false;
  List<Map<String, dynamic>> history = [];
  List<Map<String, dynamic>> notifs = [];
  // New: level, collection, missions, quiz, redeem cooldown
  int totalEarned = 0, lastRedeemAt = 0, quizDone = 0, quizRight = 0;
  String weekKey = '', quizDay = '';
  bool remind = false, lite = false;
  Map<String, int> stats = {}, wk = {};
  Set<String> claimed = {}, wkClaimed = {};
  Set<String> owned = {'f_basic', 't_gold', 'b_new', 'ti_new'};
  Map<String, String> equipped = {'frame': 'f_basic', 'theme': 't_gold', 'badge': 'b_new', 'title': 'ti_new'};

  Future<void> load() async {
    _p = await SharedPreferences.getInstance();
    device = _p!.getString('device') ?? '';
    final raw = _p!.getString('state');
    if (raw != null) {
      try {
        final m = jsonDecode(raw) as Map<String, dynamic>;
        lang = m['lang'] ?? lang;
        theme = m['theme'] ?? theme;
        name = m['name'] ?? '';
        avatarUrl = m['avatarUrl'] ?? '';
        gender = m['gender'] ?? '';
        country = m['country'] ?? '';
        lastDaily = m['lastDaily'] ?? '';
        lastWheel = m['lastWheel'] ?? '';
        adsDay = m['adsDay'] ?? '';
        userId = m['userId'] ?? 0;
        points = m['points'] ?? 0;
        ads = m['ads'] ?? 0;
        streak = m['streak'] ?? 0;
        unread = m['unread'] ?? 0;
        google = m['google'] ?? false;
        notifOn = m['notifOn'] ?? true;
        haptic = m['haptic'] ?? true;
        loggedIn = m['loggedIn'] ?? false;
        lastAdAt = m['lastAdAt'] ?? 0;
        history = ((m['history'] ?? []) as List).map((e) => Map<String, dynamic>.from(e)).toList();
        notifs = ((m['notifs'] ?? []) as List).map((e) => Map<String, dynamic>.from(e)).toList();
        totalEarned = m['totalEarned'] ?? 0;
        lastRedeemAt = m['lastRedeemAt'] ?? 0;
        quizDone = m['quizDone'] ?? 0;
        quizRight = m['quizRight'] ?? 0;
        weekKey = m['weekKey'] ?? '';
        quizDay = m['quizDay'] ?? '';
        remind = m['remind'] ?? false;
        lite = m['lite'] ?? false;
        stats = Map<String, int>.from((m['stats'] ?? {}) as Map);
        wk = Map<String, int>.from((m['wk'] ?? {}) as Map);
        claimed = Set<String>.from((m['claimed'] ?? []) as List);
        wkClaimed = Set<String>.from((m['wkClaimed'] ?? []) as List);
        final ow = Set<String>.from((m['owned'] ?? []) as List);
        if (ow.isNotEmpty) owned = ow;
        final eq = Map<String, String>.from((m['equipped'] ?? {}) as Map);
        if (eq.isNotEmpty) equipped = eq;
      } catch (_) {}
    }
    if (totalEarned < points) totalEarned = points;
    rollWeek();
    checkRemind();
    if (adsDay != today()) {
      adsDay = today();
      ads = 0;
    }
  }

  void save() {
    _p?.setString(
        'state',
        jsonEncode({
          'lang': lang, 'theme': theme, 'name': name, 'avatarUrl': avatarUrl,
          'gender': gender, 'country': country, 'lastDaily': lastDaily,
          'lastWheel': lastWheel, 'adsDay': adsDay, 'userId': userId,
          'points': points, 'ads': ads, 'streak': streak, 'unread': unread,
          'google': google, 'notifOn': notifOn, 'loggedIn': loggedIn, 'haptic': haptic,
          'history': history, 'notifs': notifs,
          'lastAdAt': lastAdAt,
          'totalEarned': totalEarned, 'lastRedeemAt': lastRedeemAt, 'quizDone': quizDone,
          'quizRight': quizRight, 'weekKey': weekKey, 'quizDay': quizDay, 'remind': remind,
          'lite': lite, 'stats': stats, 'wk': wk, 'claimed': claimed.toList(),
          'wkClaimed': wkClaimed.toList(), 'owned': owned.toList(), 'equipped': equipped,
        }));
    cloud.scheduleBoard();
    notifyListeners();
  }

  void addPoints(int n) {
    points += n;
    totalEarned += n;
  }

  /// Level grows with total points ever earned (no perks, just a progress bar).
  int get level {
    var l = 1;
    while (l < 100 && totalEarned >= 50 * l * l) {
      l++;
    }
    return l;
  }

  static String weekOf(DateTime d) => dayKey(d.subtract(Duration(days: d.weekday - 1)));

  void rollWeek() {
    final w = weekOf(DateTime.now());
    if (w != weekKey) {
      weekKey = w;
      wk = {};
      wkClaimed = {};
    }
  }

  void bump(String k, [int n = 1]) {
    rollWeek();
    stats[k] = (stats[k] ?? 0) + n;
    wk[k] = (wk[k] ?? 0) + n;
  }

  /// Seconds left before another redeem request is allowed.
  int redeemLeft() {
    final passed = (DateTime.now().millisecondsSinceEpoch - lastRedeemAt) ~/ 1000;
    final left = redeemCooldownHours * 3600 - passed;
    return (lastRedeemAt == 0 || left <= 0) ? 0 : left;
  }

  void checkRemind() {
    if (remind && lastRedeemAt > 0 && redeemLeft() == 0) {
      remind = false;
      notify('ready', 0);
      save();
    }
  }

  void markReady() {
    ready = true;
    notifyListeners();
  }

  /// Seconds left before the next ad may be watched.
  int cooldownLeft() {
    final passed = (DateTime.now().millisecondsSinceEpoch - lastAdAt) ~/ 1000;
    final left = adCooldownSeconds - passed;
    return left > 0 ? left : 0;
  }

  Future<void> login(int id, String n, String av) async {
    userId = id;
    name = n;
    avatarUrl = av;
    loggedIn = true;
    device = n.toLowerCase();
    await _p?.setString('device', device);
    if (lastDaily != today()) notify('daily', 0);
    save();
  }

  void logout() {
    loggedIn = false;
    save();
  }

  void notify(String kind, int n) {
    if (!notifOn) return;
    notifs.insert(0, {'k': kind, 'n': n});
    if (notifs.length > 20) notifs = notifs.sublist(0, 20);
    unread++;
  }

  int nextStreak() {
    if (lastDaily == yesterday()) return streak + 1;
    if (lastDaily == today()) return streak;
    return 1;
  }

  bool get dailyClaimed => lastDaily == today();

  void claimDaily() {
    if (dailyClaimed) return;
    final st = nextStreak();
    streak = st;
    lastDaily = today();
    addPoints(dailyRewards[(st - 1) % 7]);
    bump('daily');
    save();
  }
}

final AppState app = AppState();

// ===== Rewarded ads (AdMob) =====
enum AdResult { earned, skipped, notReady }

class AdService {
  RewardedAd? _ad;
  bool _loading = false;
  static String lastErr = '';

  void load() {
    if (_loading || _ad != null) return;
    _loading = true;
    RewardedAd.load(
      adUnitId: rewardedAdUnit,
      request: const AdRequest(),
      rewardedAdLoadCallback: RewardedAdLoadCallback(
        onAdLoaded: (ad) {
          _ad = ad;
          _loading = false;
        },
        onAdFailedToLoad: (e) {
          AdService.lastErr = '[${e.code}] ${e.message}';
          _ad = null;
          _loading = false;
        },
      ),
    );
  }

  /// Calls [onEarned] automatically, once, the moment AdMob confirms the user
  /// watched the ad to the end (and after at least [minAdWatch] of watching).
  /// Closing the ad early never calls it.
  /// Phase 2: also confirm with server-side verification (SSV) before saving points.
  Future<AdResult> show({required void Function() onEarned}) async {
    final ad = _ad;
    if (ad == null) {
      load();
      return AdResult.notReady;
    }
    _ad = null;
    final done = Completer<AdResult>();
    var earned = false;
    final started = DateTime.now();
    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: (a) {
        a.dispose();
        load();
        app.lastAdAt = DateTime.now().millisecondsSinceEpoch; // starts the 5s wait
        if (!done.isCompleted) done.complete(earned ? AdResult.earned : AdResult.skipped);
      },
      onAdFailedToShowFullScreenContent: (a, e) {
        a.dispose();
        load();
        if (!done.isCompleted) done.complete(AdResult.notReady);
      },
    );
    ad.show(onUserEarnedReward: (a, r) {
      if (earned) return;
      if (DateTime.now().difference(started) < minAdWatch) return;
      earned = true;
      onEarned();
    });
    return done.future;
  }
}

final AdService ads = AdService();

// ===== Interstitial ads (no points; shown at natural breaks, at most every 3 minutes) =====
const String interstitialAdUnit = useTestAds
    ? 'ca-app-pub-3940256099942544/1033173712'
    : 'ca-app-pub-8405143266485968/9885098337';
const int interstitialGapMs = 180000;

class InterstitialService {
  InterstitialAd? _ad;
  bool _loading = false;
  int _lastShown = 0;

  void load() {
    if (_loading || _ad != null) return;
    _loading = true;
    InterstitialAd.load(
      adUnitId: interstitialAdUnit,
      request: const AdRequest(),
      adLoadCallback: InterstitialAdLoadCallback(
        onAdLoaded: (ad) {
          _ad = ad;
          _loading = false;
        },
        onAdFailedToLoad: (e) {
          _ad = null;
          _loading = false;
        },
      ),
    );
  }

  void maybeShow() {
    final ad = _ad;
    if (ad == null) {
      load();
      return;
    }
    final now = DateTime.now().millisecondsSinceEpoch;
    if (now - _lastShown < interstitialGapMs) return;
    _ad = null;
    _lastShown = now;
    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: (a) {
        a.dispose();
        load();
      },
      onAdFailedToShowFullScreenContent: (a, e) {
        a.dispose();
        load();
      },
    );
    ad.show();
  }
}

final InterstitialService inter = InterstitialService();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // If your audience includes children, enable this line before publishing:
  // MobileAds.instance.updateRequestConfiguration(RequestConfiguration(
  //     tagForChildDirectedTreatment: TagForChildDirectedTreatment.yes));
  runApp(const EarnyApp());
  final started = DateTime.now();
  await MobileAds.instance.initialize();
  await app.load();
  ads.load();
  inter.load();
  await cloud.init().timeout(const Duration(seconds: 8), onTimeout: () {});
  cloud.watch();
  cloud.flush();
  cloud.scheduleBoard();
  final spent = DateTime.now().difference(started);
  const minSplash = Duration(milliseconds: 1500);
  if (spent < minSplash) await Future.delayed(minSplash - spent);
  app.markReady();
}

/// App icon + spinner. Used as the start screen and while logging in.
class LoadingView extends StatelessWidget {
  const LoadingView({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Theme.of(context).scaffoldBackgroundColor,
      alignment: Alignment.center,
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(28),
          child: Image.asset('assets/icon.png', width: 112, height: 112),
        ),
        const SizedBox(height: 28),
        const SizedBox(width: 28, height: 28, child: CircularProgressIndicator(strokeWidth: 3)),
        const SizedBox(height: 16),
        Text(t('verifying')),
      ]),
    );
  }
}

class EarnyApp extends StatelessWidget {
  const EarnyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) {
        final seed = Color(itemById(app.equipped['theme'] ?? 't_gold')?.color ?? 0xFFF2B705);
        return MaterialApp(
          title: 'Earny Rewards',
          debugShowCheckedModeBanner: false,
          themeMode: app.theme == 'light'
              ? ThemeMode.light
              : app.theme == 'dark'
                  ? ThemeMode.dark
                  : ThemeMode.system,
          theme: ThemeData(useMaterial3: true, colorSchemeSeed: seed, brightness: Brightness.light),
          darkTheme: ThemeData(useMaterial3: true, colorSchemeSeed: seed, brightness: Brightness.dark),
          builder: (c, child) => Directionality(
            textDirection: app.lang == 'ar' ? TextDirection.rtl : TextDirection.ltr,
            child: child!,
          ),
          home: !app.ready
              ? const Scaffold(body: LoadingView())
              : !app.loggedIn
              ? const LoginPage()
              : app.gender.isEmpty
                  ? const AboutPage()
                  : const HomeShell(),
        );
      },
    );
  }
}

// ===== Small helpers =====
void snack(BuildContext c, String m) {
  ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(m)));
}

Widget langButton() => TextButton(
      onPressed: () {
        app.lang = app.lang == 'ar' ? 'en' : 'ar';
        app.save();
      },
      child: Text(t('language')),
    );

Widget box(List<Widget> children) => Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
      ),
    );

Widget gap([double h = 12]) => SizedBox(height: h);

Widget avatarView(double size) {
  final f = itemById(app.equipped['frame'] ?? 'f_basic');
  final w = f?.rar == 'legendary' ? 5.0 : 3.0;
  return Container(
    padding: const EdgeInsets.all(2),
    decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Color(f?.color ?? 0xFFB0BEC5), width: w)),
    child: CircleAvatar(
      radius: size / 2,
      backgroundImage: app.avatarUrl.isNotEmpty ? NetworkImage(app.avatarUrl) : null,
      child: app.avatarUrl.isEmpty ? const Icon(Icons.person) : null,
    ),
  );
}

String notifText(Map<String, dynamic> m) {
  final k = m['k'] as String;
  final n = (m['n'] ?? 0) as int;
  if (k == 'daily') return t('nDaily');
  if (k == 'paid') return t('nPaid', n);
  if (k == 'rejected') return L('تم رفض طلبك ({n} روبوكس) وأُعيدت نقاطه.'.replaceAll('{n}', '$n'), 'Your request ({n} Robux) was rejected and the points were refunded.'.replaceAll('{n}', '$n'));
  if (k == 'ready') return L('يمكنك الآن إرسال طلب استبدال جديد.', 'You can send a new redeem request now.');
  return t('nWon', n);
}

// ===== Login =====
class LoginPage extends StatefulWidget {
  const LoginPage({super.key});
  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final ctrl = TextEditingController();
  String step = 'name', err = '', code = '', uname = '', avatar = '';
  int uid = 0;
  bool busy = false;

  Timer? debounce;
  int reqId = 0;
  bool searching = false;
  String preview = ''; // circular headshot shown in the circle ('' = default picture)
  // Result of the last successful lookup. find() reuses it instead of asking again.
  ({int id, String name, String avatar})? found;
  String foundQuery = '';

  @override
  void dispose() {
    debounce?.cancel();
    ctrl.dispose();
    super.dispose();
  }

  /// Roblox public APIs: username -> user id -> circular headshot.
  /// Returns null when the username does not exist; throws on network/HTTP errors.
  Future<({int id, String name, String avatar})?> lookup(String v) async {
    final r = await http.post(
      Uri.parse('https://users.roblox.com/v1/usernames/users'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'usernames': [v], 'excludeBannedUsers': true}),
    );
    if (r.statusCode != 200) throw Exception('http ${r.statusCode}');
    final data = (jsonDecode(r.body)['data'] as List?) ?? [];
    if (data.isEmpty) return null;
    final id = data[0]['id'] as int;
    final name = data[0]['name'] as String;
    final th = await http.get(Uri.parse(
        'https://thumbnails.roblox.com/v1/users/avatar-headshot?userIds=$id&size=150x150&format=Png&isCircular=true'));
    if (th.statusCode != 200) throw Exception('http ${th.statusCode}');
    final td = (jsonDecode(th.body)['data'] as List?) ?? [];
    final url = td.isNotEmpty ? (td[0]['imageUrl'] ?? '') as String : '';
    return (id: id, name: name, avatar: url);
  }

  /// Live preview: waits 600 ms after the last keystroke, then looks the name up.
  /// Any problem (typing, not found, error) simply keeps the default picture.
  void onNameChanged(String raw) {
    final v = raw.trim();
    debounce?.cancel();
    reqId++; // ignore any answer that is still on its way
    setState(() {
      preview = '';
      searching = false;
      found = null;
      foundQuery = '';
      err = '';
    });
    if (!RegExp(r'^[A-Za-z0-9_]{3,20}$').hasMatch(v)) return;
    debounce = Timer(const Duration(milliseconds: 600), () async {
      final id = ++reqId;
      setState(() => searching = true);
      try {
        final u = await lookup(v);
        if (!mounted || id != reqId) return;
        setState(() {
          searching = false;
          preview = u?.avatar ?? '';
          found = u;
          foundQuery = u == null ? '' : v.toLowerCase();
        });
      } catch (_) {
        if (!mounted || id != reqId) return;
        setState(() {
          searching = false;
          preview = '';
        });
      }
    });
  }

  Future<void> find() async {
    debounce?.cancel();
    final v = ctrl.text.trim();
    if (!RegExp(r'^[A-Za-z0-9_]{3,20}$').hasMatch(v)) {
      setState(() => err = t('notFound'));
      return;
    }
    if (app.device.isNotEmpty && app.device != v.toLowerCase()) {
      setState(() => err = t('deviceLock'));
      return;
    }
    setState(() {
      busy = true;
      err = '';
    });
    try {
      final u = (found != null && foundQuery == v.toLowerCase()) ? found : await lookup(v);
      if (u == null) {
        setState(() {
          busy = false;
          err = t('badName');
        });
        return;
      }
      uid = u.id;
      uname = u.name;
      avatar = u.avatar;
      setState(() {
        busy = false;
        step = 'confirm';
      });
    } catch (_) {
      setState(() {
        busy = false;
        err = t('networkErr');
      });
    }
  }

  Future<void> verify() async {
    setState(() {
      busy = true;
      err = '';
    });
    try {
      final r = await http.get(Uri.parse('https://users.roblox.com/v1/users/$uid'));
      final desc = (jsonDecode(r.body)['description'] ?? '') as String;
      if (!desc.contains(code)) {
        setState(() {
          busy = false;
          err = t('verifyFail');
        });
        return;
      }
      app.avatarUrl = avatar;
      await app.login(uid, uname, avatar);
    } catch (_) {
      setState(() {
        busy = false;
        err = t('networkErr');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Earny Rewards'), actions: [langButton()]),
      body: Stack(children: [
        ListView(padding: const EdgeInsets.all(16), children: [
        Text(t('welcome'), style: Theme.of(context).textTheme.headlineMedium),
        gap(4),
        Text(t('welcomeSub')),
        gap(16),
        if (step == 'name')
          box([
            Center(
              child: SizedBox(
                width: 104,
                height: 104,
                child: Stack(alignment: Alignment.center, children: [
                  CircleAvatar(
                    radius: 48,
                    backgroundColor: cs.surfaceContainerHighest,
                    backgroundImage: preview.isNotEmpty ? NetworkImage(preview) : null,
                    onBackgroundImageError: preview.isNotEmpty
                        ? (_, __) {
                            if (mounted) setState(() => preview = '');
                          }
                        : null,
                    child: preview.isEmpty ? Icon(Icons.person, size: 52, color: cs.outline) : null,
                  ),
                  if (searching) const SizedBox(width: 104, height: 104, child: CircularProgressIndicator(strokeWidth: 2.5)),
                ]),
              ),
            ),
            gap(16),
            TextField(
              controller: ctrl,
              textDirection: TextDirection.ltr,
              autocorrect: false,
              decoration: InputDecoration(labelText: t('uname'), border: const OutlineInputBorder()),
              onChanged: onNameChanged,
              onSubmitted: (_) => find(),
            ),
            if (err.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(err, style: TextStyle(color: cs.error))),
            gap(),
            FilledButton(onPressed: busy ? null : find, child: Text(t('find'))),
          ]),
        if (step == 'confirm')
          box([
            Text(t('isThis'), style: Theme.of(context).textTheme.titleMedium),
            gap(),
            Row(children: [
              CircleAvatar(radius: 40, backgroundImage: avatar.isNotEmpty ? NetworkImage(avatar) : null),
              const SizedBox(width: 14),
              Text(uname, style: Theme.of(context).textTheme.titleLarge),
            ]),
            gap(16),
            FilledButton(
              onPressed: () => setState(() {
                code = 'earny-${Random().nextInt(900000) + 100000}';
                step = 'verify';
              }),
              child: Text(t('confirm')),
            ),
            gap(8),
            OutlinedButton(onPressed: () => setState(() => step = 'name'), child: Text(t('another'))),
          ]),
        if (step == 'verify')
          box([
            Text(t('verifyTitle'), style: Theme.of(context).textTheme.titleMedium),
            gap(8),
            Text(t('verifyTxt')),
            gap(),
            SelectableText(code,
                textDirection: TextDirection.ltr,
                style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, letterSpacing: 1)),
            if (err.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(err, style: TextStyle(color: cs.error))),
            gap(),
            FilledButton(onPressed: busy ? null : verify, child: Text(t('verify'))),
            gap(8),
            OutlinedButton(onPressed: null, child: Text('${t('google')} (${t('googleSoon')})')),
          ]),
        ]),
        // App icon + spinner while the account is being looked up / verified.
        if (busy) const Positioned.fill(child: LoadingView()),
      ]),
    );
  }
}

// ===== First-time questions =====
class AboutPage extends StatefulWidget {
  const AboutPage({super.key});
  @override
  State<AboutPage> createState() => _AboutPageState();
}

class _AboutPageState extends State<AboutPage> {
  String gender = '', country = '', err = '';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Earny Rewards'), actions: [langButton()]),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text(t('about'), style: Theme.of(context).textTheme.headlineMedium),
        gap(4),
        Text(t('aboutSub')),
        gap(16),
        box([
          Text(t('gender'), style: Theme.of(context).textTheme.titleSmall),
          gap(8),
          SegmentedButton<String>(
            emptySelectionAllowed: true,
            segments: [
              ButtonSegment(value: 'boy', label: Text(t('boy'))),
              ButtonSegment(value: 'girl', label: Text(t('girl'))),
            ],
            selected: gender.isEmpty ? <String>{} : {gender},
            onSelectionChanged: (s) => setState(() => gender = s.isEmpty ? '' : s.first),
          ),
          gap(16),
          Text(t('country'), style: Theme.of(context).textTheme.titleSmall),
          gap(8),
          DropdownButtonFormField<String>(
            value: country.isEmpty ? null : country,
            hint: Text(t('pick')),
            decoration: const InputDecoration(border: OutlineInputBorder()),
            items: [
              for (final c in countries)
                DropdownMenuItem(value: c[0], child: Text(app.lang == 'ar' ? c[1] : c[2])),
            ],
            onChanged: (v) => setState(() => country = v ?? ''),
          ),
          if (err.isNotEmpty)
            Padding(padding: const EdgeInsets.only(top: 8), child: Text(err, style: TextStyle(color: Theme.of(context).colorScheme.error))),
          gap(16),
          FilledButton(
            onPressed: () {
              if (gender.isEmpty || country.isEmpty) {
                setState(() => err = t('needAll'));
                return;
              }
              app.gender = gender;
              app.country = country;
              app.save();
            },
            child: Text(t('start')),
          ),
        ]),
      ]),
    );
  }
}

// ===== Main shell with tabs =====
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});
  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int tab = 0;

  void showNotifs() {
    showModalBottomSheet(
      context: context,
      builder: (_) => SafeArea(
        child: ListView(padding: const EdgeInsets.all(16), children: [
          Text(t('notif'), style: Theme.of(context).textTheme.titleLarge),
          gap(8),
          if (app.notifs.isEmpty) Text(t('noNotif')),
          for (final n in app.notifs) ListTile(leading: const Icon(Icons.notifications_none), title: Text(notifText(n))),
        ]),
      ),
    );
    app.unread = 0;
    app.save();
  }

  @override
  Widget build(BuildContext context) {
    final pages = [const HomeTab(), const WheelTab(), const RedeemTab(), const RewardsTab(), const MeTab()];
    return Scaffold(
      appBar: AppBar(
        title: const Text('Earny Rewards'),
        actions: [
          IconButton(
            onPressed: showNotifs,
            icon: Badge(
              label: Text('${app.unread}'),
              isLabelVisible: app.unread > 0,
              child: const Icon(Icons.notifications_outlined),
            ),
          ),
          langButton(),
        ],
      ),
      body: SafeArea(child: pages[tab]),
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (i) => setState(() => tab = i),
        destinations: [
          NavigationDestination(icon: const Icon(Icons.home_outlined), label: t('home')),
          NavigationDestination(icon: const Icon(Icons.casino_outlined), label: t('wheel')),
          NavigationDestination(icon: const Icon(Icons.redeem_outlined), label: t('redeem')),
          NavigationDestination(icon: const Icon(Icons.emoji_events_outlined), label: L('المكافآت', 'Rewards')),
          NavigationDestination(icon: const Icon(Icons.person_outline), label: t('me')),
        ],
      ),
    );
  }
}

// ===== Home =====
class HomeTab extends StatefulWidget {
  const HomeTab({super.key});
  @override
  State<HomeTab> createState() => _HomeTabState();
}

class _HomeTabState extends State<HomeTab> {
  Timer? timer;
  bool showing = false;

  @override
  void initState() {
    super.initState();
    // Refreshes the "wait Ns" countdown on the button.
    timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  Future<void> watch(BuildContext ctx) async {
    if (app.ads >= dailyAdLimit) {
      snack(ctx, t('limit'));
      return;
    }
    if (showing || app.cooldownLeft() > 0) return;
    showing = true;
    // Points are added automatically the moment the ad is verified as completed.
    final res = await ads.show(onEarned: () {
      app.addPoints(pointsPerAd);
      app.ads++;
      app.bump('ads');
      app.save();
      if (app.haptic) HapticFeedback.mediumImpact();
    });
    showing = false;
    if (!ctx.mounted) return;
    if (res == AdResult.earned) {
      snack(ctx, t('autoAdded', pointsPerAd));
    } else {
      snack(ctx, t(res == AdResult.skipped ? 'adSkipped' : 'adNotReady') + (res == AdResult.notReady && AdService.lastErr.isNotEmpty ? '\n${AdService.lastErr}' : ''));
    }
  }

  @override
  Widget build(BuildContext context) {
    final idx = (app.nextStreak() - 1) % 7;
    final claimed = app.dailyClaimed;
    final cs = Theme.of(context).colorScheme;
    return ListView(padding: const EdgeInsets.all(16), children: [
      box([
        Row(children: [
          avatarView(56),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [Flexible(child: Text(app.name, style: Theme.of(context).textTheme.titleMedium)), const SizedBox(width: 6), badgeIcon()]),
              Text(titleText(), style: Theme.of(context).textTheme.bodySmall),
            ]),
          ),
        ]),
        gap(12),
        levelBar(context),
      ]),
      box([
        Text('${app.points} ${t('points')}', style: Theme.of(context).textTheme.displaySmall?.copyWith(fontWeight: FontWeight.w800)),
        gap(8),
        LinearProgressIndicator(value: (app.ads / dailyAdLimit).clamp(0.0, 1.0)),
        gap(4),
        Text('${t('adsToday')}: ${app.ads} / $dailyAdLimit'),
        gap(),
        FilledButton(
          onPressed: (showing || app.cooldownLeft() > 0) ? null : () => watch(context),
          child: Text(app.cooldownLeft() > 0 ? '${t('wait')} ${app.cooldownLeft()}' : '${t('watch')} +$pointsPerAd'),
        ),
      ]),
      box([
        Text(t('daily'), style: Theme.of(context).textTheme.titleMedium),
        gap(),
        Row(children: [
          for (var i = 0; i < 7; i++)
            Expanded(
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 2),
                padding: const EdgeInsets.symmetric(vertical: 8),
                decoration: BoxDecoration(
                  color: (i < idx || (i == idx && claimed)) ? cs.primary : null,
                  border: Border.all(color: i == idx && !claimed ? cs.primary : cs.outlineVariant, width: i == idx && !claimed ? 2 : 1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Column(children: [
                  Text('${i + 1}', style: TextStyle(fontSize: 10, color: (i < idx || (i == idx && claimed)) ? cs.onPrimary : cs.outline)),
                  Text('${dailyRewards[i]}',
                      style: TextStyle(fontWeight: FontWeight.w700, color: (i < idx || (i == idx && claimed)) ? cs.onPrimary : null)),
                ]),
              ),
            ),
        ]),
        gap(8),
        Text('${claimed ? '${t('claimed')} ' : ''}${app.streak > 0 ? '${app.streak} ${t('streak')}' : ''}'),
        gap(8),
        FilledButton(
          onPressed: claimed ? null : () => app.claimDaily(),
          child: Text('${t('claim')} +${dailyRewards[idx]}'),
        ),
      ]),
    ]);
  }
}

// ===== Wheel =====
class WheelTab extends StatefulWidget {
  const WheelTab({super.key});
  @override
  State<WheelTab> createState() => _WheelTabState();
}

class _WheelTabState extends State<WheelTab> with SingleTickerProviderStateMixin {
  late final AnimationController ctl = AnimationController(vsync: this, duration: const Duration(seconds: 4));
  double from = 0, to = 0;
  bool spinning = false;

  double get angle => from + (to - from) * Curves.easeOutCubic.transform(ctl.value);

  @override
  void dispose() {
    ctl.dispose();
    super.dispose();
  }

  Future<void> spin() async {
    if (spinning || app.lastWheel == today()) return;
    if (app.cooldownLeft() > 0) {
      snack(context, '${t('wait')} ${app.cooldownLeft()}');
      return;
    }
    setState(() => spinning = true);
    var watched = false;
    final res = await ads.show(onEarned: () => watched = true);
    if (!watched) {
      if (mounted) {
        setState(() => spinning = false);
        snack(context, t(res == AdResult.skipped ? 'adSkipped' : 'adNotReady') + (res == AdResult.notReady && AdService.lastErr.isNotEmpty ? '\n${AdService.lastErr}' : ''));
      }
      return;
    }
    final rnd = Random();
    final total = wheelWeights.values.reduce((a, b) => a + b);
    var r = rnd.nextInt(total);
    var val = 5;
    for (final e in wheelWeights.entries) {
      if (r < e.value) {
        val = e.key;
        break;
      }
      r -= e.value;
    }
    final idxs = [for (var i = 0; i < 8; i++) if (wheelValues[i] == val) i];
    final i = idxs[rnd.nextInt(idxs.length)];
    final center = (i + 0.5) * (pi / 4);
    final cur = to % (2 * pi);
    from = cur;
    to = cur + 2 * pi * 5 + (((2 * pi - center) - cur) % (2 * pi));
    // Award first, so leaving the tab mid-spin cannot lose the prize.
    app.addPoints(val);
    app.bump('spins');
    app.lastWheel = today();
    app.notify('won', val);
    app.save();
    ctl.duration = app.lite ? const Duration(milliseconds: 1200) : const Duration(seconds: 4);
    await ctl.forward(from: 0);
    if (mounted) {
      setState(() => spinning = false);
      snack(context, t('won', val));
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final used = app.lastWheel == today();
    return ListView(padding: const EdgeInsets.all(16), children: [
      box([
        Text(t('wheelTitle'), style: Theme.of(context).textTheme.titleLarge),
        Text(t('wheelTxt')),
        gap(16),
        Center(
          child: Stack(alignment: Alignment.topCenter, children: [
            Padding(
              padding: const EdgeInsets.only(top: 22),
              child: AnimatedBuilder(
                animation: ctl,
                builder: (_, __) => Transform.rotate(
                  angle: angle,
                  child: CustomPaint(
                    size: const Size(280, 280),
                    painter: WheelPainter(cs.primary, cs.surfaceContainerHighest, cs.onSurface),
                  ),
                ),
              ),
            ),
            Icon(Icons.arrow_drop_down, size: 56, color: cs.error),
          ]),
        ),
        gap(16),
        FilledButton(
          onPressed: (used || spinning) ? null : spin,
          child: Text(used ? t('spun') : t('spinBtn')),
        ),
      ]),
    ]);
  }
}

class WheelPainter extends CustomPainter {
  final Color a, b, ink;
  WheelPainter(this.a, this.b, this.ink);

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final r = size.width / 2;
    final step = 2 * pi / 8;
    for (var i = 0; i < 8; i++) {
      final start = -pi / 2 + i * step;
      canvas.drawArc(Rect.fromCircle(center: center, radius: r), start, step, true, Paint()..color = i.isEven ? a : b);
      canvas.save();
      canvas.translate(center.dx, center.dy);
      canvas.rotate(start + step / 2);
      final tp = TextPainter(
        text: TextSpan(
          text: '${wheelValues[i]}',
          style: TextStyle(color: i.isEven ? Colors.black87 : ink, fontSize: 22, fontWeight: FontWeight.w800),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(r - 20 - tp.width, -tp.height / 2));
      canvas.restore();
    }
    canvas.drawCircle(
        center, r, Paint()..style = PaintingStyle.stroke..strokeWidth = 4..color = ink);
  }

  @override
  bool shouldRepaint(covariant WheelPainter old) => old.a != a || old.b != b || old.ink != ink;
}

// ===== Redeem =====
class RedeemTab extends StatefulWidget {
  const RedeemTab({super.key});
  @override
  State<RedeemTab> createState() => _RedeemTabState();
}

class _RedeemTabState extends State<RedeemTab> {
  final gp = TextEditingController();
  String err = '', msg = '';
  int robux = minRobux;
  Timer? timer;

  @override
  void initState() {
    super.initState();
    timer = Timer.periodic(const Duration(seconds: 1), (_) {
      app.checkRemind();
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    gp.dispose();
    super.dispose();
  }

  /// Gamepass price = the amount requested (no fee added).
  int gpPrice(int r) => r;

  String fmt(int sec) {
    final h = sec ~/ 3600, m = (sec % 3600) ~/ 60, s = sec % 60;
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(h)}:${two(m)}:${two(s)}';
  }

  void submit() {
    final m = RegExp(r'roblox\.com/(?:[a-z\-]+/)?game-pass/(\d+)', caseSensitive: false).firstMatch(gp.text.trim());
    var done = false;
    setState(() {
      msg = '';
      if (app.redeemLeft() > 0) {
        err = L('انتظر انتهاء العدّاد قبل طلب جديد.', 'Wait for the timer before a new request.');
      } else if (m == null) {
        err = t('badUrl');
      } else if (robux < minRobux) {
        err = t('minErr', minRobux);
      } else if (robux % robuxStep != 0) {
        err = t('stepErr', robuxStep);
      } else if (robux * pointsPerRobux > app.points) {
        err = t('noPts');
      } else {
        err = '';
        app.points -= robux * pointsPerRobux;
        app.history.insert(0, {'robux': robux, 'status': 'pending', 'gp': m.group(1), 'date': today()});
        app.lastRedeemAt = DateTime.now().millisecondsSinceEpoch;
        app.bump('redeems');
        app.save();
        msg = t('sent');
        done = true;
        gp.clear();
        cloud.flush();
      }
    });
    if (done) {
      showDialog(
        context: context,
        builder: (_) => AlertDialog(
          icon: const Icon(Icons.check_circle, color: Colors.green, size: 48),
          title: Text(t('doneTitle')),
          content: Text(t('doneMsg')),
          actions: [TextButton(onPressed: () => Navigator.pop(context), child: Text(t('ok')))],
        ),
      ).then((_) => inter.maybeShow());
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final need = robux * pointsPerRobux;
    final missing = need - app.points;
    final left = app.redeemLeft();
    return ListView(padding: const EdgeInsets.all(16), children: [
      box([
        Text('${app.points} ${t('points')}', style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
        gap(4),
        Text(t('rateTxt', pointsPerRobux * robuxStep), style: Theme.of(context).textTheme.bodySmall),
      ]),
      if (left > 0)
        box([
          Row(children: [
            const Icon(Icons.hourglass_bottom),
            const SizedBox(width: 10),
            Expanded(child: Text(L('الاستبدال التالي بعد', 'Next redeem in'), style: const TextStyle(fontWeight: FontWeight.w700))),
            Text(fmt(left), textDirection: TextDirection.ltr, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
          ]),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(L('ذكّرني عند الانتهاء', 'Remind me when ready')),
            value: app.remind,
            onChanged: (v) {
              app.remind = v;
              app.save();
            },
          ),
        ]),
      box([
        Text(L('اختر المبلغ', 'Choose amount'), style: Theme.of(context).textTheme.titleMedium),
        gap(8),
        Center(child: Text('$robux R\$', textDirection: TextDirection.ltr, style: Theme.of(context).textTheme.displaySmall?.copyWith(fontWeight: FontWeight.w800))),
        Center(child: Text('$need ${t('points')}')),
        Slider(
          value: robux.toDouble(),
          min: minRobux.toDouble(),
          max: maxRobuxSlider.toDouble(),
          divisions: (maxRobuxSlider - minRobux) ~/ robuxStep,
          label: '$robux',
          onChanged: (v) => setState(() => robux = (v / robuxStep).round() * robuxStep),
        ),
        Wrap(spacing: 8, children: [
          for (final q in [5, 10, 25, 50, 100])
            ChoiceChip(label: Text('$q'), selected: robux == q, onSelected: (_) => setState(() => robux = q)),
        ]),
        gap(),
        ClipRRect(borderRadius: BorderRadius.circular(8), child: LinearProgressIndicator(value: (app.points / need).clamp(0.0, 1.0), minHeight: 8)),
        gap(4),
        Text(
          missing > 0 ? L('تحتاج $missing نقطة إضافية', 'You need $missing more points') : L('رصيدك يكفي لهذا المبلغ', 'You have enough points'),
          style: TextStyle(color: missing > 0 ? cs.error : Colors.green, fontWeight: FontWeight.w700),
        ),
      ]),
      box([
        Text(L('كيف يعمل', 'How it works'), style: Theme.of(context).textTheme.titleMedium),
        gap(6),
        Text('1. ${L('في تجربتك على Roblox أنشئ Gamepass.', 'Create a Gamepass in your Roblox experience.')}'),
        Text('2. ${L('اجعل سعره', 'Set its price to')} ${gpPrice(robux)} R\$'),
        Text('3. ${L('الصق رابطه هنا وأرسل الطلب.', 'Paste its link here and send the request.')}'),
        gap(),
        TextField(
          controller: gp,
          textDirection: TextDirection.ltr,
          keyboardType: TextInputType.url,
          decoration: InputDecoration(labelText: t('gpUrl'), border: const OutlineInputBorder(), hintText: 'https://www.roblox.com/game-pass/…'),
        ),
        if (err.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(err, style: TextStyle(color: cs.error))),
        if (msg.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(msg, style: const TextStyle(color: Colors.green))),
        gap(),
        FilledButton(onPressed: (left > 0 || missing > 0) ? null : submit, child: Text(t('submit'))),
      ]),
      box([
        Text(t('history'), style: Theme.of(context).textTheme.titleMedium),
        if (app.history.isEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(t('none'))),
        for (final h in app.history)
          Builder(builder: (_) {
            final st = h['status'] as String;
            final col = st == 'paid' ? Colors.green : (st == 'rejected' ? cs.error : Colors.orange);
            final ic = st == 'paid' ? Icons.check_circle : (st == 'rejected' ? Icons.cancel : Icons.hourglass_top);
            return ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(ic, color: col),
              title: Text('${h['robux']} R\$', textDirection: TextDirection.ltr),
              subtitle: Text('${h['date']} · Pass #${h['gp'] ?? ''}'),
              trailing: Text(t(st), style: TextStyle(color: col, fontWeight: FontWeight.w700)),
            );
          }),
      ]),
    ]);
  }
}

// ===== Account & settings =====
class MeTab extends StatelessWidget {
  const MeTab({super.key});

  @override
  Widget build(BuildContext context) {
    final c = countries.firstWhere((x) => x[0] == app.country, orElse: () => ['', '', '']);
    return ListView(padding: const EdgeInsets.all(16), children: [
      box([
        Row(children: [
          avatarView(64),
          const SizedBox(width: 12),
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(app.name, style: Theme.of(context).textTheme.titleMedium),
            Text(t('account')),
          ]),
        ]),
        const Divider(),
        ListTile(contentPadding: EdgeInsets.zero, title: const Text('Google'), trailing: Text(app.google ? t('linked') : t('notLinked'))),
        ListTile(contentPadding: EdgeInsets.zero, title: Text(t('gender')), trailing: Text(app.gender == 'boy' ? t('boy') : t('girl'))),
        ListTile(contentPadding: EdgeInsets.zero, title: Text(t('country')), trailing: Text(app.lang == 'ar' ? c[1] : c[2])),
      ]),
      box([
        Text(t('settings'), style: Theme.of(context).textTheme.titleMedium),
        gap(),
        Text(t('theme')),
        gap(8),
        SegmentedButton<String>(
          segments: [
            ButtonSegment(value: 'light', label: Text(t('light'))),
            ButtonSegment(value: 'dark', label: Text(t('dark'))),
            ButtonSegment(value: 'system', label: Text(t('system'))),
          ],
          selected: {app.theme},
          onSelectionChanged: (s) {
            app.theme = s.first;
            app.save();
          },
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(t('notifSet')),
          value: app.notifOn,
          onChanged: (v) {
            app.notifOn = v;
            app.save();
          },
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(t('hapticSet')),
          value: app.haptic,
          onChanged: (v) {
            app.haptic = v;
            app.save();
          },
        ),
        gap(8),
        Text(t('langSet')),
        gap(8),
        SegmentedButton<String>(
          segments: const [
            ButtonSegment(value: 'ar', label: Text('العربية')),
            ButtonSegment(value: 'en', label: Text('English')),
          ],
          selected: {app.lang},
          onSelectionChanged: (s) {
            app.lang = s.first;
            app.save();
          },
        ),
        const Divider(),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.delete_sweep_outlined),
          title: Text(t('clearNotifs')),
          onTap: () {
            app.notifs = [];
            app.unread = 0;
            app.save();
          },
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.help_outline),
          title: Text(t('help')),
          onTap: () => showDialog(
            context: context,
            builder: (_) => AlertDialog(
              title: Text(t('help')),
              content: Text(t('helpTxt')
                  .replaceAll('{a}', '$pointsPerAd')
                  .replaceAll('{b}', '$dailyAdLimit')
                  .replaceAll('{c}', '$minRobux')),
              actions: [TextButton(onPressed: () => Navigator.pop(context), child: Text(t('ok')))],
            ),
          ),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(L('وضع الأداء (حركة أقل)', 'Performance mode (less motion)')),
          value: app.lite,
          onChanged: (v) {
            app.lite = v;
            app.save();
          },
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.question_answer_outlined),
          title: Text(L('الأسئلة الشائعة', 'FAQ')),
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const FaqPage())),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.rule),
          title: Text(L('قواعد الاستخدام', 'App rules')),
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const RulesPage())),
        ),
        if (supportContact.isNotEmpty)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.support_agent),
            title: Text(L('الدعم', 'Support')),
            subtitle: Text(supportContact),
            onTap: () => Clipboard.setData(const ClipboardData(text: supportContact)),
          ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.info_outline),
          title: Text(t('aboutApp')),
          trailing: const Text('1.0.0'),
          onTap: () => showAboutDialog(
            context: context,
            applicationName: 'Earny Rewards',
            applicationVersion: '1.0.0',
            applicationLegalese: t('aboutTxt'),
          ),
        ),
      ]),
      OutlinedButton(onPressed: app.logout, child: Text(t('logout'))),
    ]);
  }
}

// ============================================================
// ===== New features: boxes, collection, level, missions =====
// ============================================================

/// Inline bilingual text (used by the newer screens).
String L(String ar, String en) => app.lang == 'ar' ? ar : en;

Widget live(Widget Function(BuildContext) b) =>
    ListenableBuilder(listenable: app, builder: (c, _) => b(c));

const String supportContact = ''; // put your support e-mail here to show a Support row

// ----- Items -----
class Item {
  final String id, cat, rar, ar, en;
  final int color;
  final IconData icon;
  const Item(this.id, this.cat, this.rar, this.ar, this.en, this.color, this.icon);
}

const List<Item> catalog = [
  // Avatar frames
  Item('f_basic', 'frame', 'common', 'إطار عادي', 'Plain frame', 0xFFB0BEC5, Icons.circle_outlined),
  Item('f_green', 'frame', 'common', 'إطار أخضر', 'Green frame', 0xFF4CAF50, Icons.circle_outlined),
  Item('f_blue', 'frame', 'rare', 'إطار أزرق', 'Blue frame', 0xFF2196F3, Icons.circle_outlined),
  Item('f_gold', 'frame', 'rare', 'إطار ذهبي', 'Gold frame', 0xFFF2B705, Icons.circle_outlined),
  Item('f_purple', 'frame', 'epic', 'إطار بنفسجي', 'Purple frame', 0xFF9C27B0, Icons.circle_outlined),
  Item('f_fire', 'frame', 'epic', 'إطار ناري', 'Fire frame', 0xFFFF5722, Icons.circle_outlined),
  Item('f_royal', 'frame', 'legendary', 'إطار ملكي', 'Royal frame', 0xFFFFC107, Icons.circle_outlined),
  // App themes (colour of the whole app)
  Item('t_gold', 'theme', 'common', 'ذهبي', 'Gold', 0xFFF2B705, Icons.palette_outlined),
  Item('t_ocean', 'theme', 'common', 'محيط', 'Ocean', 0xFF0288D1, Icons.palette_outlined),
  Item('t_forest', 'theme', 'rare', 'غابة', 'Forest', 0xFF2E7D32, Icons.palette_outlined),
  Item('t_rose', 'theme', 'rare', 'وردي', 'Rose', 0xFFE91E63, Icons.palette_outlined),
  Item('t_violet', 'theme', 'epic', 'بنفسجي', 'Violet', 0xFF7C4DFF, Icons.palette_outlined),
  Item('t_sunset', 'theme', 'epic', 'غروب', 'Sunset', 0xFFFF6F00, Icons.palette_outlined),
  Item('t_aurora', 'theme', 'legendary', 'شفق', 'Aurora', 0xFF00BFA5, Icons.palette_outlined),
  // Badges
  Item('b_new', 'badge', 'common', 'مبتدئ', 'Rookie', 0xFF90A4AE, Icons.star),
  Item('b_coin', 'badge', 'common', 'جامع العملات', 'Coin lover', 0xFFF2B705, Icons.paid),
  Item('b_bolt', 'badge', 'rare', 'سريع', 'Fast', 0xFF03A9F4, Icons.bolt),
  Item('b_fire', 'badge', 'rare', 'متحمس', 'On fire', 0xFFFF7043, Icons.local_fire_department),
  Item('b_trophy', 'badge', 'rare', 'بطل', 'Champion', 0xFFFFB300, Icons.emoji_events),
  Item('b_shield', 'badge', 'epic', 'حارس', 'Guardian', 0xFF5C6BC0, Icons.shield),
  Item('b_rocket', 'badge', 'epic', 'صاروخ', 'Rocket', 0xFFAB47BC, Icons.rocket_launch),
  Item('b_crown', 'badge', 'legendary', 'تاج', 'Crown', 0xFFFFC107, Icons.workspace_premium),
  // Titles
  Item('ti_new', 'title', 'common', 'مبتدئ', 'Newbie', 0xFF90A4AE, Icons.title),
  Item('ti_collector', 'title', 'common', 'جامع', 'Collector', 0xFF8D6E63, Icons.title),
  Item('ti_lucky', 'title', 'rare', 'محظوظ', 'Lucky', 0xFF26A69A, Icons.title),
  Item('ti_pro', 'title', 'rare', 'محترف', 'Pro', 0xFF42A5F5, Icons.title),
  Item('ti_master', 'title', 'epic', 'سيد الإعلانات', 'Ad master', 0xFFAB47BC, Icons.title),
  Item('ti_legend', 'title', 'legendary', 'ملك الجوائز', 'Prize king', 0xFFFFC107, Icons.title),
];

Item? itemById(String id) {
  for (final i in catalog) {
    if (i.id == id) return i;
  }
  return null;
}

Color rarityColor(String r) {
  switch (r) {
    case 'rare':
      return const Color(0xFF2196F3);
    case 'epic':
      return const Color(0xFF9C27B0);
    case 'legendary':
      return const Color(0xFFFFB300);
    default:
      return const Color(0xFF9E9E9E);
  }
}

String rarityName(String r) {
  switch (r) {
    case 'rare':
      return L('نادر', 'Rare');
    case 'epic':
      return L('ملحمي', 'Epic');
    case 'legendary':
      return L('أسطوري', 'Legendary');
    default:
      return L('عادي', 'Common');
  }
}

String catName(String c) {
  switch (c) {
    case 'frame':
      return L('إطارات', 'Frames');
    case 'theme':
      return L('ثيمات', 'Themes');
    case 'badge':
      return L('شارات', 'Badges');
    case 'title':
      return L('ألقاب', 'Titles');
    default:
      return L('الكل', 'All');
  }
}

String itemName(Item i) => app.lang == 'ar' ? i.ar : i.en;

Widget itemPreview(Item it, {double size = 44}) {
  final c = Color(it.color);
  switch (it.cat) {
    case 'frame':
      return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: c, width: it.rar == 'legendary' ? 6 : 4)),
        child: const Icon(Icons.person, size: 22),
      );
    case 'theme':
      return Container(width: size, height: size, decoration: BoxDecoration(shape: BoxShape.circle, color: c));
    case 'badge':
      return Icon(it.icon, size: size, color: c);
    default:
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(color: c.withOpacity(0.2), borderRadius: BorderRadius.circular(8), border: Border.all(color: c)),
        child: Text(itemName(it), style: TextStyle(fontWeight: FontWeight.w700, color: c, fontSize: 12)),
      );
  }
}

Widget badgeIcon() {
  final b = itemById(app.equipped['badge'] ?? 'b_new');
  if (b == null) return const SizedBox.shrink();
  return Icon(b.icon, size: 18, color: Color(b.color));
}

String titleText() {
  final i = itemById(app.equipped['title'] ?? 'ti_new');
  return i == null ? '' : itemName(i);
}

Widget levelBar(BuildContext context) {
  final lv = app.level;
  final lo = 50 * (lv - 1) * (lv - 1);
  final hi = 50 * lv * lv;
  final v = lv >= 100 ? 1.0 : ((app.totalEarned - lo) / (hi - lo)).clamp(0.0, 1.0);
  return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
      Text('${L('المستوى', 'Level')} $lv', style: const TextStyle(fontWeight: FontWeight.w700)),
      Text(lv >= 100 ? 'MAX' : '${app.totalEarned} / $hi', textDirection: TextDirection.ltr, style: Theme.of(context).textTheme.bodySmall),
    ]),
    const SizedBox(height: 6),
    ClipRRect(borderRadius: BorderRadius.circular(8), child: LinearProgressIndicator(value: v, minHeight: 8)),
  ]);
}

// ----- Boxes -----
class BoxDef {
  final String id, ar, en;
  final int cost;
  final Map<String, int> odds;
  final IconData icon;
  const BoxDef(this.id, this.ar, this.en, this.cost, this.odds, this.icon);
}

const List<BoxDef> boxDefs = [
  BoxDef('basic', 'صندوق عادي', 'Basic box', 150, {'common': 65, 'rare': 30, 'epic': 5}, Icons.card_giftcard),
  BoxDef('premium', 'صندوق مميز', 'Premium box', 400, {'common': 30, 'rare': 45, 'epic': 22, 'legendary': 3}, Icons.auto_awesome),
  BoxDef('legend', 'صندوق أسطوري', 'Legendary box', 1000, {'rare': 20, 'epic': 60, 'legendary': 20}, Icons.workspace_premium),
];

const Map<String, int> dupRefund = {'common': 30, 'rare': 80, 'epic': 200, 'legendary': 500};

String pickRarity(Map<String, int> w) {
  final total = w.values.fold(0, (a, b) => a + b);
  var r = Random().nextInt(total);
  for (final e in w.entries) {
    if (r < e.value) return e.key;
    r -= e.value;
  }
  return 'common';
}

class BoxesPage extends StatelessWidget {
  const BoxesPage({super.key});

  void open(BuildContext context, BoxDef b) {
    if (app.points < b.cost) {
      snack(context, t('noPts'));
      return;
    }
    final rar = pickRarity(b.odds);
    final pool = catalog.where((i) => i.rar == rar).toList();
    final it = pool[Random().nextInt(pool.length)];
    final dup = app.owned.contains(it.id);
    app.points -= b.cost;
    var refund = 0;
    if (dup) {
      refund = dupRefund[rar] ?? 0;
      app.addPoints(refund);
    } else {
      app.owned.add(it.id);
    }
    app.bump('boxes');
    if (app.haptic) HapticFeedback.mediumImpact();
    app.save();
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(dup ? L('عنصر مكرر', 'Duplicate') : L('عنصر جديد!', 'New item!'), textAlign: TextAlign.center),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          itemPreview(it, size: 72),
          const SizedBox(height: 12),
          Text(itemName(it), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          Text('${catName(it.cat)} · ${rarityName(it.rar)}', style: TextStyle(color: rarityColor(it.rar), fontWeight: FontWeight.w700)),
          if (dup) Padding(padding: const EdgeInsets.only(top: 8), child: Text('+$refund ${t('points')}')),
        ]),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              inter.maybeShow();
            },
            child: Text(t('ok')),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return live((context) => Scaffold(
          appBar: AppBar(title: Text(L('الصناديق الغامضة', 'Mystery boxes'))),
          body: ListView(padding: const EdgeInsets.all(16), children: [
            box([
              Text('${app.points} ${t('points')}', style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
              gap(4),
              Text('${L('مجموعتك', 'Your collection')}: ${app.owned.length} / ${catalog.length}'),
              gap(8),
              LinearProgressIndicator(value: app.owned.length / catalog.length),
              gap(4),
              Text(L('العناصر المكررة تعيد لك جزءًا من النقاط.', 'Duplicates give some points back.'), style: Theme.of(context).textTheme.bodySmall),
            ]),
            for (final b in boxDefs)
              box([
                Row(children: [
                  Icon(b.icon, size: 40),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(app.lang == 'ar' ? b.ar : b.en, style: Theme.of(context).textTheme.titleMedium),
                      Wrap(spacing: 8, children: [
                        for (final e in b.odds.entries)
                          Text('${rarityName(e.key)} ${e.value}%', style: TextStyle(fontSize: 12, color: rarityColor(e.key), fontWeight: FontWeight.w700)),
                      ]),
                    ]),
                  ),
                ]),
                gap(),
                FilledButton(
                  onPressed: app.points >= b.cost ? () => open(context, b) : null,
                  child: Text('${L('افتح', 'Open')} · ${b.cost} ${t('points')}'),
                ),
              ]),
          ]),
        ));
  }
}

// ----- Collection -----
class CollectionPage extends StatefulWidget {
  const CollectionPage({super.key});
  @override
  State<CollectionPage> createState() => _CollectionPageState();
}

class _CollectionPageState extends State<CollectionPage> {
  String cat = 'all';

  @override
  Widget build(BuildContext context) {
    return live((context) {
      final cs = Theme.of(context).colorScheme;
      final list = catalog.where((i) => cat == 'all' || i.cat == cat).toList();
      return Scaffold(
        appBar: AppBar(title: Text(L('مجموعتي', 'My collection'))),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          box([
            Text('${app.owned.length} / ${catalog.length}', style: Theme.of(context).textTheme.titleLarge),
            gap(8),
            LinearProgressIndicator(value: app.owned.length / catalog.length),
            gap(8),
            Wrap(spacing: 8, runSpacing: 4, children: [
              for (final c in ['all', 'frame', 'theme', 'badge', 'title'])
                ChoiceChip(label: Text(catName(c)), selected: cat == c, onSelected: (_) => setState(() => cat = c)),
            ]),
          ]),
          GridView.count(
            crossAxisCount: 3,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            childAspectRatio: 0.85,
            children: [
              for (final it in list)
                Builder(builder: (_) {
                  final has = app.owned.contains(it.id);
                  final on = app.equipped[it.cat] == it.id;
                  return InkWell(
                    onTap: () {
                      if (!has) {
                        snack(context, L('افتح صناديق للحصول عليه.', 'Open boxes to get this.'));
                        return;
                      }
                      app.equipped[it.cat] = it.id;
                      app.save();
                    },
                    child: Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        border: Border.all(color: on ? cs.primary : rarityColor(it.rar).withOpacity(0.6), width: on ? 3 : 1),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                        Opacity(opacity: has ? 1 : 0.25, child: Center(child: itemPreview(it, size: 38))),
                        const SizedBox(height: 6),
                        Text(has ? itemName(it) : '???', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                        Text(on ? L('مُفعّل', 'Equipped') : rarityName(it.rar), style: TextStyle(fontSize: 10, color: on ? cs.primary : rarityColor(it.rar))),
                      ]),
                    ),
                  );
                }),
            ],
          ),
        ]),
      );
    });
  }
}

// ----- Achievements -----
class Ach {
  final String id, key, ar, en;
  final int target, reward;
  const Ach(this.id, this.key, this.target, this.reward, this.ar, this.en);
}

const List<Ach> achievements = [
  Ach('a_ads1', 'ads', 1, 10, 'أول إعلان', 'First ad'),
  Ach('a_ads50', 'ads', 50, 100, 'شاهد 50 إعلانًا', 'Watch 50 ads'),
  Ach('a_ads200', 'ads', 200, 300, 'شاهد 200 إعلان', 'Watch 200 ads'),
  Ach('a_pts1k', 'total', 1000, 100, 'اكسب 1,000 نقطة', 'Earn 1,000 points'),
  Ach('a_pts10k', 'total', 10000, 500, 'اكسب 10,000 نقطة', 'Earn 10,000 points'),
  Ach('a_streak7', 'streak', 7, 150, '7 أيام متتالية', '7-day streak'),
  Ach('a_streak30', 'streak', 30, 800, '30 يومًا متتاليًا', '30-day streak'),
  Ach('a_spin10', 'spins', 10, 100, 'لف العجلة 10 مرات', 'Spin the wheel 10 times'),
  Ach('a_box1', 'boxes', 1, 30, 'افتح أول صندوق', 'Open your first box'),
  Ach('a_box25', 'boxes', 25, 200, 'افتح 25 صندوقًا', 'Open 25 boxes'),
  Ach('a_col10', 'owned', 10, 150, 'اجمع 10 عناصر', 'Collect 10 items'),
  Ach('a_quiz20', 'quiz', 20, 150, '20 إجابة صحيحة في الاختبار', '20 correct quiz answers'),
  Ach('a_lvl10', 'level', 10, 200, 'وصول للمستوى 10', 'Reach level 10'),
  Ach('a_redeem1', 'redeems', 1, 100, 'أول طلب استبدال', 'First redeem request'),
];

int achProgress(String key) {
  switch (key) {
    case 'total':
      return app.totalEarned;
    case 'streak':
      return app.streak;
    case 'owned':
      return app.owned.length;
    case 'level':
      return app.level;
    default:
      return app.stats[key] ?? 0;
  }
}

class AchievementsPage extends StatelessWidget {
  const AchievementsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return live((context) {
      final done = achievements.where((a) => app.claimed.contains(a.id)).length;
      return Scaffold(
        appBar: AppBar(title: Text(L('الإنجازات', 'Achievements'))),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          box([
            Text('$done / ${achievements.length}', style: Theme.of(context).textTheme.titleLarge),
            gap(8),
            LinearProgressIndicator(value: done / achievements.length),
          ]),
          for (final a in achievements)
            Builder(builder: (_) {
              final p = achProgress(a.key);
              final ok = p >= a.target;
              final got = app.claimed.contains(a.id);
              return box([
                Row(children: [
                  Icon(got ? Icons.check_circle : Icons.emoji_events_outlined, color: got ? Colors.green : null),
                  const SizedBox(width: 10),
                  Expanded(child: Text(app.lang == 'ar' ? a.ar : a.en, style: const TextStyle(fontWeight: FontWeight.w700))),
                  Text('+${a.reward}', style: const TextStyle(fontWeight: FontWeight.w800)),
                ]),
                gap(8),
                LinearProgressIndicator(value: (p / a.target).clamp(0.0, 1.0)),
                gap(4),
                Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                  Text('${p > a.target ? a.target : p} / ${a.target}', textDirection: TextDirection.ltr, style: Theme.of(context).textTheme.bodySmall),
                  if (got)
                    Text(L('تم الاستلام', 'Claimed'), style: const TextStyle(color: Colors.green))
                  else
                    FilledButton.tonal(
                      onPressed: ok
                          ? () {
                              app.addPoints(a.reward);
                              app.claimed.add(a.id);
                              app.save();
                              snack(context, t('autoAdded', a.reward));
                            }
                          : null,
                      child: Text(L('استلم', 'Claim')),
                    ),
                ]),
              ]);
            }),
        ]),
      );
    });
  }
}

// ----- Weekly missions -----
class Mission {
  final String id, key, ar, en;
  final int target, reward;
  const Mission(this.id, this.key, this.target, this.reward, this.ar, this.en);
}

const List<Mission> missions = [
  Mission('m_ads', 'ads', 20, 60, 'شاهد 20 إعلانًا هذا الأسبوع', 'Watch 20 ads this week'),
  Mission('m_spin', 'spins', 3, 30, 'لف العجلة 3 مرات', 'Spin the wheel 3 times'),
  Mission('m_daily', 'daily', 5, 40, 'استلم المكافأة اليومية 5 مرات', 'Claim the daily bonus 5 times'),
  Mission('m_box', 'boxes', 3, 40, 'افتح 3 صناديق', 'Open 3 boxes'),
  Mission('m_quiz', 'quiz', 10, 50, 'أجب 10 أسئلة صحيحة', 'Answer 10 quiz questions correctly'),
];

class MissionsPage extends StatelessWidget {
  const MissionsPage({super.key});

  @override
  Widget build(BuildContext context) {
    app.rollWeek();
    return live((context) {
      return Scaffold(
        appBar: AppBar(title: Text(L('المهام الأسبوعية', 'Weekly missions'))),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(L('تتجدد كل يوم إثنين.', 'Resets every Monday.'), style: Theme.of(context).textTheme.bodySmall),
          ),
          for (final m in missions)
            Builder(builder: (_) {
              final p = app.wk[m.key] ?? 0;
              final ok = p >= m.target;
              final got = app.wkClaimed.contains(m.id);
              return box([
                Row(children: [
                  Icon(got ? Icons.check_circle : Icons.flag_outlined, color: got ? Colors.green : null),
                  const SizedBox(width: 10),
                  Expanded(child: Text(app.lang == 'ar' ? m.ar : m.en, style: const TextStyle(fontWeight: FontWeight.w700))),
                  Text('+${m.reward}', style: const TextStyle(fontWeight: FontWeight.w800)),
                ]),
                gap(8),
                LinearProgressIndicator(value: (p / m.target).clamp(0.0, 1.0)),
                gap(4),
                Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                  Text('${p > m.target ? m.target : p} / ${m.target}', textDirection: TextDirection.ltr, style: Theme.of(context).textTheme.bodySmall),
                  if (got)
                    Text(L('تم الاستلام', 'Claimed'), style: const TextStyle(color: Colors.green))
                  else
                    FilledButton.tonal(
                      onPressed: ok
                          ? () {
                              app.addPoints(m.reward);
                              app.wkClaimed.add(m.id);
                              app.save();
                              snack(context, t('autoAdded', m.reward));
                            }
                          : null,
                      child: Text(L('استلم', 'Claim')),
                    ),
                ]),
              ]);
            }),
        ]),
      );
    });
  }
}

// ----- Daily quiz -----
class Q {
  final String qAr, qEn;
  final List<String> oAr, oEn;
  final int ans;
  const Q(this.qAr, this.qEn, this.oAr, this.oEn, this.ans);
}

const List<Q> quizBank = [
  Q('كم عدد أيام الأسبوع؟', 'How many days are in a week?', ['5', '6', '7', '8'], ['5', '6', '7', '8'], 2),
  Q('ما أكبر كواكب المجموعة الشمسية؟', 'Which is the largest planet?', ['الأرض', 'المشتري', 'المريخ', 'الزهرة'], ['Earth', 'Jupiter', 'Mars', 'Venus'], 1),
  Q('أي لغة تُبنى بها ألعاب Roblox؟', 'Which language is used to script Roblox games?', ['Swift', 'Ruby', 'Lua', 'Go'], ['Swift', 'Ruby', 'Lua', 'Go'], 2),
  Q('كم عدد القارات؟', 'How many continents are there?', ['5', '6', '7', '8'], ['5', '6', '7', '8'], 2),
  Q('أي هذه الحيوانات من الثدييات؟', 'Which of these is a mammal?', ['سمك السلمون', 'الحوت', 'القرش', 'الأخطبوط'], ['Salmon', 'Whale', 'Shark', 'Octopus'], 1),
  Q('ما عاصمة المغرب؟', 'What is the capital of Morocco?', ['الدار البيضاء', 'مراكش', 'الرباط', 'فاس'], ['Casablanca', 'Marrakesh', 'Rabat', 'Fes'], 2),
  Q('عند أي درجة (°م) يغلي الماء؟', 'At what temperature (°C) does water boil?', ['50', '80', '100', '120'], ['50', '80', '100', '120'], 2),
  Q('كم دقيقة في الساعة؟', 'How many minutes are in an hour?', ['30', '60', '90', '120'], ['30', '60', '90', '120'], 1),
  Q('أي كوكب يُسمى الكوكب الأحمر؟', 'Which planet is the Red Planet?', ['المريخ', 'زحل', 'عطارد', 'نبتون'], ['Mars', 'Saturn', 'Mercury', 'Neptune'], 0),
  Q('ما عاصمة مصر؟', 'What is the capital of Egypt?', ['الإسكندرية', 'القاهرة', 'أسوان', 'الأقصر'], ['Alexandria', 'Cairo', 'Aswan', 'Luxor'], 1),
  Q('ناتج 12 × 3؟', 'What is 12 × 3?', ['24', '36', '38', '42'], ['24', '36', '38', '42'], 1),
  Q('أي غاز تمتصه النباتات؟', 'Which gas do plants absorb?', ['الأكسجين', 'ثاني أكسيد الكربون', 'النيتروجين', 'الهيدروجين'], ['Oxygen', 'Carbon dioxide', 'Nitrogen', 'Hydrogen'], 1),
  Q('أسرع حيوان بري؟', 'Fastest land animal?', ['الأسد', 'الحصان', 'الفهد', 'النمر'], ['Lion', 'Horse', 'Cheetah', 'Tiger'], 2),
  Q('كم ضلعًا للمسدس؟', 'How many sides does a hexagon have?', ['5', '6', '7', '8'], ['5', '6', '7', '8'], 1),
  Q('أكبر المحيطات؟', 'The largest ocean?', ['الأطلسي', 'الهندي', 'الهادئ', 'المتجمد'], ['Atlantic', 'Indian', 'Pacific', 'Arctic'], 2),
];

const int quizPerDay = 3;
const int quizPoints = 5;
const int quizBonus = 10;

class QuizPage extends StatefulWidget {
  const QuizPage({super.key});
  @override
  State<QuizPage> createState() => _QuizPageState();
}

class _QuizPageState extends State<QuizPage> {
  int? picked;

  @override
  void initState() {
    super.initState();
    if (app.quizDay != today()) {
      app.quizDay = today();
      app.quizDone = 0;
      app.quizRight = 0;
      app.save();
    }
  }

  Q current() {
    final day = DateTime.now().millisecondsSinceEpoch ~/ 86400000;
    return quizBank[(day * quizPerDay + app.quizDone) % quizBank.length];
  }

  void answer(int i) {
    if (picked != null) return;
    final q = current();
    setState(() => picked = i);
    final right = i == q.ans;
    if (right) {
      app.addPoints(quizPoints);
      app.quizRight++;
      app.bump('quiz');
    }
    app.quizDone++;
    if (app.quizDone >= quizPerDay && app.quizRight == quizPerDay) app.addPoints(quizBonus);
    app.save();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text(L('الاختبار اليومي', 'Daily quiz'))),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        if (app.quizDone >= quizPerDay && picked == null)
          box([
            const Icon(Icons.check_circle, color: Colors.green, size: 56),
            gap(),
            Text(L('أنهيت اختبار اليوم', "You finished today's quiz"), textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleLarge),
            gap(8),
            Text('${app.quizRight} / $quizPerDay ${L('إجابات صحيحة', 'correct')}', textAlign: TextAlign.center),
            gap(4),
            Text(L('عد غدًا لأسئلة جديدة.', 'Come back tomorrow for new questions.'), textAlign: TextAlign.center),
          ])
        else
          Builder(builder: (_) {
            // While an answer is being revealed, show the question that was answered.
            final shown = picked != null ? quizBank[((DateTime.now().millisecondsSinceEpoch ~/ 86400000) * quizPerDay + app.quizDone - 1) % quizBank.length] : current();
            final n = picked != null ? app.quizDone : app.quizDone + 1;
            return box([
              Text('${L('سؤال', 'Question')} $n / $quizPerDay', style: Theme.of(context).textTheme.bodySmall),
              gap(8),
              Text(app.lang == 'ar' ? shown.qAr : shown.qEn, style: Theme.of(context).textTheme.titleLarge),
              gap(),
              for (var i = 0; i < shown.oAr.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      backgroundColor: picked == null
                          ? null
                          : i == shown.ans
                              ? Colors.green.withOpacity(0.25)
                              : (i == picked ? cs.error.withOpacity(0.25) : null),
                    ),
                    onPressed: picked == null ? () => answer(i) : null,
                    child: Text(app.lang == 'ar' ? shown.oAr[i] : shown.oEn[i]),
                  ),
                ),
              if (picked != null) ...[
                gap(4),
                Text(picked == shown.ans ? '${L('صحيح!', 'Correct!')} +$quizPoints' : L('إجابة خاطئة.', 'Wrong answer.'),
                    style: TextStyle(fontWeight: FontWeight.w700, color: picked == shown.ans ? Colors.green : cs.error)),
                gap(),
                FilledButton(
                  onPressed: () {
                    setState(() => picked = null);
                    if (app.quizDone >= quizPerDay) inter.maybeShow();
                  },
                  child: Text(app.quizDone >= quizPerDay ? L('إنهاء', 'Finish') : L('التالي', 'Next')),
                ),
              ],
            ]);
          }),
        box([
          Text(L('كل إجابة صحيحة = $quizPoints نقاط، وإجابة الأسئلة الثلاثة كلها صحيحة = +$quizBonus إضافية.',
              'Each correct answer = $quizPoints points. All $quizPerDay correct = +$quizBonus bonus.')),
        ]),
      ]),
    );
  }
}

// ----- Rewards tab -----
class RewardsTab extends StatelessWidget {
  const RewardsTab({super.key});

  Widget tile(BuildContext context, IconData icon, String title, String sub, Widget page) {
    return ListTile(
      leading: Icon(icon, size: 30),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
      subtitle: Text(sub),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => page)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final doneA = achievements.where((a) => app.claimed.contains(a.id)).length;
    return ListView(padding: const EdgeInsets.all(16), children: [
      box([
        Row(children: [
          avatarView(56),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [Flexible(child: Text(app.name, style: Theme.of(context).textTheme.titleMedium)), const SizedBox(width: 6), badgeIcon()]),
              Text(titleText(), style: Theme.of(context).textTheme.bodySmall),
            ]),
          ),
        ]),
        gap(12),
        levelBar(context),
      ]),
      Card(
        child: Column(children: [
          tile(context, Icons.inventory_2_outlined, L('الصناديق الغامضة', 'Mystery boxes'), L('افتح صناديق بنقاطك', 'Open boxes with points'), const BoxesPage()),
          const Divider(height: 1),
          tile(context, Icons.collections_bookmark_outlined, L('مجموعتي', 'My collection'), '${app.owned.length} / ${catalog.length}', const CollectionPage()),
          const Divider(height: 1),
          tile(context, Icons.emoji_events_outlined, L('الإنجازات', 'Achievements'), '$doneA / ${achievements.length}', const AchievementsPage()),
          const Divider(height: 1),
          tile(context, Icons.flag_outlined, L('المهام الأسبوعية', 'Weekly missions'), L('نقاط إضافية كل أسبوع', 'Extra points every week'), const MissionsPage()),
          const Divider(height: 1),
          tile(context, Icons.quiz_outlined, L('الاختبار اليومي', 'Daily quiz'), L('3 أسئلة كل يوم', '3 questions every day'), const QuizPage()),
          const Divider(height: 1),
          tile(context, Icons.leaderboard_outlined, L('لوحة المتصدرين', 'Leaderboard'), L('أعلى اللاعبين', 'Top players'), const LeaderboardPage()),
        ]),
      ),
    ]);
  }
}

// ----- FAQ / Rules -----
class FaqPage extends StatelessWidget {
  const FaqPage({super.key});

  @override
  Widget build(BuildContext context) {
    final items = [
      [
        L('كيف أكسب النقاط؟', 'How do I earn points?'),
        L('شاهد الإعلانات حتى نهايتها، لُف العجلة، استلم المكافأة اليومية، أنهِ المهام والاختبار اليومي.',
            'Watch ads to the end, spin the wheel, claim the daily bonus, finish missions and the daily quiz.')
      ],
      [
        L('كيف أستبدل النقاط؟', 'How do I redeem?'),
        L('أنشئ Gamepass في تجربتك بالسعر الذي يظهر لك في صفحة الاستبدال، ثم الصق رابطه وأرسل الطلب.',
            'Create a Gamepass in your experience at the price shown on the Redeem page, paste its link, and send the request.')
      ],
      [
        L('لماذا طلبي قيد المراجعة؟', 'Why is my request pending?'),
        L('تتم مراجعة الطلبات يدويًا وقد تستغرق بضعة أيام.', 'Requests are reviewed manually and may take a few days.')
      ],
      [
        L('لماذا لا يظهر الإعلان؟', "Why doesn't the ad show?"),
        L('قد لا يتوفر إعلان في بعض الأوقات. تأكد من الإنترنت وجرّب بعد لحظات.', 'An ad may not be available at times. Check your connection and try again shortly.')
      ],
      [
        L('هل يمكنني استخدام أكثر من حساب؟', 'Can I use more than one account?'),
        L('لا، يُسمح بحساب واحد لكل جهاز.', 'No. One account per device is allowed.')
      ],
    ];
    return Scaffold(
      appBar: AppBar(title: Text(L('الأسئلة الشائعة', 'FAQ'))),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        for (final i in items)
          Card(child: ExpansionTile(title: Text(i[0]), childrenPadding: const EdgeInsets.all(16), children: [Align(alignment: AlignmentDirectional.centerStart, child: Text(i[1]))])),
      ]),
    );
  }
}

class RulesPage extends StatelessWidget {
  const RulesPage({super.key});

  @override
  Widget build(BuildContext context) {
    final rules = [
      [
        L('مشاهدة الإعلان كاملًا', 'Watch ads completely'),
        L('تُضاف النقاط فقط عند مشاهدة الإعلان حتى نهايته. إغلاقه مبكرًا لا يعطي نقاطًا.', 'Points are added only when an ad is watched to the end. Closing early gives no points.')
      ],
      [
        L('حساب واحد لكل جهاز', 'One account per device'),
        L('محاولة إنشاء أكثر من حساب أو التلاعب بالنقاط قد تؤدي إلى إلغاء المكافآت أو الحظر.', 'Creating multiple accounts or manipulating points may lead to reversed rewards or a ban.')
      ],
      [
        L('لا تضغط على الإعلانات عمدًا', "Don't click ads on purpose"),
        L('المطلوب هو المشاهدة فقط. النقر المتعمد على الإعلانات مخالف لسياسات الإعلانات.', 'Just watch. Deliberately clicking ads violates ad policies.')
      ],
      [
        L('احترام الآخرين', 'Respectful behavior'),
        L('الألفاظ المسيئة أو الاحتيال ممنوعان.', 'Abusive language and fraud are not allowed.')
      ],
      [
        L('الاستبدال', 'Redemption'),
        L('الطلبات تُراجَع يدويًا، وللمراجعة الحق في رفض أي طلب مخالف للقواعد.', 'Requests are reviewed manually and any request that breaks the rules may be rejected.')
      ],
      [
        L('إخلاء مسؤولية', 'Disclaimer'),
        L('Earny Rewards غير تابع لشركة Roblox ولا مدعوم منها. "Roblox" و"Robux" علامات تجارية لأصحابها.',
            'Earny Rewards is not affiliated with or endorsed by Roblox. "Roblox" and "Robux" are trademarks of their owners.')
      ],
    ];
    return Scaffold(
      appBar: AppBar(title: Text(L('قواعد الاستخدام', 'App rules'))),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        for (final r in rules)
          box([
            Text(r[0], style: Theme.of(context).textTheme.titleMedium),
            gap(6),
            Text(r[1]),
          ]),
      ]),
    );
  }
}

// ============================================================
// ===== Firebase (cloud) =====================================
// ============================================================
// Everything here is wrapped in try/catch: if Firebase is not reachable
// the app keeps working locally and retries later.
class Cloud {
  bool ok = false;
  String uid = '';
  StreamSubscription? _sub;
  Timer? _bt;
  bool _flushing = false;

  Future<void> init() async {
    try {
      await Firebase.initializeApp();
      final auth = FirebaseAuth.instance;
      final u = auth.currentUser ?? (await auth.signInAnonymously()).user;
      uid = u?.uid ?? '';
      ok = uid.isNotEmpty;
    } catch (_) {
      ok = false;
    }
  }

  /// Sends redeem requests that have not reached the server yet.
  Future<void> flush() async {
    if (!ok || _flushing) return;
    _flushing = true;
    try {
      for (final h in app.history) {
        if (h['rid'] != null) continue;
        try {
          final r = (h['robux'] ?? 0) as int;
          final ref = await FirebaseFirestore.instance.collection('requests').add({
            'uid': uid,
            'name': app.name,
            'userId': app.userId,
            'country': app.country,
            'robux': r,
            'gpId': h['gp'],
            'gpUrl': 'https://www.roblox.com/game-pass/${h['gp']}',
            'gpPrice': r,
            'status': 'pending',
            'created': FieldValue.serverTimestamp(),
          });
          h['rid'] = ref.id;
          app.save();
        } catch (_) {}
      }
    } finally {
      _flushing = false;
    }
  }

  /// Listens to the status of my requests (paid / rejected) set by the owner.
  void watch() {
    if (!ok || _sub != null) return;
    try {
      _sub = FirebaseFirestore.instance.collection('requests').where('uid', isEqualTo: uid).snapshots().listen((snap) {
        var changed = false;
        for (final d in snap.docs) {
          final st = (d.data()['status'] ?? 'pending') as String;
          for (final h in app.history) {
            if (h['rid'] != d.id || h['status'] == st) continue;
            h['status'] = st;
            changed = true;
            final r = (h['robux'] ?? 0) as int;
            if (st == 'paid') app.notify('paid', r);
            if (st == 'rejected' && h['refunded'] != true) {
              h['refunded'] = true;
              app.points += r * pointsPerRobux;
              app.notify('rejected', r);
            }
          }
        }
        if (changed) app.save();
      }, onError: (_) {});
    } catch (_) {}
  }

  /// Publishes my public leaderboard row (name, avatar, level, total).
  void scheduleBoard() {
    if (!ok || !app.loggedIn) return;
    _bt?.cancel();
    _bt = Timer(const Duration(seconds: 15), () async {
      try {
        await FirebaseFirestore.instance.collection('board').doc(uid).set({
          'name': app.name,
          'avatar': app.avatarUrl,
          'level': app.level,
          'total': app.totalEarned,
          'updated': FieldValue.serverTimestamp(),
        });
      } catch (_) {}
    });
  }
}

final Cloud cloud = Cloud();

class LeaderboardPage extends StatefulWidget {
  const LeaderboardPage({super.key});
  @override
  State<LeaderboardPage> createState() => _LeaderboardPageState();
}

class _LeaderboardPageState extends State<LeaderboardPage> {
  Future<List<Map<String, dynamic>>>? f;

  @override
  void initState() {
    super.initState();
    f = load();
  }

  Future<List<Map<String, dynamic>>> load() async {
    final q = await FirebaseFirestore.instance.collection('board').orderBy('total', descending: true).limit(50).get();
    return [
      for (final d in q.docs) {...d.data(), 'id': d.id},
    ];
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(L('لوحة المتصدرين', 'Leaderboard')),
        actions: [IconButton(onPressed: () => setState(() => f = load()), icon: const Icon(Icons.refresh))],
      ),
      body: !cloud.ok
          ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(L('لا يوجد اتصال بالخادم الآن.', 'Server not reachable right now.'))))
          : FutureBuilder<List<Map<String, dynamic>>>(
              future: f,
              builder: (context, snap) {
                if (snap.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
                if (snap.hasError || snap.data == null) return Center(child: Text(L('تعذر تحميل القائمة.', 'Could not load the list.')));
                final rows = snap.data!;
                if (rows.isEmpty) return Center(child: Text(L('لا يوجد لاعبون بعد.', 'No players yet.')));
                return ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: rows.length,
                  itemBuilder: (_, i) {
                    final r = rows[i];
                    final me = r['id'] == cloud.uid;
                    final av = (r['avatar'] ?? '') as String;
                    return Card(
                      color: me ? Theme.of(context).colorScheme.primaryContainer : null,
                      child: ListTile(
                        leading: Row(mainAxisSize: MainAxisSize.min, children: [
                          SizedBox(width: 28, child: Text('${i + 1}', style: const TextStyle(fontWeight: FontWeight.w800))),
                          CircleAvatar(backgroundImage: av.isNotEmpty ? NetworkImage(av) : null, child: av.isEmpty ? const Icon(Icons.person) : null),
                        ]),
                        title: Text('${r['name'] ?? ''}'),
                        subtitle: Text('${L('المستوى', 'Level')} ${r['level'] ?? 1}'),
                        trailing: Text('${r['total'] ?? 0}', style: const TextStyle(fontWeight: FontWeight.w800)),
                      ),
                    );
                  },
                );
              },
            ),
    );
  }
}
