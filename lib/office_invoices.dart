import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:cross_file/cross_file.dart';
import 'package:share_plus/share_plus.dart';

typedef OfficeData = Map<String,dynamic>;
const _origin='https://unique-agency-desktop.zafaralimohd8686.workers.dev';
String _s(dynamic v)=>v?.toString()??'';
double _n(dynamic v)=>double.tryParse(_s(v))??0;
String _money(dynamic v)=>'₹'+_n(v).toStringAsFixed(2);
List<OfficeData> _list(dynamic v)=>v is List?v.whereType<Map>().map((e)=>Map<String,dynamic>.from(e)).toList():[];
Map<String,int> officeVersion(dynamic v){
 if(v is Timestamp)return {'seconds':v.seconds,'nanoseconds':v.nanoseconds};
 if(v is String){final m=RegExp(r'^(.*?)(?:\.(\d{1,9}))?Z$').firstMatch(v);if(m!=null){final d=DateTime.tryParse(m[1]!+'Z');if(d!=null)return {'seconds':d.millisecondsSinceEpoch~/1000,'nanoseconds':int.parse((m[2]??'').padRight(9,'0'))};}}
 throw Exception('Refresh invoice before changing it.');
}
Future<String> officeRole()async{
 final u=FirebaseAuth.instance.currentUser;if(u==null)throw Exception('Login again.');
 final d=await FirebaseFirestore.instance.collection('users').doc(u.uid).get(const GetOptions(source:Source.server));
 if(d.data()?['active']!=true||FirebaseAuth.instance.currentUser?.uid!=u.uid)throw Exception('Access denied.');
 return _s(d.data()?['role']);
}
Future<OfficeData> officeApi(String action,[OfficeData data=const {}])async{
 final u=FirebaseAuth.instance.currentUser;if(u==null)throw Exception('Login again.');
 final token=await u.getIdToken();if(token==null||FirebaseAuth.instance.currentUser?.uid!=u.uid)throw Exception('Login changed.');
 final r=await http.post(Uri.parse(_origin+'/api/desktop/'+action),headers:{'Origin':_origin,'Authorization':'Bearer '+token,'Content-Type':'application/json'},body:jsonEncode(data)).timeout(const Duration(seconds:45));
 if(FirebaseAuth.instance.currentUser?.uid!=u.uid)throw Exception('Login changed.');
 final body=jsonDecode(r.body);if(r.statusCode!=200||body is! Map)throw Exception(body is Map?_s(body['error']):'Office server unavailable.');
 return Map<String,dynamic>.from(body);
}
void _notice(BuildContext c,String s){if(c.mounted)ScaffoldMessenger.of(c).showSnackBar(SnackBar(content:Text(s)));}
Future<bool> _ask(BuildContext c,String title,String msg)async=>await showDialog<bool>(context:c,builder:(ctx)=>AlertDialog(title:Text(title),content:Text(msg),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Back')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Confirm'))]))??false;
bool officeFinalSale(OfficeData r)=>r['finalBillGenerated']==true&&r['stockDeducted']==true&&r['status']!='Cancelled'&&_s(r['invoiceNumber']).isNotEmpty;
String _day(DateTime d)=>d.toIso8601String().substring(0,10);
String _today()=>_day(DateTime.now().toUtc().add(const Duration(hours:5,minutes:30)));
Future<OfficeData?> _reason(BuildContext c,bool physical)async{
 final controller=TextEditingController();bool checked=false;
 final result=await showDialog<OfficeData>(context:c,builder:(ctx)=>StatefulBuilder(builder:(ctx,set)=>AlertDialog(title:const Text('Delete / cancel invoice'),content:Column(mainAxisSize:MainAxisSize.min,children:[TextField(controller:controller,maxLength:300,decoration:const InputDecoration(labelText:'Reason (required)')),if(physical)CheckboxListTile(value:checked,onChanged:(v)=>set(()=>checked=v??false),title:const Text('I confirm actual stock return or reconciliation.'))]),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Back')),FilledButton(onPressed:(){if(controller.text.trim().isNotEmpty&&(!physical||checked))Navigator.pop(ctx,{'reason':controller.text.trim(),'physicalConfirmed':checked});},child:const Text('Cancel invoice'))])));
 controller.dispose();return result;
}
Future<void> cancelOfficeSale(BuildContext c,String id,OfficeData r)async{
 final reason=await _reason(c,officeFinalSale(r));if(reason==null||!c.mounted)return;
 try{await officeApi('change-sale',{'orderId':id,'action':'cancel','updatedAt':officeVersion(r['updatedAt']),...reason});if(c.mounted)_notice(c,'Cancelled. Audit record retained.');}catch(e){if(c.mounted)_notice(c,e.toString());}
}
class PurchaseInvoicesScreen extends StatefulWidget{
 final bool reportOnly;
 const PurchaseInvoicesScreen({super.key,this.reportOnly=false});
 @override State<PurchaseInvoicesScreen> createState()=>_PurchaseInvoicesScreenState();
}
class _PurchaseInvoicesScreenState extends State<PurchaseInvoicesScreen>{
 List<OfficeData> records=[];dynamic cursor;bool admin=false,busy=false,loading=true;String error='',search='',status='All',from=_today().substring(0,7)+'-01',to=_today();
 @override void initState(){super.initState();load();}
 Future<void> load({bool older=false})async{
 if(busy)return;setState((){busy=true;loading=!older;error='';});
 try{
 final role=await officeRole();if(!['admin','receptionist'].contains(role)||widget.reportOnly&&role!='admin')throw Exception('Access denied.');
 final out=<OfficeData>[];dynamic next=older?cursor:null;
 for(int i=0;i<(widget.reportOnly?30:1);i++){final r=await officeApi('purchase-list',{'cursor':next});out.addAll(_list(r['records']));next=r['next'];if(next==null)break;}
 if(mounted)setState((){admin=role=='admin';records=older?[...records,...out]:out;cursor=next;});
 }catch(e){if(mounted)setState(()=>error=e.toString());}finally{if(mounted)setState((){busy=false;loading=false;});}}
 List<OfficeData> get filtered=>records.where((r){final d=_s(r['billDate']);return (!widget.reportOnly||d.compareTo(from)>=0&&d.compareTo(to)<=0)&&(status=='All'||r['status']==status)&&[r['supplier'],r['purchaseNumber'],r['reference'],r['billDate']].map(_s).join(' ').toLowerCase().contains(search.toLowerCase().trim());}).toList();
 Future<void> edit([OfficeData? r])async{if(await Navigator.push<bool>(context,MaterialPageRoute(builder:(_)=>OfficeInvoiceEditor(purchase:true,record:r)))==true&&mounted)await load();}
 Future<void> action(OfficeData r,String a)async{
 if(busy)return;OfficeData extra={};
 if(a=='cancel'){final value=await _reason(context,r['status']=='Finalized');if(value==null)return;extra=value;}else if(!await _ask(context,a=='confirm'?'Confirm purchase':'Finalize purchase',a=='confirm'?'No stock change.':'Confirm actual receipt of goods. Stock IN is recorded only once.'))return;
 if(!mounted)return;setState(()=>busy=true);
 try{await officeApi('purchase-action',{'id':r['id'],'action':a,'updatedAt':officeVersion(r['updatedAt']),...extra});if(mounted)_notice(context,'Purchase updated.');}catch(e){if(mounted)_notice(context,e.toString());}finally{if(mounted){setState(()=>busy=false);await load();}}
 }
 Future<void> view(OfficeData r)async{
 try{final x=await officeApi('purchase-view',{'id':r['id']});final d=Map<String,dynamic>.from(x['record'] as Map);if(!mounted)return;
 await showDialog<void>(context:context,builder:(ctx)=>AlertDialog(title:Text(_s(d['purchaseNumber'])),content:SizedBox(width:double.maxFinite,child:ListView(shrinkWrap:true,children:[Text([d['supplier'],d['reference'],d['billDate'],d['status']].map(_s).join(' · ')),..._list(d['items']).map((i)=>ListTile(title:Text(_s(i['productName'])),subtitle:Text(_s(i['quantity'])+' × '+_money(i['unitPrice'])),trailing:Text(_money(i['lineTotal'])))),Text('Total: '+_money(d['totalAmount']))])),actions:[
 TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Close')),
 if(d['status']=='Finalized')TextButton(onPressed:()async{try{final fresh=await officeApi('purchase-view',{'id':d['id']});if((fresh['record'] as Map)['updatedAt']!=d['updatedAt'])throw Exception('Invoice changed. Reopen it.');
 String safe(dynamic v)=>_s(v).replaceAll('₹','Rs. ').replaceAll(RegExp(r'[^\x20-\x7e]'),'?');
 final pdf=pw.Document();pdf.addPage(pw.MultiPage(build:(_)=>[pw.Text('UNIQUE AGENCY - PURCHASE RECORD'),pw.Text(safe([d['supplier'],d['reference'],d['billDate']].join(' | '))),..._list(d['items']).map((i)=>pw.Text(safe([i['productName'],i['quantity'],_money(i['unitPrice']),_money(i['lineTotal'])].join(' | ')))),pw.Text(safe('Total: '+_money(d['totalAmount']))),pw.Text('Internal record. Retain original supplier tax invoice.')]));
 final bytes=await pdf.save();await Printing.layoutPdf(onLayout:(_)=>Future.value(bytes));}catch(e){if(ctx.mounted)_notice(ctx,e.toString());}},child:const Text('Print A4'))
 ]));}catch(e){if(mounted)_notice(context,e.toString());}}
 Future<void> chooseRange()async{final r=await showDateRangePicker(context:context,firstDate:DateTime(2000),lastDate:DateTime.now().add(const Duration(days:365)),initialDateRange:DateTimeRange(start:DateTime.parse(from),end:DateTime.parse(to)));if(r!=null&&mounted)setState((){from=_day(r.start);to=_day(r.end);});}
 Future<void> csv()async{
 String cell(dynamic v){var s=_s(v);if(RegExp(r'^\s*[=+@-]').hasMatch(s)||s.startsWith('\t')||s.startsWith('\r'))s="'"+s;return '"'+s.replaceAll('"','""')+'"';}
 final rows=<List<dynamic>>[['Date','Purchase','Supplier','Reference','Status','Amount INR'],...filtered.map((r)=>[r['billDate'],r['purchaseNumber'],r['supplier'],r['reference'],r['status'],r['totalAmount']])];
 final bytes=Uint8List.fromList(utf8.encode('\ufeff'+rows.map((r)=>r.map(cell).join(',')).join('\r\n')));
 try{await Share.shareXFiles([XFile.fromData(bytes,mimeType:'text/csv',name:'purchase_report.csv')],fileNameOverrides:['purchase_report.csv']);}catch(e){if(mounted)_notice(context,e.toString());}}
 @override Widget build(BuildContext context){final data=filtered;return Scaffold(appBar:AppBar(title:Text(widget.reportOnly?'Purchase Report':'Purchase Invoices'),actions:[IconButton(onPressed:busy?null:()=>load(),icon:const Icon(Icons.refresh))]),body:loading?const Center(child:CircularProgressIndicator()):error.isNotEmpty?Center(child:Text(error)):Column(children:[
 Padding(padding:const EdgeInsets.all(12),child:Column(children:[
 if(!widget.reportOnly)FilledButton.icon(onPressed:busy?null:()=>edit(),icon:const Icon(Icons.add),label:const Text('New Purchase Invoice')),
 if(widget.reportOnly)...[OutlinedButton(onPressed:chooseRange,child:Text(from+' to '+to)),Text('Finalized purchases: '+_money(data.where((r)=>r['status']=='Finalized'&&r['stockAdded']==true).fold<double>(0,(s,r)=>s+_n(r['totalAmount'])))),if(cursor!=null)const Text('Partial totals: 3,000 record safety limit. CSV disabled.'),TextButton(onPressed:cursor==null&&data.isNotEmpty?csv:null,child:const Text('CSV / Share'))],
 TextField(onChanged:(v)=>setState(()=>search=v),decoration:const InputDecoration(prefixIcon:Icon(Icons.search),labelText:'Search supplier, invoice or date')),
 DropdownButton<String>(isExpanded:true,value:status,items:['All','Pending','Confirmed','Finalized','Cancelled'].map((x)=>DropdownMenuItem(value:x,child:Text(x))).toList(),onChanged:(v)=>setState(()=>status=v??'All')),
 ])),
 Expanded(child:ListView.builder(itemCount:data.length+1,itemBuilder:(_,i){if(i==data.length)return Column(children:[if(data.isEmpty)const Text('No purchases found'),if(!widget.reportOnly&&cursor!=null)TextButton(onPressed:busy?null:()=>load(older:true),child:const Text('Load older purchases'))]);final r=data[i],state=_s(r['status']);return Card(child:Padding(padding:const EdgeInsets.all(12),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
 Text(_s(r['supplier']),style:const TextStyle(fontWeight:FontWeight.bold,fontSize:18)),Text([r['reference'],r['purchaseNumber'],r['billDate'],state,_money(r['totalAmount'])].map(_s).join(' · ')),
 Wrap(spacing:8,children:[TextButton(onPressed:busy?null:()=>view(r),child:const Text('View / Print')),if(!widget.reportOnly&&state=='Pending')TextButton(onPressed:busy?null:()=>action(r,'confirm'),child:const Text('Confirm')),if(!widget.reportOnly&&state=='Confirmed'&&admin)FilledButton(onPressed:busy?null:()=>action(r,'finalize'),child:const Text('Finalize / Stock IN')),if(!widget.reportOnly&&state=='Confirmed'&&!admin)const Text('Final billing: office computer only'),if(!widget.reportOnly&&admin&&state!='Cancelled')...[TextButton(onPressed:busy?null:()=>edit(r),child:const Text('Edit')),TextButton(onPressed:busy?null:()=>action(r,'cancel'),child:const Text('Delete / Cancel'))]])
 ])));}))
 ]));}
}
class _Line{
 final String id,name,brand;String qty,rate;
 _Line(this.id,this.name,this.brand,this.qty,this.rate);
 int? get q=>int.tryParse(qty);double? get p=>double.tryParse(rate);
 bool get valid=>id.isNotEmpty&&(q??0)>0&&p!=null&&p!.isFinite&&p!>0&&((p!*100)-(p!*100).round()).abs()<0.000001;
 double get total=>valid?p!*q!:0;
 OfficeData get api=>{'productId':id,'quantity':q,'unitPrice':p};
}
class OfficeInvoiceEditor extends StatefulWidget{
 final bool purchase,draft;final OfficeData? record;final String? orderId;
 const OfficeInvoiceEditor({super.key,required this.purchase,this.record,this.orderId,this.draft=false});
 @override State<OfficeInvoiceEditor> createState()=>_OfficeInvoiceEditorState();
}
class _OfficeInvoiceEditorState extends State<OfficeInvoiceEditor>{
 final lines=<_Line>[];final supplier=TextEditingController(),reference=TextEditingController(),reason=TextEditingController();
 List<OfficeData> products=[];final costs=<String,double>{},margins=<String,double>{};String role='',date=_today(),term='',error='';bool loading=true,saving=false,physical=false,complete=true;
 bool get edit=>widget.record!=null;bool get finalized=>edit&&(widget.purchase?widget.record!['status']=='Finalized':officeFinalSale(widget.record!));
 String name(OfficeData p)=>_s(p['name']??p['productName']??p['id']);
 double selling(OfficeData p)=>_n(p['sellingPrice']??p['wholesalePrice']??p['wholesale_price']??p['price']??p['mrp']);
 @override void initState(){super.initState();final r=widget.record;if(r!=null){supplier.text=_s(r['supplier']);reference.text=_s(r['reference']);if(r['billDate']!=null)date=_s(r['billDate']);for(final i in _list(r['items'])){lines.add(_Line(_s(i['productId']),_s(i['productName']),_s(i['brandName']),_s(i['quantity']),_s(i['unitPrice'])));}}load();}
 @override void dispose(){supplier.dispose();reference.dispose();reason.dispose();super.dispose();}
 Future<void> load()async{
 try{final current=await officeRole();if(widget.purchase&&!['admin','receptionist'].contains(current)||!widget.draft&&edit&&current!='admin'||!widget.draft&&!widget.purchase&&current!='admin'||widget.draft&&!['admin','receptionist','salesman','delivery_boy'].contains(current))throw Exception('Permission denied.');
 final db=FirebaseFirestore.instance;QueryDocumentSnapshot<OfficeData>? last;final out=<OfficeData>[];
 for(int i=0;i<10;i++){Query<OfficeData> q=db.collection('products').orderBy(FieldPath.documentId).limit(300);if(last!=null)q=q.startAfterDocument(last);final d=await q.get(const GetOptions(source:Source.server));out.addAll(d.docs.map((x)=>{...x.data(),'id':x.id}));if(d.docs.length<300)break;if(i==9)complete=false;last=d.docs.last;}
 if(widget.purchase&&current=='admin'){dynamic cursor;for(int i=0;i<30;i++){final d=await officeApi('private-product-prices',{'cursor':cursor});for(final x in _list(d['records'])){costs[_s(x['id'])]=_n(x['purchasePrice']);}cursor=d['next'];if(cursor==null)break;}}
 if(current=='admin'||current=='receptionist'||current=='salesman'||current=='delivery_boy'){dynamic cursor;for(int i=0;i<30;i++){final d=await officeApi('staff-selling-margins',{'cursor':cursor});for(final x in _list(d['records'])){if(x['sellingMarginPercent']!=null)margins[_s(x['id'])]=_n(x['sellingMarginPercent']);}cursor=d['next'];if(cursor==null)break;}}
 if(mounted)setState((){role=current;products=out;loading=false;});}catch(e){if(mounted)setState((){error=e.toString();loading=false;});}}
 List<OfficeData> get matches{final words=term.trim().toLowerCase().split(RegExp(r'\s+')).where((w)=>w.isNotEmpty);if(words.isEmpty)return [];return products.where((p)=>words.every((w)=>[name(p),p['brandName'],p['productCode'],p['sku'],p['barcode']].map(_s).join(' ').toLowerCase().contains(w))).take(25).toList();}
 void add(OfficeData p){final id=_s(p['id']);if(lines.any((l)=>l.id==id)||lines.length>=100){_notice(context,'Already selected or 100 product limit. Change quantity below.');return;}final value=widget.purchase?(role=='admin'?costs[id]??0:0):selling(p);setState(()=>lines.add(_Line(id,name(p),_s(p['brandName']),'1',value>0?value.toStringAsFixed(2):'')));}
 Future<void> save({bool master=false})async{
 if(saving||loading)return;
 if(lines.isEmpty||lines.any((l)=>!l.valid)||lines.map((l)=>l.id).toSet().length!=lines.length){_notice(context,'Enter valid products, positive quantity and rates (two decimals).');return;}
 if(!master&&widget.purchase&&!edit&&(supplier.text.trim().isEmpty||reference.text.trim().isEmpty)){_notice(context,'Enter supplier and invoice number.');return;}
 if(!master&&edit&&!widget.draft&&(reason.text.trim().isEmpty||finalized&&!physical)){_notice(context,'Reason and actual stock confirmation required.');return;}
 if(master&&!await _ask(context,widget.purchase?'Save master purchase rates?':'Save master selling rates?','Only permanent rates will change. Invoice remains unsaved and stock is unchanged.'))return;
 if(!master&&finalized&&!await _ask(context,'Save correction?','Stock difference will be reconciled. Original invoice remains in audit.'))return;
 if(!mounted)return;setState(()=>saving=true);
 try{
 final items=lines.map((l)=>l.api).toList();
 if(master){await officeApi('product-master-rates',{'type':widget.purchase?'purchase':'selling','items':lines.map((l)=>{'productId':l.id,'price':l.p}).toList()});if(mounted)_notice(context,'Master rates saved. Invoice remains unsaved.');}
 else if(widget.purchase){await officeApi('purchase-action',{'action':edit?'edit':'create',if(edit)'id':widget.record!['id'],if(edit)'updatedAt':officeVersion(widget.record!['updatedAt']),if(!edit)'supplier':supplier.text.trim(),if(!edit)'reference':reference.text.trim(),if(!edit)'billDate':date,'items':items,'reason':reason.text.trim(),'physicalConfirmed':physical});}
 else if(widget.draft){
 final db=FirebaseFirestore.instance,u=FirebaseAuth.instance.currentUser;if(u==null)throw Exception('Login again.');
 final current=await officeRole();
 await db.runTransaction((tx)async{
 final ref=db.collection('orders').doc(widget.orderId),account=db.collection('users').doc(u.uid);
 final snap=await tx.get(ref),a=await tx.get(account),d=snap.data();
 if(d==null||a.data()?['active']!=true||a.data()?['role']!=current||FirebaseAuth.instance.currentUser?.uid!=u.uid)throw Exception('Access denied.');
 if(d['updatedAt']!=widget.record!['updatedAt']||d['finalBillGenerated']==true||d['stockDeducted']==true||['Picked Up','Delivered'].contains(d['deliveryStatus'])||!['Pending','Confirmed'].contains(d['status']))throw Exception('Order changed or locked.');
 if(current!='admin'&&(d['status']!='Pending'||current!='receptionist'&&d['createdBy']!=u.uid))throw Exception('Confirmed Reception orders must be edited on the authorized office computer.');
 if(current=='admin'&&d['autoBillState']=='Scheduled')throw Exception('Hold the automatic bill before editing.');
 if(!['admin','receptionist'].contains(current)){
 final rates={for(final i in _list(d['items']))_s(i['productId']):_n(i['unitPrice'])};
 for(final l in lines){if(rates.containsKey(l.id)){if(rates[l.id]!=l.p)throw Exception('Rate cannot be changed.');}else{final p=await tx.get(db.collection('products').doc(l.id));if(!p.exists||selling(p.data()!)!=l.p)throw Exception('Product rate changed. Reopen order.');}}
 }
 final total=lines.fold<double>(0,(s,l)=>s+(l.total*100).round())/100,paid=_n(d['amountPaid']);
 if(total<paid)throw Exception('Total below paid amount.');
 final due=((total-paid)*100).round()/100;
 tx.update(ref,{'items':lines.map((l)=>{...l.api,'productName':l.name,'brandName':l.brand,'lineTotal':(l.total*100).round()/100}).toList(),'totalAmount':total,'balanceDue':due,'paymentStatus':due==0?'Paid':paid>0?'Partially Paid':'Unpaid','updatedAt':FieldValue.serverTimestamp()});
 });
 }
 else{await officeApi('change-sale',{'action':'edit','orderId':widget.orderId,'updatedAt':officeVersion(widget.record!['updatedAt']),'items':items,'reason':reason.text.trim(),'physicalConfirmed':physical});}
 if(mounted&&!master)Navigator.pop(context,true);
 }catch(e){if(mounted)_notice(context,e.toString());}finally{if(mounted)setState(()=>saving=false);}}
 @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:Text(widget.purchase?(edit?'Edit purchase':'New Purchase Invoice'):widget.draft?'Edit Order':'Edit Final Sales Invoice')),body:loading?const Center(child:CircularProgressIndicator()):error.isNotEmpty?Center(child:Text(error)):PopScope(canPop:!saving,child:ListView(padding:const EdgeInsets.all(16),children:[
 if(widget.purchase)...[TextField(controller:supplier,enabled:!edit&&!saving,maxLength:150,decoration:const InputDecoration(labelText:'Supplier / company')),TextField(controller:reference,enabled:!edit&&!saving,maxLength:100,decoration:const InputDecoration(labelText:'Supplier invoice number')),OutlinedButton(onPressed:edit||saving?null:()async{final d=await showDatePicker(context:context,firstDate:DateTime(2000),lastDate:DateTime(2100),initialDate:DateTime.parse(date));if(d!=null&&mounted)setState(()=>date=_day(d));},child:Text('Bill date: '+date))],
 TextField(enabled:!saving,onChanged:(v)=>setState(()=>term=v),decoration:const InputDecoration(prefixIcon:Icon(Icons.search),labelText:'Search product or brand')),
 Text(products.length.toString()+' products loaded'+(complete?'':' (partial catalogue)')),
 ...matches.map((p)=>ListTile(title:Text(name(p)),subtitle:Text(_s(p['brandName'])+' · MRP '+_money(p['mrp'])+' · Selling '+_money(selling(p))+(margins.containsKey(_s(p['id']))?' · Selling margin '+margins[_s(p['id'])]!.toStringAsFixed(2)+'%':' · Selling margin not set')+(widget.purchase&&role=='admin'?' · Purchase '+_money(costs[_s(p['id'])]):'')),trailing:const Icon(Icons.add_circle),onTap:saving?null:()=>add(p))),
 ...lines.map((l)=>Card(key:ValueKey(l.id),child:Padding(padding:const EdgeInsets.all(10),child:Column(children:[Row(children:[Expanded(child:Text(l.name)),IconButton(onPressed:saving?null:()=>setState(()=>lines.remove(l)),icon:const Icon(Icons.delete_outline))]),Row(children:[Expanded(child:TextFormField(initialValue:l.qty,enabled:!saving,keyboardType:TextInputType.number,onChanged:(v)=>setState(()=>l.qty=v),decoration:const InputDecoration(labelText:'Qty'))),const SizedBox(width:10),Expanded(child:TextFormField(initialValue:l.rate,enabled:!saving&&(!widget.draft||['admin','receptionist'].contains(role)),keyboardType:const TextInputType.numberWithOptions(decimal:true),onChanged:(v)=>setState(()=>l.rate=v),decoration:InputDecoration(labelText:widget.purchase?'Supplier rate ₹':'Selling rate ₹')))]),Text('Line: '+_money(l.total))])))),
 Text('Total: '+_money(lines.fold<double>(0,(s,l)=>s+l.total)),style:const TextStyle(fontWeight:FontWeight.bold,fontSize:20)),
 if(edit&&!widget.draft)TextField(controller:reason,enabled:!saving,maxLength:300,decoration:const InputDecoration(labelText:'Reason (required)')),
 if(finalized)CheckboxListTile(value:physical,onChanged:saving?null:(v)=>setState(()=>physical=v??false),title:const Text('I confirm actual goods received, dispatched or returned match this adjustment.')),
 if(finalized)const Text('Original invoice retained in audit. Internal correction, not replacement tax invoice.'),
 if(role=='admin')OutlinedButton(onPressed:saving?null:()=>save(master:true),child:Text(widget.purchase?'Save Purchase Rates to Product Master':'Save Selling Rates to Product Master')),
 FilledButton(onPressed:saving?null:()=>save(),child:Text(saving?'Saving…':widget.purchase&&!edit?'Save Pending Purchase':'Save Changes')),
 ])));
}
class InvoiceAuditScreen extends StatefulWidget{
 const InvoiceAuditScreen({super.key});
 @override State<InvoiceAuditScreen> createState()=>_InvoiceAuditScreenState();
}
class _InvoiceAuditScreenState extends State<InvoiceAuditScreen>{
 List<OfficeData> records=[];dynamic cursor;bool busy=true;String error='';
 @override void initState(){super.initState();load();}
 Future<void> load({bool older=false})async{setState(()=>busy=true);try{if(await officeRole()!='admin')throw Exception('Admin only.');final r=await officeApi('invoice-audit',{'cursor':older?cursor:null});if(mounted)setState((){records=older?[...records,..._list(r['records'])]:_list(r['records']);cursor=r['next'];error='';});}catch(e){if(mounted)setState(()=>error=e.toString());}finally{if(mounted)setState(()=>busy=false);}}
 @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('Invoice Audit'),actions:[IconButton(onPressed:busy?null:()=>load(),icon:const Icon(Icons.refresh))]),body:busy&&records.isEmpty?const Center(child:CircularProgressIndicator()):ListView(padding:const EdgeInsets.all(12),children:[if(error.isNotEmpty)Text(error),if(records.isEmpty)const Text('No audit records'),...records.map((r)=>Card(child:ExpansionTile(title:Text(_s(r['kind'])+' · '+_s(r['action'])),subtitle:Text(_s(r['reason'])+' · '+_s(r['createdAt'])),children:[Padding(padding:const EdgeInsets.all(12),child:SelectableText(const JsonEncoder.withIndent('  ').convert({'before':r['before'],'changes':r['changes'],'actor':r['actor']})))]))),if(cursor!=null)TextButton(onPressed:busy?null:()=>load(older:true),child:const Text('Load older records'))]));
}
