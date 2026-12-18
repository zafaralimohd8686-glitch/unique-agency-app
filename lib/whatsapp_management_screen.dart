import 'dart:convert';
import 'dart:math';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

const _waBase = 'https://unique-agency-desktop.zafaralimohd8686.workers.dev/api/whatsapp/admin';
Future<Map<String, dynamic>> _waCall(String path, [Map<String, dynamic> body = const {}]) async {
  final token = await FirebaseAuth.instance.currentUser?.getIdToken();
  if (token == null) throw Exception('Please sign in as Admin.');
  final res = await http.post(Uri.parse('$_waBase/$path'), headers: {
    'Authorization': 'Bearer $token', 'Content-Type': 'application/json',
  }, body: jsonEncode(body)).timeout(const Duration(seconds: 25));
  final data = jsonDecode(res.body);
  if (res.statusCode != 200 || data is! Map<String, dynamic>) {
    throw Exception(data is Map ? data['error'] ?? 'WhatsApp setup unavailable.' : 'WhatsApp setup unavailable.');
  }
  return data;
}
String _msg(Object e) => e.toString().replaceFirst('Exception: ', '');
String _draftId() {
  final r = Random.secure();
  return List.generate(16, (_) => r.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
}

class WhatsAppManagementScreen extends StatelessWidget {
  const WhatsAppManagementScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return const Scaffold(body: Center(child: Text('Please sign in as Admin.')));
    return StreamBuilder<DocumentSnapshot<Map<String,dynamic>>>(
      stream: FirebaseFirestore.instance.collection('users').doc(uid).snapshots(),
      builder: (context, snap) {
        if (snap.hasError) return const Scaffold(body: Center(child: Text('Unable to verify Admin access.')));
        if (snap.connectionState == ConnectionState.waiting) return const Scaffold(body: Center(child: CircularProgressIndicator()));
        final data = snap.data?.data();
        if (data?['role'] != 'admin' || data?['active'] != true) {
          return const Scaffold(body: Center(child: Text('Active Admin access required.')));
        }
        return const DefaultTabController(length: 3, child: Scaffold(
          appBar: _WhatsAppBar(), body: TabBarView(children: [_SetupTab(), _ConsentTab(), _DraftTab()]),
        ));
      },
    );
  }
}
class _WhatsAppBar extends StatelessWidget implements PreferredSizeWidget {
  const _WhatsAppBar();
  @override Size get preferredSize => const Size.fromHeight(kToolbarHeight + 48);
  @override Widget build(BuildContext context) => AppBar(
    title: const Text('WhatsApp Management'),
    bottom: const TabBar(tabs: [Tab(text: 'Setup'), Tab(text: 'Consent'), Tab(text: 'Drafts')]),
  );
}
class _SetupTab extends StatefulWidget {
  const _SetupTab();
  @override State<_SetupTab> createState() => _SetupTabState();
}
class _SetupTabState extends State<_SetupTab> {
  late Future<Map<String,dynamic>> _status;
  @override void initState() { super.initState(); _status = _waCall('status'); }
  @override Widget build(BuildContext context) => ListView(padding: const EdgeInsets.all(16), children: [
    const Card(child: ListTile(leading: Icon(Icons.lock_outline), title: Text('Sending disabled'), subtitle: Text('Setup mode. No retailer or Admin gets an automatic message.'))),
    FutureBuilder<Map<String,dynamic>>(future: _status, builder: (context, snap) {
      if (snap.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
      if (snap.hasError) return Text(_msg(snap.error!));
      final d = snap.data!;
      return Column(children: [
        ListTile(title: const Text('Webhook verify secret'), trailing: Icon(d['verifyTokenConfigured']==true ? Icons.check_circle : Icons.warning_amber)),
        ListTile(title: const Text('Meta app secret'), trailing: Icon(d['appSecretConfigured']==true ? Icons.check_circle : Icons.warning_amber)),
        const Text('Secret presence only; Meta approval, billing, access token and live delivery are not verified here.'),
      ]);
    }),
    OutlinedButton.icon(onPressed: () => setState(() => _status = _waCall('status')), icon: const Icon(Icons.refresh), label: const Text('Refresh setup')),
    const Divider(),
    const ListTile(title: Text('Planned order notifications'), subtitle: Text('Booking • Confirmation • Final bill • Delivery • Payment • Four-day balance reminder. Retailer only. Not enabled.')),
  ]);
}
class _ConsentTab extends StatefulWidget {
  const _ConsentTab();
  @override State<_ConsentTab> createState() => _ConsentTabState();
}
class _ConsentTabState extends State<_ConsentTab> {
  final _rows = <QueryDocumentSnapshot<Map<String,dynamic>>>[];
  String _query = '';
  bool _busy = false, _more = true;
  String? _error;
  @override void initState() { super.initState(); _load(); }
  Future<void> _load({bool reset = false}) async {
    if (_busy) return;
    setState(() { _busy = true; _error = null; if (reset) { _rows.clear(); _more = true; } });
    try {
      Query<Map<String,dynamic>> q = FirebaseFirestore.instance.collection('retailers').orderBy(FieldPath.documentId).limit(50);
      if (_rows.isNotEmpty) q = q.startAfterDocument(_rows.last);
      final result = await q.get();
      if (!mounted) return;
      setState(() { _rows.addAll(result.docs); _more = result.docs.length == 50; });
    } catch (e) { if (mounted) setState(() => _error = _msg(e)); }
    finally { if (mounted) setState(() => _busy = false); }
  }
  Future<void> _open(QueryDocumentSnapshot<Map<String,dynamic>> doc) async {
    final saved = await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => _ConsentEdit(retailerId: doc.id, shop: (doc.data()['shopName'] ?? doc.data()['name'] ?? 'Retailer').toString())));
    if (saved == true && mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Consent record saved. No message sent.')));
  }
  @override Widget build(BuildContext context) {
    final visible = _rows.where((d) => [d.data()['shopName'],d.data()['name'],d.data()['mobile'],d.data()['phone']].join(' ').toLowerCase().contains(_query.toLowerCase())).toList();
    return ListView(padding: const EdgeInsets.all(12), children: [
      const Text('Record only permission actually given by the retailer. Marketing and order updates are separate.'),
      TextField(onChanged: (v) => setState(() => _query=v), decoration: const InputDecoration(labelText: 'Search loaded retailers', prefixIcon: Icon(Icons.search))),
      if (_error != null) Text(_error!),
      for (final d in visible) Card(child: ListTile(title: Text((d.data()['shopName'] ?? d.data()['name'] ?? 'Retailer').toString()), subtitle: Text((d.data()['mobile'] ?? d.data()['phone'] ?? '').toString()), trailing: const Icon(Icons.chevron_right), onTap: () => _open(d))),
      if (_busy) const Center(child: CircularProgressIndicator()),
      if (!_busy && _more) OutlinedButton(onPressed: () => _load(), child: Text('Load more (${_rows.length} loaded)')),
      if (!_busy) OutlinedButton(onPressed: () => _load(reset:true), child: const Text('Refresh retailers')),
    ]);
  }
}
class _ConsentEdit extends StatefulWidget {
  final String retailerId, shop;
  const _ConsentEdit({required this.retailerId,required this.shop});
  @override State<_ConsentEdit> createState() => _ConsentEditState();
}
class _ConsentEditState extends State<_ConsentEdit> {
  final _evidence = TextEditingController();
  bool _busy = false, _ready = false, _utility = false, _marketing = false, _attested = false;
  String _phone = '', _error = '';
  @override void initState() { super.initState(); _load(); }
  @override void dispose() { _evidence.dispose(); super.dispose(); }
  Future<void> _load() async {
    setState(() { _busy = true; _error = ''; _ready = false; });
    try {
      final d = await _waCall('consent', {'retailerId':widget.retailerId});
      if (!mounted) return;
      setState(() { _phone = d['phone']?.toString() ?? ''; _utility = d['utility']==true; _marketing=d['marketing']==true; _attested=false; _ready=true; });
    } catch (e) { if (mounted) setState(() => _error=_msg(e)); }
    finally { if (mounted) setState(() => _busy=false); }
  }
  Future<void> _save() async {
    if (!_ready || _busy || !_attested || _evidence.text.trim().isEmpty || _phone.isEmpty) return;
    setState(() { _busy=true; _error=''; });
    try {
      await _waCall('consent-save', {'retailerId':widget.retailerId,'expectedPhone':_phone,'utility':_utility,'marketing':_marketing,'attested':_attested,'evidence':_evidence.text.trim()});
      if (mounted) Navigator.pop(context,true);
    } catch (e) { if (mounted) setState(() => _error=_msg(e)); }
    finally { if (mounted) setState(() => _busy=false); }
  }
  @override Widget build(BuildContext context) => Scaffold(appBar: AppBar(title: Text(widget.shop)), body: ListView(padding: const EdgeInsets.all(16), children: [
    if (_busy) const LinearProgressIndicator(),
    if (_error.isNotEmpty) Text(_error),
    if (!_ready && !_busy) OutlinedButton(onPressed:_load,child:const Text('Retry')),
    if (_ready) ...[
      Text(_phone.isEmpty ? 'No valid WhatsApp phone on retailer record.' : 'WhatsApp number: +$_phone'),
      SwitchListTile(title: const Text('Order and payment updates'), value:_utility,onChanged:_busy?null:(v)=>setState(()=>_utility=v)),
      SwitchListTile(title: const Text('Advertisements and offers'),value:_marketing,onChanged:_busy?null:(v)=>setState(()=>_marketing=v)),
      TextField(controller:_evidence,maxLength:200, onChanged:(_)=>setState((){}),decoration:const InputDecoration(labelText:'Permission / withdrawal reference',hintText:'Date and source of actual consent or withdrawal')),
      CheckboxListTile(value:_attested,onChanged:_busy?null:(v)=>setState(()=>_attested=v==true),title:const Text('I verified the retailer’s actual choice for both categories.')),
      FilledButton(onPressed:!_busy&&_attested&&_phone.isNotEmpty&&_evidence.text.trim().isNotEmpty?_save:null,child:const Text('Save consent record')),
      const Text('Unchecking a category records withdrawal. No message is sent.'),
    ],
  ]));
}
class _DraftTab extends StatefulWidget {
  const _DraftTab();
  @override State<_DraftTab> createState() => _DraftTabState();
}
class _DraftTabState extends State<_DraftTab> {
  final _title=TextEditingController(),_message=TextEditingController(),_url=TextEditingController();
  String _type='none',_id=_draftId(),_error='';
  bool _busy=false;
  late Future<Map<String,dynamic>> _drafts;
  @override void initState(){super.initState();_drafts=_waCall('campaigns');}
  @override void dispose(){_title.dispose();_message.dispose();_url.dispose();super.dispose();}
  void _edited(String _){_id=_draftId();}
  Future<void> _save() async{
    if (_busy) return;
    if (_title.text.trim().isEmpty||_message.text.trim().isEmpty){setState(()=>_error='Enter title and message.');return;}
    if (_type!='none'&&_url.text.trim().isEmpty){setState(()=>_error='Enter HTTPS media URL.');return;}
    setState((){_busy=true;_error='';});
    try{
      await _waCall('campaign-save',{'draftId':_id,'title':_title.text.trim(),'message':_message.text.trim(),'mediaType':_type,'mediaUrl':_type=='none'?'':_url.text.trim()});
      if (!mounted)return;
      setState((){_title.clear();_message.clear();_url.clear();_type='none';_id=_draftId();_drafts=_waCall('campaigns');});
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Draft saved. No message sent.')));
    }catch(e){if(mounted)setState(()=>_error=_msg(e));}
    finally{if(mounted)setState(()=>_busy=false);}
  }
  @override Widget build(BuildContext context)=>ListView(padding:const EdgeInsets.all(16),children:[
    const Text('Create an advertisement draft. Sending and media upload are not enabled. Use your own HTTPS media link.'),
    TextField(controller:_title,enabled:!_busy,maxLength:100,onChanged:_edited,decoration:const InputDecoration(labelText:'Campaign title')),
    TextField(controller:_message,enabled:!_busy,maxLines:4,maxLength:1024,onChanged:_edited,decoration:const InputDecoration(labelText:'Message')),
    DropdownButtonFormField<String>(value:_type,decoration:const InputDecoration(labelText:'Media'),items:const [
      DropdownMenuItem(value:'none',child:Text('Text only')),DropdownMenuItem(value:'image',child:Text('Image link')),DropdownMenuItem(value:'video',child:Text('Video link')),
    ],onChanged:_busy?null:(v)=>setState((){_type=v??'none';_id=_draftId();})),
    if(_type!='none')TextField(controller:_url,enabled:!_busy,maxLength:2048,onChanged:_edited,decoration:const InputDecoration(labelText:'HTTPS media URL'),keyboardType:TextInputType.url),
    if(_error.isNotEmpty)Text(_error),
    FilledButton(onPressed:_busy?null:_save,child:Text(_busy?'Saving…':'Save draft')),
    const Divider(),
    Row(children:[const Expanded(child:Text('Recent drafts',style:TextStyle(fontWeight:FontWeight.bold))),IconButton(onPressed:()=>setState(()=>_drafts=_waCall('campaigns')),icon:const Icon(Icons.refresh))]),
    FutureBuilder<Map<String,dynamic>>(future:_drafts,builder:(context,snap){
      if(snap.connectionState==ConnectionState.waiting)return const Center(child:CircularProgressIndicator());
      if(snap.hasError)return Text(_msg(snap.error!));
      final records=snap.data?['records'] as List? ?? [];
      if(records.isEmpty)return const Text('No drafts yet.');
      return Column(children:[for(final d in records)Card(child:ListTile(title:Text(d['title']?.toString()??'Draft'),subtitle:Text(d['message']?.toString()??'',maxLines:2,overflow:TextOverflow.ellipsis),trailing:const Text('Draft')))]);
    }),
  ]);
}
