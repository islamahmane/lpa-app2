import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

// ====== بيانات مشروع Supabase ======
const supabaseUrl = 'https://bmraaihigryqrgeogzzb.supabase.co';
const supabaseAnonKey = 'sb_publishable_HsQJ3e2nqw3dbslLS9AJQQ_6VeleyMp';
// ==================================

const brand = Color(0xFF4F7F3A);

// القيم المخزّنة في القاعدة (تبقى كما هي) وأسماؤها المعروضة بالعربية
const defaultStatuses = [
  'nouveau',
  'appelé',
  'confirmé',
  'en route',
  'livré',
  'sans réponse',
  'annulé',
];
const statusNames = <String, String>{
  'nouveau': 'جديد',
  'appelé': 'اتصلنا',
  'confirmé': 'مؤكد',
  'en route': 'في الطريق',
  'livré': 'تم التسليم',
  'sans réponse': 'لم يرد',
  'annulé': 'ملغي',
};
const statusColors = <String, Color>{
  'nouveau': Colors.blue,
  'appelé': Colors.orange,
  'confirmé': Colors.teal,
  'en route': Colors.purple,
  'livré': Colors.green,
  'sans réponse': Colors.brown,
  'annulé': Colors.red,
};
String stName(String s) => statusNames[s] ?? s;
Color stColor(String s) => statusColors[s] ?? Colors.grey;

SupabaseClient get db => Supabase.instance.client;

String errText(Object e) {
  final s = e.toString();
  if (s.contains('bad_code')) return 'الكود غير صحيح';
  if (s.contains('forbidden')) return 'ليست لديك صلاحية';
  if (s.contains('bad_slug')) {
    return 'المعرّف: أحرف إنجليزية صغيرة وأرقام وشرطة فقط (3-40)';
  }
  if (s.contains('duplicate key')) return 'هذا المعرّف مستعمل من قبل';
  if (s.contains('SocketException') ||
      s.contains('ClientException') ||
      s.contains('Failed host lookup')) {
    return 'لا يوجد اتصال بالإنترنت';
  }
  return 'حدث خطأ، حاول مجدداً';
}

bool isBadCode(Object e) => e.toString().contains('bad_code');

// ---------------- الجلسة ----------------
class Session {
  static String code = '', role = '', storeId = '', storeName = '';
  static Map<String, dynamic> config = {};
  static bool get isOwner => role == 'owner';
  static bool get canManage => role == 'owner' || role == 'admin';

  static Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    code = p.getString('code') ?? '';
    role = p.getString('role') ?? '';
    storeId = p.getString('store_id') ?? '';
    storeName = p.getString('store_name') ?? '';
    try {
      final c = p.getString('config');
      config = c == null ? {} : Map<String, dynamic>.from(jsonDecode(c) as Map);
    } catch (_) {
      config = {};
    }
  }

  static Future<void> save(Map<String, dynamic> d, String c) async {
    code = c;
    role = '${d['role']}';
    storeId = '${d['store_id'] ?? ''}';
    storeName = '${d['name'] ?? ''}';
    config = d['config'] is Map
        ? Map<String, dynamic>.from(d['config'] as Map)
        : <String, dynamic>{};
    final p = await SharedPreferences.getInstance();
    await p.setString('code', code);
    await p.setString('role', role);
    await p.setString('store_id', storeId);
    await p.setString('store_name', storeName);
    await p.setString('config', jsonEncode(config));
  }

  static Future<void> clear() async {
    code = role = storeId = storeName = '';
    config = {};
    final p = await SharedPreferences.getInstance();
    await p.clear();
  }
}

String roleName(String r) {
  switch (r) {
    case 'owner':
      return 'المالك';
    case 'admin':
      return 'الأدمين';
    case 'worker':
      return 'عامل';
    default:
      return r;
  }
}

// ---------------- أدوات عامة ----------------
void toast(BuildContext c, String m) =>
    ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(m)));

String fmtTime(dynamic iso) {
  final t = DateTime.tryParse('$iso')?.toLocal();
  if (t == null) return '';
  String p(int n) => n.toString().padLeft(2, '0');
  return '${p(t.day)}/${p(t.month)} ${p(t.hour)}:${p(t.minute)}';
}

String fmtPhone(String p) => RegExp(r'^\d{10}$').hasMatch(p)
    ? '${p.substring(0, 4)} ${p.substring(4, 6)} ${p.substring(6, 8)} ${p.substring(8)}'
    : p;

Future<void> callPhone(String p) => launchUrl(Uri(scheme: 'tel', path: p));

Widget statusChip(String st) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
          color: stColor(st).withOpacity(0.15),
          borderRadius: BorderRadius.circular(12)),
      child: Text(stName(st),
          style: TextStyle(
              color: stColor(st), fontWeight: FontWeight.bold, fontSize: 12)),
    );

Future<bool> confirm(BuildContext c, String msg) async {
  final r = await showDialog<bool>(
      context: c,
      builder: (ctx) => AlertDialog(content: Text(msg), actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('إلغاء')),
            TextButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('تأكيد')),
          ]));
  return r ?? false;
}

Future<String?> askText(BuildContext c, String title,
    {String hint = '', bool ltr = false}) {
  final ctrl = TextEditingController();
  return showDialog<String>(
      context: c,
      builder: (ctx) => AlertDialog(
            title: Text(title),
            content: TextField(
              controller: ctrl,
              autofocus: true,
              decoration: InputDecoration(hintText: hint),
              textDirection: ltr ? TextDirection.ltr : null,
            ),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('إلغاء')),
              TextButton(
                  onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
                  child: const Text('موافق')),
            ],
          ));
}

Future<void> showCode(BuildContext c, String title, String code,
    {String? note}) {
  return showDialog<void>(
      context: c,
      builder: (ctx) => AlertDialog(
            title: Text(title),
            content: Column(mainAxisSize: MainAxisSize.min, children: [
              if (note != null)
                Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(note)),
              SelectableText(code,
                  textDirection: TextDirection.ltr,
                  style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 2)),
            ]),
            actions: [
              TextButton(
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: code));
                    toast(ctx, 'تم النسخ');
                  },
                  child: const Text('نسخ')),
              TextButton(
                  onPressed: () => Navigator.pop(ctx), child: const Text('تم')),
            ],
          ));
}

void goLogin(BuildContext c) => Navigator.pushAndRemoveUntil(
    c, MaterialPageRoute(builder: (_) => const LoginPage()), (_) => false);

Widget homeFor() {
  if (Session.isOwner) return const OwnerPage();
  return StorePage(
    storeId: Session.storeId,
    storeName: Session.storeName,
    config: Session.config,
    ownerView: false,
  );
}

// ---------------- أدوات بيانات الطلب (حقول مرنة) ----------------
Map<String, dynamic> dataOf(Map<String, dynamic> o) => o['data'] is Map
    ? Map<String, dynamic>.from(o['data'] as Map)
    : <String, dynamic>{};

// الترتيب حسب _order الذي ترسله صفحة الهبوط، وتُخفى المفاتيح التي تبدأ بـ _
List<String> orderedKeys(Map<String, dynamic> d) {
  final order = d['_order'] is List
      ? (d['_order'] as List).map((e) => '$e').toList()
      : <String>[];
  final keys = d.keys.where((k) => !k.startsWith('_')).toList();
  keys.sort((a, b) {
    final ia = order.indexOf(a);
    final ib = order.indexOf(b);
    return (ia < 0 ? 9999 : ia).compareTo(ib < 0 ? 9999 : ib);
  });
  return keys;
}

String? phoneKey(Map<String, dynamic> d) {
  for (final k in orderedKeys(d)) {
    final l = k.toLowerCase();
    if (l.contains('phone') ||
        l.contains('mobile') ||
        l == 'tel' ||
        l.contains('هاتف') ||
        l.contains('جوال') ||
        l.contains('téléphone') ||
        l.contains('telephone')) {
      if ('${d[k]}'.trim().isNotEmpty) return k;
    }
  }
  return null;
}

String? phoneOf(Map<String, dynamic> d) {
  final k = phoneKey(d);
  return k == null ? null : '${d[k]}'.trim();
}

String digits(String s) => s.replaceAll(RegExp(r'[^0-9]'), '');

String nameOf(Map<String, dynamic> d) {
  for (final k in orderedKeys(d)) {
    final l = k.toLowerCase();
    if (l.contains('اسم') || l.contains('name') || l.contains('nom')) {
      final v = '${d[k]}'.trim();
      if (v.isNotEmpty) return v;
    }
  }
  return '';
}

String summaryOf(Map<String, dynamic> d) {
  final pk = phoneKey(d);
  String? pick(bool Function(String) test) {
    for (final k in orderedKeys(d)) {
      if (k != pk && test(k.toLowerCase())) {
        final v = '${d[k]}'.trim();
        if (v.isNotEmpty) return v;
      }
    }
    return null;
  }

  final parts = <String>[];
  final w = pick((k) => k.contains('ولاية') || k.contains('wilaya'));
  final t = pick((k) => k.contains('مجموع') || k.contains('total'));
  if (w != null) parts.add(w);
  if (t != null) parts.add(t);
  if (parts.isEmpty) {
    for (final k in orderedKeys(d)) {
      if (k == pk) continue;
      final l = k.toLowerCase();
      if (l.contains('اسم') || l.contains('name')) continue;
      final v = '${d[k]}'.trim();
      if (v.isNotEmpty) parts.add(v);
      if (parts.length == 2) break;
    }
  }
  return parts.join(' · ');
}

String searchText(Map<String, dynamic> o) {
  final d = dataOf(o);
  final vals = orderedKeys(d).map((k) => '${d[k]}').join(' ');
  return '$vals ${stName('${o['status']}')}'.toLowerCase();
}

// ---------------- التطبيق ----------------
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(url: supabaseUrl, anonKey: supabaseAnonKey);
  await Session.load();
  runApp(const LpaApp());
}

class LpaApp extends StatelessWidget {
  const LpaApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'LPA',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(colorSchemeSeed: brand, useMaterial3: true),
        builder: (c, child) =>
            Directionality(textDirection: TextDirection.rtl, child: child!),
        home: (Session.code.isEmpty || Session.role.isEmpty)
            ? const LoginPage()
            : homeFor(),
      );
}

// ---------------- الدخول ----------------
class LoginPage extends StatefulWidget {
  const LoginPage({super.key});
  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final ctl = TextEditingController();
  bool busy = false;
  String? err;

  Future<Map<String, dynamic>?> tryLogin(String code) async {
    try {
      final r = await db.rpc('lpa_login', params: {'p_code': code});
      return Map<String, dynamic>.from(r as Map);
    } on PostgrestException catch (e) {
      if (e.message.contains('bad_code')) return null;
      rethrow;
    }
  }

  Future<void> login() async {
    final c = ctl.text.trim();
    if (c.isEmpty) return;
    setState(() {
      busy = true;
      err = null;
    });
    try {
      var used = c;
      var d = await tryLogin(c);
      // أكواد الأدمين والعمال بأحرف كبيرة: نجرّبها إن كُتبت بأحرف صغيرة
      if (d == null && c != c.toUpperCase()) {
        used = c.toUpperCase();
        d = await tryLogin(used);
      }
      if (!mounted) return;
      if (d == null) {
        setState(() {
          busy = false;
          err = 'الكود غير صحيح';
        });
        return;
      }
      await Session.save(d, used);
      if (!mounted) return;
      Navigator.pushReplacement(
          context, MaterialPageRoute(builder: (_) => homeFor()));
    } catch (e) {
      if (mounted) {
        setState(() {
          busy = false;
          err = errText(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(28),
            child: Column(children: [
              const Text('LPA',
                  style: TextStyle(
                      fontSize: 64,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 6,
                      color: brand)),
              const SizedBox(height: 28),
              TextField(
                controller: ctl,
                textAlign: TextAlign.center,
                textDirection: TextDirection.ltr,
                autocorrect: false,
                style: const TextStyle(fontSize: 22, letterSpacing: 3),
                decoration: InputDecoration(
                    hintText: 'أدخل الكود',
                    errorText: err,
                    border: const OutlineInputBorder()),
                onSubmitted: (_) => login(),
              ),
              const SizedBox(height: 16),
              SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: FilledButton(
                      onPressed: busy ? null : login,
                      child: busy
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(strokeWidth: 2))
                          : const Text('دخول', style: TextStyle(fontSize: 18)))),
            ]),
          ),
        ),
      );
}

// ---------------- واجهة المالك (Super admin): قائمة المتاجر ----------------
class OwnerPage extends StatefulWidget {
  const OwnerPage({super.key});
  @override
  State<OwnerPage> createState() => _OwnerPageState();
}

class _OwnerPageState extends State<OwnerPage> {
  List<Map<String, dynamic>> stores = [];
  bool loading = true;
  String? error;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load({bool silent = false}) async {
    if (!silent) setState(() => loading = true);
    try {
      final r = await db
          .rpc('lpa_owner_list_stores', params: {'p_code': Session.code});
      final list = (r as List)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      if (!mounted) return;
      setState(() {
        stores = list;
        loading = false;
        error = null;
      });
    } catch (e) {
      if (!mounted) return;
      if (isBadCode(e)) {
        await Session.clear();
        if (mounted) goLogin(context);
        return;
      }
      setState(() {
        loading = false;
        if (!silent) error = errText(e);
      });
    }
  }

  Future<void> createStore() async {
    final name = await askText(context, 'اسم المتجر');
    if (name == null || name.isEmpty || !mounted) return;
    final slug = await askText(context, 'معرّف الصفحة (إنجليزي صغير)',
        hint: 'مثال: zayt-2', ltr: true);
    if (slug == null || slug.isEmpty) return;
    try {
      final r = await db.rpc('lpa_owner_create_store', params: {
        'p_code': Session.code,
        'p_name': name,
        'p_slug': slug.trim().toLowerCase(),
      });
      await load(silent: true);
      if (mounted) {
        await showCode(context, 'كود أدمين $name', '${r['admin_code']}',
            note: 'المعرّف: ${r['slug']}');
      }
    } catch (e) {
      if (mounted) toast(context, errText(e));
    }
  }

  Future<void> onMenu(String action, Map<String, dynamic> st) async {
    try {
      if (action == 'slug') {
        await Clipboard.setData(ClipboardData(text: '${st['slug']}'));
        if (mounted) toast(context, 'تم نسخ المعرّف');
      } else if (action == 'code') {
        await showCode(context, 'كود أدمين ${st['name']}', '${st['admin_code']}');
      } else if (action == 'regen') {
        if (!await confirm(
            context, 'تغيير كود الأدمين؟ الكود الحالي سيتوقف فوراً.')) {
          return;
        }
        final c = await db.rpc('lpa_owner_regen_admin',
            params: {'p_code': Session.code, 'p_store': st['id']});
        await load(silent: true);
        if (mounted) await showCode(context, 'كود الأدمين الجديد', '$c');
      } else if (action == 'toggle') {
        await db.rpc('lpa_owner_set_active', params: {
          'p_code': Session.code,
          'p_store': st['id'],
          'p_active': !(st['active'] == true),
        });
        await load(silent: true);
      }
    } catch (e) {
      if (mounted) toast(context, errText(e));
    }
  }

  Widget card(Map<String, dynamic> st) {
    final active = st['active'] == true;
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      child: InkWell(
        onTap: () async {
          await Navigator.push(
              context,
              MaterialPageRoute(
                  builder: (_) => StorePage(
                        storeId: '${st['id']}',
                        storeName: '${st['name']}',
                        config: st['config'] is Map
                            ? Map<String, dynamic>.from(st['config'] as Map)
                            : <String, dynamic>{},
                        ownerView: true,
                        adminCode: '${st['admin_code']}',
                      )));
          if (mounted) load(silent: true);
        },
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 4, 8),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(
                  child: Text('${st['name']}',
                      style: const TextStyle(
                          fontSize: 16, fontWeight: FontWeight.bold))),
              Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                  decoration: BoxDecoration(
                      color: (active ? Colors.green : Colors.grey)
                          .withOpacity(0.15),
                      borderRadius: BorderRadius.circular(12)),
                  child: Text(active ? 'نشط' : 'موقوف',
                      style: TextStyle(
                          color: active ? Colors.green : Colors.grey,
                          fontWeight: FontWeight.bold,
                          fontSize: 12))),
              PopupMenuButton<String>(
                onSelected: (a) => onMenu(a, st),
                itemBuilder: (_) => [
                  const PopupMenuItem(value: 'slug', child: Text('نسخ المعرّف')),
                  const PopupMenuItem(
                      value: 'code', child: Text('عرض كود الأدمين')),
                  const PopupMenuItem(
                      value: 'regen', child: Text('تغيير كود الأدمين')),
                  PopupMenuItem(
                      value: 'toggle',
                      child: Text(active ? 'إيقاف المتجر' : 'تفعيل المتجر')),
                ],
              ),
            ]),
            Text('${st['slug']}', textDirection: TextDirection.ltr),
            const SizedBox(height: 2),
            Text('الطلبات: ${st['total']} · جديد: ${st['new_count']}',
                style: const TextStyle(color: Colors.grey, fontSize: 12)),
            const SizedBox(height: 4),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: const Text('المتاجر'),
          actions: [
            PopupMenuButton<String>(
              onSelected: (v) async {
                await Session.clear();
                if (mounted) goLogin(context);
              },
              itemBuilder: (_) =>
                  [const PopupMenuItem(value: 'out', child: Text('خروج'))],
            ),
          ],
        ),
        floatingActionButton: FloatingActionButton.extended(
            onPressed: createStore,
            icon: const Icon(Icons.add_business),
            label: const Text('متجر جديد')),
        body: loading
            ? const Center(child: CircularProgressIndicator())
            : RefreshIndicator(
                onRefresh: () => load(silent: true),
                child: stores.isEmpty
                    ? ListView(children: [
                        const SizedBox(height: 120),
                        Center(child: Text(error ?? 'لا توجد متاجر بعد')),
                      ])
                    : ListView.builder(
                        padding: const EdgeInsets.only(bottom: 90),
                        itemCount: stores.length,
                        itemBuilder: (_, i) => card(stores[i])),
              ),
      );
}

// ---------------- قائمة طلبات المتجر (نفس واجهة التطبيق الأول) ----------------
class StorePage extends StatefulWidget {
  final String storeId;
  final String storeName;
  final Map<String, dynamic> config;
  final bool ownerView;
  final String? adminCode;
  const StorePage({
    super.key,
    required this.storeId,
    required this.storeName,
    required this.config,
    required this.ownerView,
    this.adminCode,
  });
  @override
  State<StorePage> createState() => _StorePageState();
}

class _StorePageState extends State<StorePage> {
  List<Map<String, dynamic>> all = [];
  String? filter;
  final search = TextEditingController();
  bool loading = true;
  String? error;
  Set<String> known = {};
  bool first = true;
  Timer? timer;
  String? adminCode;

  List<String> get statuses {
    final v = widget.config['statuses'];
    if (v is List && v.isNotEmpty) return v.map((e) => '$e').toList();
    return defaultStatuses;
  }

  Map<String, String> get labels {
    final m = <String, String>{};
    final cols = widget.config['collections'];
    if (cols is Map && cols['orders'] is Map) {
      final f = cols['orders']['fields'];
      if (f is List) {
        for (final e in f) {
          if (e is Map && e['key'] != null) {
            m['${e['key']}'] = '${e['label'] ?? e['key']}';
          }
        }
      }
    }
    return m;
  }

  Map<String, int> get counts {
    final m = <String, int>{};
    for (final o in all) {
      final s = '${o['status']}';
      m[s] = (m[s] ?? 0) + 1;
    }
    return m;
  }

  Map<String, int> get phoneCounts {
    final m = <String, int>{};
    for (final o in all) {
      final p = phoneOf(dataOf(o));
      if (p != null) {
        final k = digits(p);
        if (k.isNotEmpty) m[k] = (m[k] ?? 0) + 1;
      }
    }
    return m;
  }

  List<Map<String, dynamic>> get shown {
    final q = search.text.trim().toLowerCase();
    return all.where((o) {
      if (filter != null && '${o['status']}' != filter) return false;
      if (q.isEmpty) return true;
      return searchText(o).contains(q);
    }).toList();
  }

  @override
  void initState() {
    super.initState();
    adminCode = widget.adminCode;
    load();
    timer = Timer.periodic(
        const Duration(seconds: 15), (_) => load(silent: true));
  }

  @override
  void dispose() {
    timer?.cancel();
    search.dispose();
    super.dispose();
  }

  Future<void> load({bool silent = false}) async {
    if (!silent) setState(() => loading = true);
    try {
      final r = await db.rpc('lpa_list', params: {
        'p_code': Session.code,
        'p_store': widget.storeId,
        'p_collection': 'orders',
        'p_limit': 300,
      });
      final list = (r as List)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      final ids = list.map((e) => '${e['id']}').toSet();
      final fresh = ids.difference(known);
      if (!mounted) return;
      setState(() {
        all = list;
        loading = false;
        error = null;
      });
      if (!first && fresh.isNotEmpty) {
        HapticFeedback.heavyImpact();
        toast(context, 'وصل طلب جديد');
      }
      known = ids;
      first = false;
    } catch (e) {
      if (!mounted) return;
      if (isBadCode(e)) {
        await Session.clear();
        if (mounted) goLogin(context);
        return;
      }
      setState(() {
        loading = false;
        if (!silent) error = errText(e);
      });
    }
  }

  Future<void> changeCode() async {
    final ok = await confirm(
        context, 'تغيير كود الأدمين؟ الكود الحالي سيتوقف فوراً.');
    if (!ok || !mounted) return;
    try {
      final c = await db.rpc('lpa_owner_regen_admin',
          params: {'p_code': Session.code, 'p_store': widget.storeId});
      adminCode = '$c';
      if (mounted) await showCode(context, 'كود الأدمين الجديد', adminCode!);
    } catch (e) {
      if (mounted) toast(context, errText(e));
    }
  }

  Widget card(Map<String, dynamic> o, Map<String, int> pc) {
    final d = dataOf(o);
    final st = '${o['status']}';
    final phone = phoneOf(d);
    final dup = phone != null && (pc[digits(phone)] ?? 0) > 1;
    final name = nameOf(d);
    final summary = summaryOf(d);
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      child: InkWell(
        onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
                builder: (_) => OrderPage(
                    order: o,
                    statuses: statuses,
                    labels: labels,
                    onChanged: () => load(silent: true)))),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(
                  child: Text(name,
                      style: const TextStyle(
                          fontSize: 16, fontWeight: FontWeight.bold))),
              statusChip(st),
            ]),
            const SizedBox(height: 4),
            if (phone != null)
              Row(children: [
                Text(fmtPhone(phone), textDirection: TextDirection.ltr),
                const SizedBox(width: 8),
                if (dup)
                  Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      decoration: BoxDecoration(
                          color: Colors.amber.shade200,
                          borderRadius: BorderRadius.circular(8)),
                      child: const Text('مكرر', style: TextStyle(fontSize: 11))),
                const Spacer(),
                IconButton(
                    icon: const Icon(Icons.call, color: Colors.green),
                    onPressed: () => callPhone(phone)),
              ]),
            if (summary.isNotEmpty) Text(summary),
            const SizedBox(height: 2),
            Text(fmtTime(o['created_at']),
                style: const TextStyle(color: Colors.grey, fontSize: 12)),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = counts;
    final pc = phoneCounts;
    final list = shown;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.storeName),
        actions: [
          PopupMenuButton<String>(
            onSelected: (v) async {
              if (v == 'members') {
                Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => MembersPage(storeId: widget.storeId)));
              } else if (v == 'showcode') {
                showCode(context, 'كود الأدمين', adminCode ?? '');
              } else if (v == 'code') {
                changeCode();
              } else {
                await Session.clear();
                if (mounted) goLogin(context);
              }
            },
            itemBuilder: (_) => [
              if (Session.canManage)
                const PopupMenuItem(value: 'members', child: Text('العمال')),
              if (widget.ownerView && adminCode != null)
                const PopupMenuItem(
                    value: 'showcode', child: Text('عرض كود الأدمين')),
              if (widget.ownerView)
                const PopupMenuItem(
                    value: 'code', child: Text('تغيير كود الأدمين')),
              if (!widget.ownerView)
                const PopupMenuItem(value: 'out', child: Text('خروج')),
            ],
          ),
        ],
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
          child: TextField(
            controller: search,
            decoration: const InputDecoration(
                hintText: 'بحث بالاسم أو الهاتف أو الولاية',
                prefixIcon: Icon(Icons.search),
                isDense: true,
                border: OutlineInputBorder()),
            onChanged: (_) => setState(() {}),
          ),
        ),
        SizedBox(
          height: 52,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
            children: [
              Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: ChoiceChip(
                      label: Text('الكل (${all.length})'),
                      selected: filter == null,
                      onSelected: (_) => setState(() => filter = null))),
              for (final k in statuses)
                Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: ChoiceChip(
                        label: Text('${stName(k)} (${cs[k] ?? 0})'),
                        selected: filter == k,
                        onSelected: (_) => setState(() => filter = k))),
            ],
          ),
        ),
        Expanded(
          child: loading
              ? const Center(child: CircularProgressIndicator())
              : RefreshIndicator(
                  onRefresh: () => load(silent: true),
                  child: list.isEmpty
                      ? ListView(children: [
                          const SizedBox(height: 120),
                          Center(child: Text(error ?? 'لا توجد طلبيات')),
                        ])
                      : ListView.builder(
                          itemCount: list.length,
                          itemBuilder: (_, i) => card(list[i], pc)),
                ),
        ),
      ]),
    );
  }
}

// ---------------- تفاصيل الطلب ----------------
class OrderPage extends StatefulWidget {
  final Map<String, dynamic> order;
  final List<String> statuses;
  final Map<String, String> labels;
  final VoidCallback onChanged;
  const OrderPage({
    super.key,
    required this.order,
    required this.statuses,
    required this.labels,
    required this.onChanged,
  });
  @override
  State<OrderPage> createState() => _OrderPageState();
}

class _OrderPageState extends State<OrderPage> {
  late Map<String, dynamic> o = Map<String, dynamic>.from(widget.order);
  final noteCtl = TextEditingController();

  List<MapEntry<String, String>> rows() {
    final d = dataOf(o);
    final pk = phoneKey(d);
    return orderedKeys(d)
        .where((k) => k != pk)
        .map((k) => MapEntry(widget.labels[k] ?? k, '${d[k]}'))
        .toList();
  }

  void addLocalNote(String text) {
    final notes = List<dynamic>.from(o['notes'] is List ? o['notes'] as List : []);
    notes.add({
      'text': text,
      'by': Session.role,
      'at': DateTime.now().toUtc().toIso8601String(),
    });
    o['notes'] = notes;
  }

  Future<void> setStatus(String s) async {
    if ('${o['status']}' == s) return;
    try {
      await db.rpc('lpa_set_status', params: {
        'p_code': Session.code,
        'p_record': o['id'],
        'p_status': s,
      });
      // سجل تغيير الحالة (كما في التطبيق الأول)
      try {
        await db.rpc('lpa_add_note', params: {
          'p_code': Session.code,
          'p_record': o['id'],
          'p_text': '@status:$s',
        });
      } catch (_) {}
      if (!mounted) return;
      setState(() {
        o['status'] = s;
        addLocalNote('@status:$s');
      });
      widget.onChanged();
    } catch (e) {
      if (mounted) toast(context, errText(e));
    }
  }

  Future<void> addNote() async {
    final t = noteCtl.text.trim();
    if (t.isEmpty) return;
    try {
      await db.rpc('lpa_add_note', params: {
        'p_code': Session.code,
        'p_record': o['id'],
        'p_text': t,
      });
      if (!mounted) return;
      setState(() => addLocalNote(t));
      noteCtl.clear();
      widget.onChanged();
    } catch (e) {
      if (mounted) toast(context, errText(e));
    }
  }

  Future<void> delete() async {
    final ok = await confirm(context, 'حذف هذا الطلب نهائياً؟');
    if (!ok || !mounted) return;
    try {
      await db.rpc('lpa_delete_record',
          params: {'p_code': Session.code, 'p_record': o['id']});
      widget.onChanged();
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) toast(context, errText(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = dataOf(o);
    final pk = phoneKey(d);
    final phone = phoneOf(d);
    final notes =
        List<dynamic>.from(o['notes'] is List ? o['notes'] as List : [])
            .reversed
            .toList();
    final cur = '${o['status']}';
    final all = widget.statuses.contains(cur)
        ? widget.statuses
        : [...widget.statuses, cur];
    return Scaffold(
      appBar: AppBar(title: const Text('تفاصيل الطلب'), actions: [
        if (Session.canManage)
          IconButton(icon: const Icon(Icons.delete_outline), onPressed: delete),
      ]),
      body: ListView(padding: const EdgeInsets.all(14), children: [
        for (final r in rows())
          Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                SizedBox(
                    width: 110,
                    child: Text(r.key, style: const TextStyle(color: Colors.grey))),
                Expanded(child: SelectableText(r.value)),
              ])),
        if (phone != null)
          Row(children: [
            SizedBox(
                width: 110,
                child: Text(widget.labels[pk] ?? pk ?? 'الهاتف',
                    style: const TextStyle(color: Colors.grey))),
            Expanded(
                child: SelectableText(fmtPhone(phone),
                    textDirection: TextDirection.ltr,
                    textAlign: TextAlign.right)),
            FilledButton.icon(
                onPressed: () => callPhone(phone),
                icon: const Icon(Icons.call),
                label: const Text('اتصال')),
          ]),
        const Divider(height: 28),
        const Text('الحالة', style: TextStyle(fontWeight: FontWeight.bold)),
        const SizedBox(height: 6),
        Wrap(spacing: 8, children: [
          for (final k in all)
            ChoiceChip(
                label: Text(stName(k)),
                selected: cur == k,
                onSelected: (_) => setStatus(k)),
        ]),
        const Divider(height: 28),
        const Text('ملاحظات', style: TextStyle(fontWeight: FontWeight.bold)),
        Row(children: [
          Expanded(
              child: TextField(
                  controller: noteCtl,
                  decoration: const InputDecoration(hintText: 'اكتب ملاحظة...'))),
          IconButton(icon: const Icon(Icons.send), onPressed: addNote),
        ]),
        const SizedBox(height: 8),
        for (final n in notes)
          Builder(builder: (_) {
            final text = '${n['text']}';
            final isStatus = text.startsWith('@status:');
            return ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: Icon(isStatus ? Icons.swap_horiz : Icons.notes, size: 20),
              title: Text(isStatus
                  ? 'الحالة: ${stName(text.substring(8))}'
                  : text),
              subtitle: Text('${roleName('${n['by']}')} · ${fmtTime(n['at'])}'),
            );
          }),
      ]),
    );
  }
}

// ---------------- العمال ----------------
class MembersPage extends StatefulWidget {
  final String storeId;
  const MembersPage({super.key, required this.storeId});
  @override
  State<MembersPage> createState() => _MembersPageState();
}

class _MembersPageState extends State<MembersPage> {
  List<Map<String, dynamic>> members = [];
  bool loading = true;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final r = await db.rpc('lpa_list_workers',
          params: {'p_code': Session.code, 'p_store': widget.storeId});
      final list = (r as List)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      if (!mounted) return;
      setState(() {
        members = list;
        loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => loading = false);
      toast(context, errText(e));
    }
  }

  Future<void> add() async {
    final name = await askText(context, 'اسم العامل');
    if (name == null || name.isEmpty || !mounted) return;
    try {
      final c = await db.rpc('lpa_create_worker', params: {
        'p_code': Session.code,
        'p_label': name,
        'p_store': widget.storeId,
      });
      await load();
      if (mounted) await showCode(context, 'كود $name', '$c');
    } catch (e) {
      if (mounted) toast(context, errText(e));
    }
  }

  Future<void> remove(Map<String, dynamic> m) async {
    final label = '${m['label'] ?? ''}'.isEmpty ? 'العامل' : '${m['label']}';
    final ok = await confirm(context, 'حذف $label؟ لن يستطيع الدخول مجدداً أبداً.');
    if (!ok || !mounted) return;
    try {
      await db.rpc('lpa_delete_worker', params: {
        'p_code': Session.code,
        'p_worker': m['id'],
        'p_store': widget.storeId,
      });
      await load();
    } catch (e) {
      if (mounted) toast(context, errText(e));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('العمال')),
        floatingActionButton: FloatingActionButton.extended(
            onPressed: add,
            icon: const Icon(Icons.person_add),
            label: const Text('إضافة عامل')),
        body: loading
            ? const Center(child: CircularProgressIndicator())
            : members.isEmpty
                ? const Center(child: Text('لا يوجد عمال بعد'))
                : ListView(padding: const EdgeInsets.only(bottom: 90), children: [
                    for (final m in members)
                      ListTile(
                        leading: const Icon(Icons.person),
                        title: Text('${m['label'] ?? ''}'.isEmpty
                            ? 'عامل'
                            : '${m['label']}'),
                        subtitle: Text(
                            '${m['code']}  ·  ${fmtTime(m['created_at'])}',
                            textDirection: TextDirection.ltr,
                            textAlign: TextAlign.right),
                        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                          IconButton(
                              icon: const Icon(Icons.copy, size: 20),
                              onPressed: () {
                                Clipboard.setData(
                                    ClipboardData(text: '${m['code']}'));
                                toast(context, 'تم النسخ');
                              }),
                          IconButton(
                              icon: const Icon(Icons.delete, color: Colors.red),
                              onPressed: () => remove(m)),
                        ]),
                      ),
                  ]),
      );
}
