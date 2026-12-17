import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class AdminForegroundAlerts extends StatefulWidget {
  final Widget child;
  const AdminForegroundAlerts({super.key,required this.child});
  @override
  State<AdminForegroundAlerts> createState()=>_AdminForegroundAlertsState();
}
class _AdminForegroundAlertsState extends State<AdminForegroundAlerts> with WidgetsBindingObserver {
  static const _channel=MethodChannel('unique_agency/admin_alerts');
  final _subscriptions=<StreamSubscription<QuerySnapshot<Map<String,dynamic>>>>[];
  final _seen=<String,Set<String>>{};
  final _orderStates=<String,Map<String,dynamic>>{};
  bool _ordersInitialized=false;
  OverlayEntry? _banner;
  Timer? _timer;
  bool _active=false;
  String? _uid;
  @override
  void initState(){
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _active=WidgetsBinding.instance.lifecycleState==null||WidgetsBinding.instance.lifecycleState==AppLifecycleState.resumed;
    WidgetsBinding.instance.addPostFrameCallback((_) {if(mounted)_start();});
  }
  @override
  void didChangeAppLifecycleState(AppLifecycleState state){
    _active=state==AppLifecycleState.resumed;
    if(!_active)_hide();
  }
  Future<void> _start() async {
    final uid=FirebaseAuth.instance.currentUser?.uid;
    if(uid==null)return;
    try {
      final db=FirebaseFirestore.instance;
      final account=await db.collection('users').doc(uid).get(const GetOptions(source:Source.server));
      if(!mounted||FirebaseAuth.instance.currentUser?.uid!=uid||account.data()?['active']!=true||account.data()?['role']!='admin')return;
      _uid=uid;
      for(final name in ['orders','payments']){
        final Query<Map<String,dynamic>> query = name=='orders'
            ? db.collection(name)
            : db.collection(name).where('status',isEqualTo:'Pending');
        final sub=query.snapshots(includeMetadataChanges:true).listen(
          (s)=>_onSnapshot(name,s),onError:(Object error){debugPrint('Admin alerts unavailable: $error');});
        _subscriptions.add(sub);
      }
      try {await _channel.invokeMethod<void>('requestPermission');} catch(e){debugPrint('Notification permission: $e');}
    }catch(e){debugPrint('Admin alerts setup: $e');}
  }
  void _onSnapshot(String name,QuerySnapshot<Map<String,dynamic>> snapshot){
    if(!mounted||FirebaseAuth.instance.currentUser?.uid!=_uid||snapshot.metadata.isFromCache||snapshot.metadata.hasPendingWrites)return;
    if(name=='orders'){
      _onOrders(snapshot);
      return;
    }
    final ids=snapshot.docs.map((doc)=>doc.id).toSet();
    if(!_seen.containsKey(name)){_seen[name]=ids;return;}
    final added=ids.difference(_seen[name]!);
    _seen[name]!.addAll(ids);
    if(!_active||added.isEmpty)return;
    final count=added.length;
    const title='New Payment Received';
    final body=count==1?'A new request is waiting for your review.':count.toString()+' new requests are waiting for your review.';
    _notify(title,body);
  }
  bool _isConfirmed(Map<String,dynamic> data) =>
      data['confirmed']==true ||
      data['status']=='Confirmed';

  bool _isDelivered(Map<String,dynamic> data) =>
      data['deliveryStatus']=='Delivered' ||
      data['status']=='Delivered';

  void _onOrders(QuerySnapshot<Map<String,dynamic>> snapshot){
    final next=<String,Map<String,dynamic>>{
      for(final doc in snapshot.docs) doc.id:doc.data(),
    };

    // Existing orders at app startup are not new events.
    if(!_ordersInitialized){
      _orderStates.addAll(next);
      _ordersInitialized=true;
      return;
    }

    final events=<String,int>{};
    void add(String title){
      events.update(title,(count)=>count+1,ifAbsent:()=>1);
    }

    for(final entry in next.entries){
      final old=_orderStates[entry.key];
      final current=entry.value;

      if(old==null){
        add('New Order Received');
        if(_isConfirmed(current))add('Order Confirmed');
        if(current['finalBillGenerated']==true)add('Final Bill Generated');
        if(_isDelivered(current))add('Delivery Completed');
        continue;
      }

      if(!_isConfirmed(old)&&_isConfirmed(current)){
        add('Order Confirmed');
      }
      if(old['finalBillGenerated']!=true &&
          current['finalBillGenerated']==true){
        add('Final Bill Generated');
      }
      if(!_isDelivered(old)&&_isDelivered(current)){
        add('Delivery Completed');
      }
    }

    // Keep the last server state even while the app is in background,
    // so background events are not replayed as live foreground alerts.
    _orderStates
      ..clear()
      ..addAll(next);

    if(!_active||events.isEmpty)return;

    if(events.length==1){
      final event=events.entries.first;
      _notify(event.key,event.value==1
          ? 'Open Orders to view the latest update.'
          : '${event.value} orders updated. Open Orders for details.');
    }else{
      final summary=events.entries.map(
        (event)=>'${event.key}: ${event.value}',
      ).join(' | ');
      _notify('New Business Updates',summary);
    }
  }

  Future<void> _notify(String title,String body) async {
    if(!mounted||!_active)return;
    _hide();
    final overlay=Overlay.maybeOf(context,rootOverlay:true);
    if(overlay!=null){
      _banner=OverlayEntry(builder:(context)=>Positioned(top:0,left:10,right:10,child:SafeArea(child:Material(
        elevation:10,borderRadius:BorderRadius.circular(16),color:const Color(0xFF08275D),child:Padding(
          padding:const EdgeInsets.fromLTRB(14,10,6,10),child:Row(children:[
            const Icon(Icons.notifications_active,color:Color(0xFFFFD66B),size:30),
            const SizedBox(width:10),
            Expanded(child:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.start,children:[
              Text(title,style:const TextStyle(color:Color(0xFFFFD66B),fontSize:16,fontWeight:FontWeight.w900)),
              Text(body,style:const TextStyle(color:Colors.white)),
            ])),
            IconButton(tooltip:'Dismiss',onPressed:_hide,icon:const Icon(Icons.close,color:Colors.white)),
          ]),
        ),
      ))));
      overlay.insert(_banner!);
      _timer=Timer(const Duration(seconds:6),_hide);
    }
    try {
      final sent=await _channel.invokeMethod<bool>('show',{'title':title,'body':body})??false;
      if(!sent&&mounted&&_active){await SystemSound.play(SystemSoundType.click);await HapticFeedback.mediumImpact();}
    } catch(e){if(mounted&&_active){await SystemSound.play(SystemSoundType.click);await HapticFeedback.mediumImpact();}}
  }
  void _hide(){_timer?.cancel();_timer=null;_banner?.remove();_banner=null;}
  @override
  void dispose(){
    WidgetsBinding.instance.removeObserver(this);
    for(final s in _subscriptions){s.cancel();}
    _hide();super.dispose();
  }
  @override
  Widget build(BuildContext context)=>widget.child;
}
