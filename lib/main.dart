// Earny Rewards - phase 1: runs fully on the phone (no server yet).
// Real: Roblox username lookup, avatar, profile-code verification, AdMob rewarded ads (TEST ids).
// Local only (phase 2 moves these to Firebase): points, daily bonus, wheel, redeem requests.
import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

// ===== Economy settings (example values) =====
const int pointsPerAd = 10;
const int pointsPerRobux = 60; // 300 points = 5 Robux
const int robuxStep = 5; // redeem in multiples of 5 Robux
const int minRobux = 10;
const int dailyAdLimit = 30;
const int adCooldownSeconds = 5; // wait between one ad and the next
// An ad only counts if the reward arrives after at least this much watch time.
const Duration minAdWatch = Duration(seconds: 3);
const List<int> dailyRewards = [10, 15, 20, 25, 30, 40, 60];
const List<int> wheelValues = [5, 10, 20, 5, 10, 20, 5, 10];
const Map<int, int> wheelWeights = {5: 50, 10: 35, 20: 15};

// Google's public TEST rewarded ad unit. Replace with your own before publishing.
const String rewardedAdUnit = 'ca-app-pub-8405143266485968/4437330531';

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
    'rateTxt': '{n} نقطة = 5 روبوكس (قبل رسوم روبلوكس 30%)',
    'gpUrl': 'رابط الـ Gamepass',
    'gpHelp': 'أنشئ Gamepass في تجربتك بسعر يساوي المبلغ مقسومًا على 0.7، ثم الصق رابطه.',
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
    'helpTxt': 'كل إعلان تشاهده للنهاية = {a} نقاط تُضاف تلقائيًا. الحد اليومي {b} إعلانًا. كل 300 نقطة = 5 روبوكس، والحد الأدنى للاستبدال {c} روبوكس. تتم مراجعة طلبات الاستبدال يدويًا.',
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
    'rateTxt': '{n} points = 5 Robux (before Roblox 30% fee)',
    'gpUrl': 'Gamepass link',
    'gpHelp': 'Create a Gamepass in your experience priced at the amount divided by 0.7, then paste its link.',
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
    'helpTxt': 'Every ad you watch to the end = {a} points, added automatically. Daily limit is {b} ads. Every 300 points = 5 Robux, and the minimum redemption is {c} Robux. Redemption requests are reviewed manually.',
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
      } catch (_) {}
    }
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
        }));
    notifyListeners();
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
    points += dailyRewards[(st - 1) % 7];
    save();
  }
}

final AppState app = AppState();

// ===== Rewarded ads (AdMob) =====
enum AdResult { earned, skipped, notReady }

class AdService {
  RewardedAd? _ad;
  bool _loading = false;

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
    const seed = Color(0xFFF2B705);
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) {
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

Widget avatarView(double size) => CircleAvatar(
      radius: size / 2,
      backgroundImage: app.avatarUrl.isNotEmpty ? NetworkImage(app.avatarUrl) : null,
      child: app.avatarUrl.isEmpty ? const Icon(Icons.person) : null,
    );

String notifText(Map<String, dynamic> m) {
  final k = m['k'] as String;
  final n = (m['n'] ?? 0) as int;
  if (k == 'daily') return t('nDaily');
  if (k == 'paid') return t('nPaid', n);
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
    final pages = [const HomeTab(), const WheelTab(), const RedeemTab(), const MeTab()];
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
      app.points += pointsPerAd;
      app.ads++;
      app.save();
      if (app.haptic) HapticFeedback.mediumImpact();
    });
    showing = false;
    if (!ctx.mounted) return;
    if (res == AdResult.earned) {
      snack(ctx, t('autoAdded', pointsPerAd));
    } else {
      snack(ctx, t(res == AdResult.skipped ? 'adSkipped' : 'adNotReady'));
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
          Text(app.name, style: Theme.of(context).textTheme.titleMedium),
        ]),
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
        snack(context, t(res == AdResult.skipped ? 'adSkipped' : 'adNotReady'));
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
    app.points += val;
    app.lastWheel = today();
    app.notify('won', val);
    app.save();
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
  final am = TextEditingController();
  String err = '', msg = '';

  void submit() {
    final m = RegExp(r'roblox\.com/(?:[a-z\-]+/)?game-pass/(\d+)', caseSensitive: false).firstMatch(gp.text.trim());
    final robux = int.tryParse(am.text.trim()) ?? 0;
    var done = false;
    setState(() {
      msg = '';
      if (m == null) {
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
        app.save();
        msg = t('sent');
        done = true;
        gp.clear();
        am.clear();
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
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return ListView(padding: const EdgeInsets.all(16), children: [
      box([
        Text(t('rate'), style: Theme.of(context).textTheme.titleMedium),
        Text(t('rateTxt', pointsPerRobux * robuxStep)),
        gap(8),
        Text('${app.points} ${t('points')}', style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
      ]),
      box([
        TextField(
          controller: gp,
          textDirection: TextDirection.ltr,
          keyboardType: TextInputType.url,
          decoration: InputDecoration(labelText: t('gpUrl'), border: const OutlineInputBorder(), hintText: 'https://www.roblox.com/game-pass/…'),
        ),
        gap(4),
        Text(t('gpHelp'), style: Theme.of(context).textTheme.bodySmall),
        gap(),
        TextField(
          controller: am,
          textDirection: TextDirection.ltr,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(labelText: t('amount'), border: const OutlineInputBorder(), hintText: '$minRobux'),
        ),
        if (err.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(err, style: TextStyle(color: cs.error))),
        if (msg.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(msg, style: const TextStyle(color: Colors.green))),
        gap(),
        FilledButton(onPressed: submit, child: Text(t('submit'))),
      ]),
      box([
        Text(t('history'), style: Theme.of(context).textTheme.titleMedium),
        if (app.history.isEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(t('none'))),
        for (final h in app.history)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text('${h['robux']} R\$', textDirection: TextDirection.ltr),
            subtitle: Text('${h['date']}'),
            trailing: Chip(label: Text(t(h['status'] as String))),
          ),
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
