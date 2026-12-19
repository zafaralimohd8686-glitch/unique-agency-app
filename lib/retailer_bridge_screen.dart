import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:http/http.dart' as http;

// Dedicated service, separate from billing and staff notification services.
const _bridge = 'https://unique-agency-retailer-bridge.zafaralimohd8686.workers.dev';

class RetailerBridgeScreen extends StatefulWidget {
  const RetailerBridgeScreen({super.key});
  @override
  State<RetailerBridgeScreen> createState() => _RetailerBridgeScreenState();
}

class _RetailerBridgeScreenState extends State<RetailerBridgeScreen> {
  List<Map<String,dynamic>> complaints = [];
  String role = '';
  String? error;
  bool busy = true;

  @override
  void initState() {
    super.initState();
    refresh();
  }

  Future<Map<String,dynamic>> request(String path, {Map<String,dynamic>? body}) async {
    final user = FirebaseAuth.instance.currentUser;
    final token = await user?.getIdToken();
    if (token == null || FirebaseAuth.instance.currentUser?.uid != user?.uid) {
      throw Exception('Please sign in again.');
    }
    final uri = Uri.parse('$_bridge/api/$path');
    final headers = {'Authorization': 'Bearer $token', 'Content-Type': 'application/json'};
    final response = await (body == null
      ? http.get(uri, headers: headers)
      : http.post(uri, headers: headers, body: jsonEncode(body))).timeout(const Duration(seconds: 25));
    if (FirebaseAuth.instance.currentUser?.uid != user?.uid) {
      throw Exception('Please sign in again.');
    }
    Map<String,dynamic> data;
    try {
      data = Map<String,dynamic>.from(jsonDecode(response.body) as Map);
    } catch (_) {
      throw Exception('Retailer bridge is not available. Contact Admin.');
    }
    if (response.statusCode != 200) {
      throw Exception(data['error'] ?? 'Retailer bridge unavailable.');
    }
    return data;
  }

  Future<void> refresh() async {
    if (mounted) setState(() { busy = true; error = null; });
    try {
      final data = await request('complaints');
      final list = (data['complaints'] as List).map((d) => Map<String,dynamic>.from(d as Map)).toList();
      if (mounted) setState(() { complaints = list; role = data['role'].toString(); });
    } catch (_) {
      if (mounted) setState(() { complaints = []; role = ''; error = 'Retailer service is not connected or access cannot be verified.'; });
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> answer(Map<String,dynamic> complaint) async {
    String reply = '';
    final value = await showDialog<String>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('Reply to complaint'),
      content: TextField(maxLength: 2000, minLines: 3, maxLines: 6,
        decoration: const InputDecoration(labelText:'Response'), onChanged: (v) => reply = v),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('CANCEL')),
        FilledButton(onPressed: () { if (reply.trim().isNotEmpty) Navigator.pop(ctx, reply.trim()); }, child: const Text('SEND')),
      ],
    ));
    if (value == null || !mounted || busy) return;
    setState(() => busy = true);
    try {
      await request('complaints/reply', body: {'id':complaint['id'],'reply':value});
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Response saved.')));
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Response could not be saved. Refresh and try again.')));
    } finally {
      if (mounted) await refresh();
    }
  }

  Future<void> publish() async {
    setState(() => busy = true);
    try {
      final data = await request('advertisement/publish', body: {});
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(data['published']==true?'Advertisement published to Retailer App.':'Advertisement removed from Retailer App.')));
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Unable to publish. Only active text/photo announcements are supported.')));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> shopAction({required bool linking}) async {
    if (busy) return;
    setState(() => busy = true);
    List<QueryDocumentSnapshot<Map<String,dynamic>>> shops;
    try {
      final records = await FirebaseFirestore.instance.collection('retailers')
          .get(const GetOptions(source: Source.server)).timeout(const Duration(seconds: 20));
      shops = records.docs;
      shops.sort((a,b) => (a.data()['shopName']??'').toString().compareTo((b.data()['shopName']??'').toString()));
    } catch (_) {
      if (mounted) {
        setState(() => busy = false);
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not verify existing shops.')));
      }
      return;
    }
    if (!mounted) return;
    String? selected;
    String code = '';
    String search = '';
    bool verified = false;
    final selection = await showDialog<Map<String,dynamic>>(context:context,builder:(ctx)=>StatefulBuilder(
      builder:(ctx,update)=>AlertDialog(
        title: Text(linking?'Verify and link existing shop':'Synchronize shop orders'),
        content: SizedBox(width:400,child:Column(mainAxisSize:MainAxisSize.min,children:[
          if(linking)const Text('Verify the owner in person and use the code from their Retailer App. Do not link using a mobile number alone.'),
          TextField(decoration:const InputDecoration(labelText:'Search shop'),onChanged:(v)=>update(()=>search=v.trim().toLowerCase())),
          SizedBox(height:180,width:double.infinity,child:ListView(children:shops.where((doc){
            final data=doc.data();
            return '${data['shopName']} ${data['name']} ${data['mobile']}'.toLowerCase().contains(search);
          }).take(60).map((doc)=>ListTile(
            selected: selected==doc.id,
            title:Text((doc.data()['shopName']??doc.data()['name']??doc.id).toString()),
            subtitle:Text((doc.data()['mobile']??'').toString()),
            trailing:selected==doc.id?const Icon(Icons.check_circle):null,
            onTap:()=>update(()=>selected=doc.id),
          )).toList())),
          if(linking)...[
            TextField(decoration:const InputDecoration(labelText:'Retailer Link Code'),onChanged:(v)=>update(()=>code=v.trim())),
            CheckboxListTile(value:verified,onChanged:(v)=>update(()=>verified=v==true),
              title:const Text('I verified this shop owner in person.')),
          ],
        ])),
        actions:[
          TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('CANCEL')),
          FilledButton(onPressed:selected==null||(linking&&(!verified||code.isEmpty))?null:()=>Navigator.pop(ctx,{
            'shopId':selected,if(linking)'code':code,if(linking)'verifiedInPerson':verified,
          }),child:Text(linking?'VERIFY AND LINK':'SYNC ORDERS')),
        ],
      ),
    ));
    if (!mounted) return;
    if (selection == null) {
      setState(() => busy = false);
      return;
    }
    try {
      if(linking) {
        await request('shop/link',body:selection);
      }
      final result = await request('orders/sync',body:{'shopId':selection['shopId']});
      if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Synchronized ${result['synced']} recent orders.')));
    } catch (_) {
      if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Could not complete the operation. If linking succeeded, use Sync Shop Orders to retry.')));
    } finally {
      if(mounted)setState(()=>busy=false);
    }
  }

  String date(dynamic value) {
    final time=DateTime.tryParse(value?.toString()??'')?.toLocal();
    if(time==null)return 'Not recorded';
    return time.toString().split('.').first;
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Retailer Complaints'), actions: [
      IconButton(tooltip:'Refresh',onPressed: busy?null:refresh,icon: const Icon(Icons.refresh)),
    ]),
    body: busy ? const Center(child: CircularProgressIndicator()) : RefreshIndicator(
      onRefresh: refresh,
      child: ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.all(16), children: [
        if (error != null) ...[
          Text(error!),
          OutlinedButton(onPressed: refresh, child: const Text('RETRY')),
        ] else ...[
          if (role == 'admin') ...[
            FilledButton.icon(onPressed: publish, icon: const Icon(Icons.campaign), label: const Text('SYNC LIVE ADVERTISEMENT TO RETAILERS')),
            const Text('Publishes the currently active text or photo announcement.'),
            const SizedBox(height: 16),
          ],
          if(role=='admin') FilledButton.icon(onPressed:()=>shopAction(linking:true),icon:const Icon(Icons.link),label:const Text('LINK EXISTING SHOP')),
          if(['admin','receptionist'].contains(role)) ...[
            OutlinedButton.icon(onPressed:()=>shopAction(linking:false),icon:const Icon(Icons.sync),label:const Text('SYNC SHOP ORDERS')),
            const Text('Synchronizes the latest 100 orders for the verified shop.'),
            const SizedBox(height:16),
          ],
          if (complaints.isEmpty) const Text('No complaints submitted yet.'),
          ...complaints.map((d) => Card(child: Padding(padding: const EdgeInsets.all(14),child: Column(crossAxisAlignment: CrossAxisAlignment.start,children:[
            Text(d['shopName']?.toString()??'',style: const TextStyle(fontSize:18,fontWeight:FontWeight.bold)),
            Text(d['subject']?.toString()??'',style: const TextStyle(fontWeight:FontWeight.bold)),
            Text(d['message']?.toString()??''),
            Text('Submitted: ${date(d['createdAt'])}'),
            Text('Status: ${d['status']??''}'),
            if(d['reply']!=null)...[
              const Divider(),Text(d['reply'].toString()),Text('Answered: ${date(d['repliedAt'])}'),
            ],
            if(d['status']=='Open'&&['admin','receptionist'].contains(role))
              FilledButton(onPressed: ()=>answer(d),child:const Text('REPLY')),
          ])))),
        ],
      ]),
    ),
  );
}
