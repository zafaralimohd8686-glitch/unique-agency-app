import 'dart:convert';
import 'office_invoices.dart';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cross_file/cross_file.dart';
import 'package:share_plus/share_plus.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

const _navy = Color(0xFF08275D);
const _gold = Color(0xFFFFD66B);
typedef _Data = Map<String, dynamic>;
String _s(dynamic x, [String fallback = '']) {
  final v = x?.toString().trim() ?? '';
  return v.isEmpty ? fallback : v;
}
int _paise(dynamic v) {
  final n = v is num ? v.toDouble() : double.tryParse(_s(v));
  return n != null && n.isFinite ? (n * 100).round() : 0;
}
int _units(dynamic v) {
  final n = v is num ? v : num.tryParse(_s(v));
  return n != null && n.isFinite ? n.toInt() : 0;
}
String _money(int p) => '₹' + (p / 100).toStringAsFixed(2);
DateTime? _date(dynamic v) => v is Timestamp ? v.toDate().toLocal() : null;
String _day(DateTime d) => d.day.toString().padLeft(2,'0') + '/' + d.month.toString().padLeft(2,'0') + '/' + d.year.toString();
String _dayLabel(dynamic v) {
  final d = _date(v); return d == null ? 'Not dated' : _day(d);
}
bool _final(_Data d) => d['finalBillGenerated'] == true && d['status'] != 'Cancelled';
String _shop(_Data d) => _s(d['shopName'], _s(d['retailerName'], 'Retailer'));
int _due(_Data d) {
  final p = _paise(d['totalAmount']) - _paise(d['amountPaid']);
  return p > 0 ? p : 0;
}
class _Group {
  final String name;
  int count = 0, amount = 0, paid = 0, due = 0, units = 0, input = 0, output = 0;
  _Group(this.name);
}
class _ReportData {
  final List<QueryDocumentSnapshot<_Data>> orders, payments, stock, history;
  const _ReportData(this.orders, this.payments, this.stock, this.history);
}
class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});
  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}
class _ReportsScreenState extends State<ReportsScreen> {
  final db = FirebaseFirestore.instance;
  final search = TextEditingController();
  late DateTimeRange range;
  late Future<_ReportData> report;
  String mode = 'Sales', query = '', brand = '';
  bool exporting = false;
  static const modes = ['Sales','Brands','Products','Retailers','Payments','Credit','Stock','Staff'];
  static const icons = [Icons.point_of_sale,Icons.business,Icons.inventory_2,Icons.store,Icons.payments,Icons.account_balance_wallet,Icons.warehouse,Icons.badge];
  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    range = DateTimeRange(start: DateTime(now.year,now.month),end: DateTime(now.year,now.month,now.day));
    report = _load();
  }
  @override
  void dispose() { search.dispose(); super.dispose(); }
  Future<_ReportData> _load() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) throw Exception('Please login again');
    const server = GetOptions(source: Source.server);
    final account = await db.collection('users').doc(uid).get(server);
    if (account.data()?['role'] != 'admin' || account.data()?['active'] != true) throw Exception('Admin access required');
    final r = await Future.wait([
      db.collection('orders').get(server), db.collection('payments').get(server),
      db.collection('stock').get(server), db.collection('stock_history').get(server),
    ]);
    if (FirebaseAuth.instance.currentUser?.uid != uid) throw Exception('Login session changed');
    return _ReportData(r[0].docs,r[1].docs,r[2].docs,r[3].docs);
  }
  bool _within(dynamic v) {
    final d = _date(v);
    final first = DateTime(range.start.year,range.start.month,range.start.day);
    final end = DateTime(range.end.year,range.end.month,range.end.day + 1);
    return d != null && !d.isBefore(first) && d.isBefore(end);
  }
  void _preset(int t) {
    final d = DateTime.now();
    final end = DateTime(d.year,d.month,d.day);
    setState(() => range = DateTimeRange(start: t == 0 ? end : t == 1 ? DateTime(d.year,d.month) : DateTime(d.year),end: end));
  }
  Future<void> _selectRange() async {
    final now = DateTime.now();
    final r = await showDateRangePicker(context: context,firstDate: DateTime(2000),lastDate: DateTime(now.year+1),initialDateRange: range);
    if (r != null && mounted) setState(() => range = r);
  }
  List<_Data> _items(_Data d) {
    final x = d['items'];
    return x is List ? x.whereType<Map>().map((i) => Map<String,dynamic>.from(i)).toList() : [];
  }
  int _line(_Data i) => i['lineTotal'] != null ? _paise(i['lineTotal']) : _units(i['quantity']) * _paise(i['unitPrice']);
  List<String> _columns() {
    switch (mode) {
      case 'Sales': return ['Date','Invoice','Shop','Billed','Paid to date','Due now'];
      case 'Brands': return ['Brand','Units','Sales'];
      case 'Products': return ['Product','Brand','Units','Sales'];
      case 'Retailers': return ['Shop','Bills','Billed','Paid to date','Due now'];
      case 'Payments': return ['Approved date','Invoice','Collector','Amount'];
      case 'Credit': return ['Shop','Bills','Total billed','Received','Due now'];
      case 'Stock': return ['Product','Stock IN','Stock OUT','Current stock'];
      default: return ['Staff','Orders booked','Booked value','Final bills','Final billed'];
    }
  }
  List<List<String>> _rows(_ReportData data) {
    final finalBills = data.orders.where((d) => _final(d.data())).toList();
    final billed = finalBills.where((d) => _within(d.data()['finalBillAt'] ?? d.data()['createdAt'])).toList();
    final groups = <String,_Group>{};
    final rows = <List<String>>[];
    if (mode == 'Sales') {
      for (final doc in billed) {
        final d = doc.data();
        rows.add([_dayLabel(d['finalBillAt'] ?? d['createdAt']),_s(d['invoiceNumber'],doc.id),_shop(d),_money(_paise(d['totalAmount'])),_money(_paise(d['amountPaid'])),_money(_due(d))]);
      }
    } else if (mode == 'Brands' || mode == 'Products') {
      final names = <String,String>{};
      for (final doc in billed) {
        for (final i in _items(doc.data())) {
          final b = _s(i['brandName'],'Unknown brand');
          if (brand.isNotEmpty && b != brand) continue;
          final n = mode == 'Brands' ? b : _s(i['productName'],'Product');
          final key = mode == 'Brands' ? b : _s(i['productId'],n+'|'+b);
          final g = groups.putIfAbsent(key,() => _Group(n));
          names[key] = b;
          g.units += _units(i['quantity']); g.amount += _line(i);
        }
      }
      for (final e in groups.entries) {
        final g = e.value;
        rows.add([g.name,if(mode=='Products') names[e.key] ?? '',g.units.toString(),_money(g.amount)]);
      }
    } else if (mode == 'Retailers' || mode == 'Credit') {
      for (final doc in mode == 'Credit' ? finalBills : billed) {
        final d = doc.data();
        final g = groups.putIfAbsent(_s(d['retailerId'],doc.id),() => _Group(_shop(d)));
        g.count++; g.amount += _paise(d['totalAmount']); g.paid += _paise(d['amountPaid']); g.due += _due(d);
      }
      for (final g in groups.values) {
        if (mode == 'Credit' && g.due <= 0) continue;
        rows.add([g.name,g.count.toString(),_money(g.amount),_money(g.paid),_money(g.due)]);
      }
    } else if (mode == 'Payments') {
      final orders = {for(final doc in finalBills) doc.id: doc.data()};
      for (final doc in data.payments) {
        final d = doc.data();
        final o = orders[_s(d['orderId'])];
        if (d['status'] != 'Approved' || o == null || !_within(d['reviewedAt'] ?? d['createdAt'])) continue;
        rows.add([_dayLabel(d['reviewedAt'] ?? d['createdAt']),_s(o['invoiceNumber'],_s(d['orderId'])),_s(d['collectorName'],_s(d['receivedByName'],'Staff')),_money(_paise(d['amountReceived']))]);
      }
    } else if (mode == 'Stock') {
      final current = <String,int>{};
      for (final doc in data.stock) {
        final d = doc.data(); final key = _s(d['productId'],doc.id);
        groups.putIfAbsent(key,() => _Group(_s(d['productName'],key))); current[key] = _units(d['quantity']);
      }
      for (final doc in data.history) {
        final d = doc.data();
        if (!_within(d['createdAt'])) continue;
        final key = _s(d['productId'],doc.id);
        final g = groups.putIfAbsent(key,() => _Group(_s(d['productName'],key)));
        if (d['type']=='IN') g.input += _units(d['quantity']);
        if (d['type']=='OUT') g.output += _units(d['quantity']);
      }
      for (final e in groups.entries) {
        final g=e.value; rows.add([g.name,g.input.toString(),g.output.toString(),(current[e.key]??0).toString()]);
      }
    } else {
      for (final doc in data.orders) {
        final d = doc.data();
        if (d['status']=='Cancelled') continue;
        final booked = _within(d['createdAt']);
        final finalInRange = _final(d) && _within(d['finalBillAt'] ?? d['createdAt']);
        if (!booked && !finalInRange) continue;
        final n = _s(d['createdByName'],'Unknown staff');
        final g = groups.putIfAbsent(_s(d['createdBy'],n),() => _Group(n));
        if (booked) {g.count++;g.amount+=_paise(d['totalAmount']);}
        if (finalInRange) {g.units++;g.paid+=_paise(d['totalAmount']);}
      }
      for (final g in groups.values) rows.add([g.name,g.count.toString(),_money(g.amount),g.units.toString(),_money(g.paid)]);
    }
    return rows.where((r)=>r.join(' ').toLowerCase().contains(query)).toList()..sort((a,b)=>a.first.toLowerCase().compareTo(b.first.toLowerCase()));
  }
  String get _caption => mode == 'Credit' ? 'All-time outstanding as of latest refresh'
    : mode == 'Stock' ? 'Movements in selected period; current stock as of latest refresh'
    : mode == 'Payments' ? 'Approved payments for valid final bills; approval date (collection date if missing)'
    : mode == 'Sales' || mode == 'Retailers' ? 'Final bills by bill date (order date if missing); paid and due are current totals'
    : mode == 'Staff' ? 'Bookings by booking date; final bills by bill date, credited to booking staff'
    : 'Final-billed items by bill date; cancelled orders excluded';
  Widget _metric(String label,String value,Color color) => Expanded(child: Card(elevation: 2,child: Padding(
    padding: const EdgeInsets.all(12),child: Column(crossAxisAlignment: CrossAxisAlignment.start,children: [
      Text(label,style: const TextStyle(color:_navy,fontSize:12)), const SizedBox(height:4),
      FittedBox(fit:BoxFit.scaleDown,child:Text(value,style:TextStyle(color:color,fontSize:22,fontWeight:FontWeight.w900))),
    ]))));
  String _csvCell(String s) {
    if(RegExp(r'^[=+@\-\t\r]').hasMatch(s)) s="'"+s;
    return '"'+s.replaceAll('"','""')+'"';
  }
  String _pdfText(String s)=>s.replaceAll('₹','Rs. ').replaceAll(RegExp(r'[^\x20-\x7E]'),'?');
  Future<void> _export(List<List<String>> rows,bool pdf) async {
    if(exporting) return;
    setState(()=>exporting=true);
    final cols=_columns(), label=mode+' Report', caption=_caption;
    final period=mode=='Credit'?'All time':_day(range.start)+' - '+_day(range.end);
    try {
      if(pdf) {
        final doc=pw.Document();
        doc.addPage(pw.MultiPage(maxPages:300,build:(_)=>[
          pw.Text('UNIQUE AGENCY - '+label,style:pw.TextStyle(fontSize:20,fontWeight:pw.FontWeight.bold)),
          pw.Text(period),pw.Text(_pdfText(caption)),pw.SizedBox(height:12),
          pw.Text(cols.join(' | '),style:pw.TextStyle(fontWeight:pw.FontWeight.bold)),
          ...rows.map((r)=>pw.Padding(padding:const pw.EdgeInsets.symmetric(vertical:4),child:pw.Text(_pdfText(r.join(' | ')),style:const pw.TextStyle(fontSize:10)))),
        ]));
        final bytes=await doc.save();
        await Printing.layoutPdf(onLayout:(_) async=>bytes,name:'Unique Agency '+label);
      } else {
        final csv=[cols,...rows].map((r)=>r.map(_csvCell).join(',')).join('\r\n');
        final bytes=Uint8List.fromList(utf8.encode('\ufeff'+csv));
        await Share.shareXFiles([XFile.fromData(bytes,mimeType:'text/csv',name:mode+'_report.csv')],fileNameOverrides:[mode+'_report.csv'],text:label+' | '+period);
      }
    } catch(e) {
      if(mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Export failed: $e')));
    } finally {if(mounted)setState(()=>exporting=false);}
  }
  @override
  Widget build(BuildContext context)=>Scaffold(
    backgroundColor:const Color(0xFFF1F5FC),
    appBar:AppBar(title:const Text('Business Reports'),backgroundColor:_navy,foregroundColor:Colors.white,
      actions:[IconButton(tooltip:'Refresh reports',onPressed:exporting?null:()=>setState(()=>report=_load()),icon:const Icon(Icons.refresh))]),
    body:FutureBuilder<_ReportData>(future:report,builder:(context,snapshot){
      if(snapshot.connectionState==ConnectionState.waiting)return const Center(child:CircularProgressIndicator());
      if(snapshot.hasError||!snapshot.hasData)return Center(child:Padding(padding:const EdgeInsets.all(16),child:Column(mainAxisSize:MainAxisSize.min,children:[
        Text('Unable to load reports: '+_s(snapshot.error)),TextButton(onPressed:()=>setState(()=>report=_load()),child:const Text('RETRY')),
      ])));
      final data=snapshot.data!;
      final finalBills=data.orders.where((d)=>_final(d.data())).toList();
      final ids=finalBills.map((d)=>d.id).toSet();
      final periodBills=finalBills.where((d)=>_within(d.data()['finalBillAt']??d.data()['createdAt'])).toList();
      final sales=periodBills.fold<int>(0,(s,d)=>s+_paise(d.data()['totalAmount']));
      final due=finalBills.fold<int>(0,(s,d)=>s+_due(d.data()));
      final received=data.payments.where((d)=>d.data()['status']=='Approved'&&ids.contains(_s(d.data()['orderId']))&&_within(d.data()['reviewedAt']??d.data()['createdAt'])).fold<int>(0,(s,d)=>s+_paise(d.data()['amountReceived']));
      final pending=data.orders.where((d)=>d.data()['status']=='Pending'&&_within(d.data()['createdAt'])).length;
      final pendingPayments=data.payments.where((d)=>d.data()['status']=='Pending'&&_within(d.data()['createdAt'])).length;
      final rows=_rows(data),cols=_columns();
      final brands=<String>{};
      for(final doc in finalBills){for(final i in _items(doc.data())){brands.add(_s(i['brandName'],'Unknown brand'));}}
      final sorted=brands.toList()..sort();
      return ListView(padding:const EdgeInsets.all(12),children:[
        FilledButton.icon(onPressed:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>const PurchaseInvoicesScreen(reportOnly:true))),icon:const Icon(Icons.inventory_2),label:const Text('Purchase Report')),

        Row(children:[
          Expanded(child:OutlinedButton(onPressed:()=>_preset(0),child:const Text('Today'))),
          const SizedBox(width:5),Expanded(child:OutlinedButton(onPressed:()=>_preset(1),child:const Text('Month'))),
          const SizedBox(width:5),Expanded(child:OutlinedButton(onPressed:()=>_preset(2),child:const Text('Year'))),
        ]),
        OutlinedButton.icon(onPressed:_selectRange,icon:const Icon(Icons.date_range),label:Text(_day(range.start)+' - '+_day(range.end))),
        Row(children:[_metric('Final bill sales',_money(sales),Colors.blue.shade800),_metric('Approved collections',_money(received),Colors.green.shade800)]),
        Row(children:[_metric('All-time outstanding',_money(due),Colors.red.shade700),_metric('Final bills',periodBills.length.toString(),Colors.purple.shade700)]),
        Row(children:[_metric('Pending orders',pending.toString(),Colors.orange.shade800),_metric('Pending payments',pendingPayments.toString(),Colors.orange.shade800)]),
        const SizedBox(height:12),
        GridView.count(crossAxisCount:MediaQuery.sizeOf(context).width<450?2:4,crossAxisSpacing:10,mainAxisSpacing:10,childAspectRatio:2.1,shrinkWrap:true,physics:const NeverScrollableScrollPhysics(),
          children:List.generate(modes.length,(i)=>Material(color:mode==modes[i]?_navy:Colors.white,elevation:3,borderRadius:BorderRadius.circular(15),
            child:InkWell(borderRadius:BorderRadius.circular(15),onTap:()=>setState((){mode=modes[i];brand='';search.clear();query='';}),
              child:Row(mainAxisAlignment:MainAxisAlignment.center,children:[Icon(icons[i],color:mode==modes[i]?_gold:_navy),const SizedBox(width:8),
                Flexible(child:Text(modes[i],style:TextStyle(color:mode==modes[i]?Colors.white:_navy,fontWeight:FontWeight.bold)))]))))),
        const SizedBox(height:16),Text(mode+' Report',style:const TextStyle(color:_navy,fontSize:22,fontWeight:FontWeight.w900)),
        Text(_caption,style:const TextStyle(fontSize:12,color:Colors.blueGrey)),const SizedBox(height:8),
        if(mode=='Brands'||mode=='Products')DropdownButtonFormField<String>(
          value:brand.isEmpty||brands.contains(brand)?brand:'',isExpanded:true,decoration:const InputDecoration(labelText:'Brand',border:OutlineInputBorder()),
          items:[const DropdownMenuItem(value:'',child:Text('All Brands')),...sorted.map((b)=>DropdownMenuItem(value:b,child:Text(b,overflow:TextOverflow.ellipsis)))],
          onChanged:(v)=>setState(()=>brand=v??'')),
        const SizedBox(height:8),TextField(controller:search,onChanged:(v)=>setState(()=>query=v.trim().toLowerCase()),decoration:const InputDecoration(prefixIcon:Icon(Icons.search),labelText:'Search report',border:OutlineInputBorder())),
        const SizedBox(height:8),Row(children:[
          Expanded(child:OutlinedButton.icon(onPressed:exporting||rows.isEmpty?null:()=>_export(rows,true),icon:const Icon(Icons.picture_as_pdf),label:const Text('PDF / Print'))),
          const SizedBox(width:8),Expanded(child:OutlinedButton.icon(onPressed:exporting||rows.isEmpty?null:()=>_export(rows,false),icon:const Icon(Icons.share),label:const Text('CSV / Share'))),
        ]),
        Text(rows.length.toString()+' records',style:const TextStyle(fontWeight:FontWeight.bold)),
        if(rows.isEmpty)const Padding(padding:EdgeInsets.all(22),child:Center(child:Text('No matching records'))),
        ...rows.map((r)=>Card(child:Padding(padding:const EdgeInsets.all(12),child:Column(crossAxisAlignment:CrossAxisAlignment.start,
          children:List.generate(cols.length,(i)=>Padding(padding:const EdgeInsets.symmetric(vertical:3),child:Row(children:[
            Expanded(child:Text(cols[i],style:const TextStyle(color:Colors.blueGrey))),
            Expanded(child:Text(r[i],textAlign:TextAlign.end,style:const TextStyle(color:_navy,fontWeight:FontWeight.w700))),
          ]))))))),
      ]);
    }),
  );
}

