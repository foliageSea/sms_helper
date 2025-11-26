import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

void main() {
  runApp(const SmsApp());
}

class SmsApp extends StatelessWidget {
  const SmsApp({super.key});
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'SMS Helper',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.deepPurple),
        useMaterial3: true,
      ),
      home: const SmsHomePage(),
    );
  }
}

class Sms {
  final String id;
  final String address;
  final String body;
  final int date;
  final int read;
  final int type;
  Sms({required this.id, required this.address, required this.body, required this.date, required this.read, required this.type});
  factory Sms.fromMap(Map<String, dynamic> m) {
    return Sms(
      id: (m['id'] ?? '').toString(),
      address: (m['address'] ?? '').toString(),
      body: (m['body'] ?? '').toString(),
      date: (m['date'] ?? 0) is int ? m['date'] as int : int.tryParse((m['date'] ?? '0').toString()) ?? 0,
      read: (m['read'] ?? 0) is int ? m['read'] as int : int.tryParse((m['read'] ?? '0').toString()) ?? 0,
      type: (m['type'] ?? 0) is int ? m['type'] as int : int.tryParse((m['type'] ?? '0').toString()) ?? 0,
    );
  }
}

class SmsHomePage extends StatefulWidget {
  const SmsHomePage({super.key});
  @override
  State<SmsHomePage> createState() => _SmsHomePageState();
}

class _SmsHomePageState extends State<SmsHomePage> with SingleTickerProviderStateMixin {
  static const MethodChannel _channel = MethodChannel('com.example.sms_helper/sms');
  final Map<String, List<Sms>> _data = {"inbox": [], "sent": [], "draft": []};
  final Map<String, bool> _loading = {"inbox": false, "sent": false, "draft": false};
  bool _readGranted = false;
  bool _sendGranted = false;

  @override
  void initState() {
    super.initState();
    _ensurePermissions().then((_) {
      _loadBox('inbox');
    });
  }

  Future<void> _ensurePermissions() async {
    final has = await _invokeHasPermissions();
    _readGranted = has['readSms'] == true;
    _sendGranted = has['sendSms'] == true;
    if (!_readGranted || !_sendGranted) {
      final res = await _invokeRequestPermissions();
      _readGranted = res['readSms'] == true;
      _sendGranted = res['sendSms'] == true;
    }
    setState(() {});
  }

  Future<Map<String, dynamic>> _invokeHasPermissions() async {
    final r = await _channel.invokeMethod('hasPermissions');
    return Map<String, dynamic>.from(r as Map);
  }

  Future<Map<String, dynamic>> _invokeRequestPermissions() async {
    final r = await _channel.invokeMethod('requestPermissions');
    return Map<String, dynamic>.from(r as Map);
  }

  Future<void> _loadBox(String box) async {
    _setLoading(box, true);
    try {
      final r = await _channel.invokeMethod('listSms', {"box": box});
      final list = (r as List).map((e) => Sms.fromMap(Map<String, dynamic>.from(e as Map))).toList();
      _data[box] = list;
    } catch (e) {
      _data[box] = [];
      _showSnack('加载失败');
    }
    _setLoading(box, false);
  }

  Future<bool> _send(String address, String body) async {
    try {
      final r = await _channel.invokeMethod('sendSms', {"address": address, "body": body});
      final m = Map<String, dynamic>.from(r as Map);
      return m['success'] == true;
    } catch (e) {
      return false;
    }
  }

  void _setLoading(String box, bool v) {
    setState(() {
      _loading[box] = v;
    });
  }

  void _showSnack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  String _fmtDate(int ms) {
    final dt = DateTime.fromMillisecondsSinceEpoch(ms);
    return '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')} ${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
  }

  Future<void> _onRefresh(String box) async {
    await _loadBox(box);
  }

  void _openSendDialog({String? defaultAddress, String? defaultBody}) {
    final addr = TextEditingController(text: defaultAddress ?? '');
    final body = TextEditingController(text: defaultBody ?? '');
    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          title: const Text('发送短信'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: addr, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: '手机号')),
              TextField(controller: body, maxLines: 4, decoration: const InputDecoration(labelText: '内容')),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('取消')),
            TextButton(
              onPressed: () async {
                final a = addr.text.trim();
                final b = body.text.trim();
                if (a.isEmpty || b.isEmpty) {
                  _showSnack('请输入手机号与内容');
                  return;
                }
                final ok = await _send(a, b);
                Navigator.of(ctx).pop();
                if (ok) {
                  _showSnack('发送成功');
                  await _loadBox('sent');
                } else {
                  _showSnack('发送失败');
                }
              },
              child: const Text('发送'),
            ),
          ],
        );
      },
    );
  }

  Widget _buildList(String box) {
    final items = _data[box] ?? [];
    final busy = _loading[box] == true;
    if (!busy && items.isEmpty) {
      Future.microtask(() => _loadBox(box));
    }
    return RefreshIndicator(
      onRefresh: () => _onRefresh(box),
      child: busy && items.isEmpty
          ? ListView(children: const [SizedBox(height: 200), Center(child: CircularProgressIndicator())])
          : ListView.builder(
              itemCount: items.length,
              itemBuilder: (ctx, i) {
                final s = items[i];
                return ListTile(
                  title: Text(s.address.isEmpty ? '未知号码' : s.address),
                  subtitle: Text(s.body, maxLines: 2, overflow: TextOverflow.ellipsis),
                  trailing: Text(_fmtDate(s.date), style: const TextStyle(fontSize: 12)),
                  onTap: () {
                    Navigator.of(context).push(MaterialPageRoute(builder: (_) => SmsDetailPage(s: s)));
                  },
                );
              },
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('SMS Helper'),
          bottom: const TabBar(tabs: [Tab(text: '收件箱'), Tab(text: '已发送'), Tab(text: '草稿')]),
        ),
        body: const TabBarView(children: [
          _InboxTab(),
          _SentTab(),
          _DraftTab(),
        ]),
        floatingActionButton: FloatingActionButton(
          onPressed: _openSendDialog,
          child: const Icon(Icons.send),
        ),
      ),
    );
  }
}

class _InboxTab extends StatelessWidget {
  const _InboxTab();
  @override
  Widget build(BuildContext context) {
    final st = context.findAncestorStateOfType<_SmsHomePageState>();
    return st?._buildList('inbox') ?? const SizedBox();
  }
}

class _SentTab extends StatelessWidget {
  const _SentTab();
  @override
  Widget build(BuildContext context) {
    final st = context.findAncestorStateOfType<_SmsHomePageState>();
    return st?._buildList('sent') ?? const SizedBox();
  }
}

class _DraftTab extends StatelessWidget {
  const _DraftTab();
  @override
  Widget build(BuildContext context) {
    final st = context.findAncestorStateOfType<_SmsHomePageState>();
    return st?._buildList('draft') ?? const SizedBox();
  }
}

class SmsDetailPage extends StatelessWidget {
  final Sms s;
  const SmsDetailPage({super.key, required this.s});
  @override
  Widget build(BuildContext context) {
    final dt = DateTime.fromMillisecondsSinceEpoch(s.date);
    final ts = '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')} ${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
    return Scaffold(
      appBar: AppBar(
        title: Text(s.address.isEmpty ? '未知号码' : s.address),
        actions: [
          IconButton(
            icon: const Icon(Icons.copy),
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: s.body));
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('已复制内容')));
            },
          ),
          IconButton(
            icon: const Icon(Icons.reply),
            onPressed: () {
              final st = context.findAncestorStateOfType<_SmsHomePageState>();
              if (st != null) {
                st._openSendDialog(defaultAddress: s.address);
              }
            },
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(s.address.isEmpty ? '未知号码' : s.address, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                Text(ts, style: const TextStyle(fontSize: 12, color: Colors.grey)),
              ],
            ),
            const SizedBox(height: 12),
            const Divider(height: 1),
            const SizedBox(height: 12),
            Expanded(
              child: SingleChildScrollView(
                child: SelectableText(s.body, style: const TextStyle(fontSize: 16)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
