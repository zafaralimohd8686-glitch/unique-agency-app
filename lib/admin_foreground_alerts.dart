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
        final sub=db.collection(name).where('status',isEqualTo:'Pending').snapshots(includeMetadataChanges:true).listen(
          (s)=>_onSnapshot(name,s),onError:(Object error){debugPrint('Admin alerts unavailable: $error');});
        _subscriptions.add(sub);
      }
      try {await _channel.invokeMethod<void>('requestPermission');} catch(e){debugPrint('Notification permission: $e');}
    }catch(e){debugPrint('Admin alerts setup: $e');}
  }
  void _onSnapshot(String name,QuerySnapshot<Map<String,dynamic>> snapshot){
    if(!mounted||FirebaseAuth.instance.currentUser?.uid!=_uid||snapshot.metadata.isFromCache||snapshot.metadata.hasPendingWrites)return;
    final ids=snapshot.docs.map((doc)=>doc.id).toSet();
    if(!_seen.containsKey(name)){_seen[name]=ids;return;}
    final added=ids.difference(_seen[name]!);
    _seen[name]!.addAll(ids);
    if(!_active||added.isEmpty)return;
    final count=added.length;
    final title=name=='orders'?'New Order':'New Payment';
    final body=count==1?'A new request is waiting for your review.':count.toString()+' new requests are waiting for your review.';
    _notify(title,body);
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

