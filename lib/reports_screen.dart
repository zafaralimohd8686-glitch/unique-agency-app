import 'dart:convert';
import 'package:url_launcher/url_launcher.dart';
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
  int count = 0, amount = 0, paid = 0, due = 0, units = 0, input = 0, output = 0, stock = 0, stockValue = 0, unknownPrice = 0;
  _Group(this.name);
}
class _ReportData {
  final List<QueryDocumentSnapshot<_Data>> orders, payments, stock, history, products, brands, retailers, staff, attendance, gps;
  final String? gpsError;
  const _ReportData(this.orders, this.payments, this.stock, this.history, this.products, this.brands, this.retailers, this.staff, this.attendance, this.gps, this.gpsError);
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
    final requestedMode = mode, requestedRange = range;
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) throw Exception('Please login again');
    const server = GetOptions(source: Source.server);
    final account = await db.collection('users').doc(uid).get(server);
    if (account.data()?['role'] != 'admin' || account.data()?['active'] != true) throw Exception('Admin access required');
    final r = await Future.wait([
      db.collection('orders').get(server), db.collection('payments').get(server),
      db.collection('stock').get(server), db.collection('stock_history').get(server),
      db.collection('products').get(server), db.collection('brands').get(server), db.collection('retailers').get(server),
    ]);
    List<QueryDocumentSnapshot<_Data>> staff = [], attendance = [], gps = [];
    String? gpsError;
    if (requestedMode == 'Staff') {
      final from = DateTime(requestedRange.start.year,requestedRange.start.month,requestedRange.start.day);
      final until = DateTime(requestedRange.end.year,requestedRange.end.month,requestedRange.end.day+1);
      final people = await db.collection('users').get(server);
      staff = people.docs.where((d) => ['receptionist','salesman','delivery_boy','sales_officer'].contains(_s(d.data()['role']).toLowerCase())).toList();
      final shifts = await db.collection('attendance').where('checkInAt',isGreaterThanOrEqualTo:Timestamp.fromDate(from)).where('checkInAt',isLessThan:Timestamp.fromDate(until)).get(server);
      attendance = shifts.docs;
      try {
        // Read only GPS records belonging to selected attendance sessions.
        for (final shift in attendance) {
          final points = await db.collection('staff_gps_history').where('attendanceId',isEqualTo:shift.id).get(server);
          gps.addAll(points.docs);
        }
      } catch (e) { gpsError = 'Some GPS data could not be loaded. Refresh to retry.'; }
    }
    if (FirebaseAuth.instance.currentUser?.uid != uid) throw Exception('Login session changed');
    return _ReportData(r[0].docs,r[1].docs,r[2].docs,r[3].docs,r[4].docs,r[5].docs,r[6].docs,staff,attendance,gps,gpsError);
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
    setState(() {
      range = DateTimeRange(start: t == 0 ? end : t == 1 ? DateTime(d.year,d.month,d.day-d.weekday+1) : t == 2 ? DateTime(d.year,d.month) : DateTime(d.year,d.month-2),end: end);
      if (mode == 'Staff') report = _load();
    });
  }
  Future<void> _selectRange() async {
    final now = DateTime.now();
    final r = await showDateRangePicker(context: context,firstDate: DateTime(2000),lastDate: DateTime(now.year+1),initialDateRange: range);
    if (r != null && mounted) setState(() {range = r; if (mode == 'Staff') report = _load();});
  }
  List<_Data> _items(_Data d) {
    final x = d['items'];
    return x is List ? x.whereType<Map>().map((i) => Map<String,dynamic>.from(i)).toList() : [];
  }
  int _line(_Data i) => i['lineTotal'] != null ? _paise(i['lineTotal']) : _units(i['quantity']) * _paise(i['unitPrice']);
  List<String> _columns() {
    switch (mode) {
      case 'Sales': return ['Date','Invoice','Shop','Billed','Paid to date','Due now'];
      case 'Brands': return ['Brand','Units sold','Sales','Units in stock now','Stock selling value'];
      case 'Products': return ['Product','Brand','Units sold','Sales','Units in stock now','Stock selling value'];
      case 'Retailers': return ['Shop','Mobile','Last order','4-day activity','Bills in period','Billed','Due now'];
      case 'Payments': return ['Collection date','Invoice','Shop','Collector','Mode','Status','Amount','Approval date'];
      case 'Credit': return ['Shop','Mobile','Bill date','Invoice','Billed','Received to date','Due now'];
      case 'Stock': return ['Product','Brand','Stock IN','Stock OUT','Current stock','Stock selling value'];
      default: return ['Staff','Date','Check-in','Check-out','Hours worked','Recorded travel'];
    }
  }
  String _time(dynamic value) {
    final d = _date(value);
    return d == null ? 'Not recorded' : _day(d)+' '+d.hour.toString().padLeft(2,'0')+':'+d.minute.toString().padLeft(2,'0');
  }
  String _mobile(_Data d) => _s(d['mobile'] ?? d['phone'] ?? d['mobileNumber'] ?? d['retailerMobile']);
  String _retailerKey(_Data d, String fallback) => _s(d['retailerId'],fallback);
  String _brand(_Data d, Map<String,String> names) => _s(names[_s(d['brandId'] ?? d['brandID'])],_s(d['brandName'] ?? d['brand'],'Unknown brand'));
  String _priceValue(_Group g) => g.unknownPrice > 0 ? _money(g.stockValue)+' + unpriced stock' : _money(g.stockValue);
  Map<String,double> _distances(_ReportData data) {
    final shifts = {for(final doc in data.attendance) doc.id:doc.data()};
    final result = <String,double>{};
    for(final doc in data.gps) {
      final point = doc.data(), id = _s(doc.data()['attendanceId']);
      final shift = shifts[id];
      final time = _date(point['recordedAt']), lat = point['latitude'], lng = point['longitude'], distance = point['distanceMeters'];
      if(shift == null || point['staffId'] != shift['staffId'] || time == null ||
          lat is! num || lng is! num || !lat.isFinite || !lng.isFinite || lat.abs()>85 || lng.abs()>180 ||
          distance is! num || !distance.isFinite || distance<0) continue;
      final checkIn = _date(shift['checkInAt']), checkOut = _date(shift['checkOutAt']);
      if(checkIn == null || time.isBefore(checkIn) || (checkOut != null && time.isAfter(checkOut))) continue;
      if(!result.containsKey(id) || distance > result[id]!) result[id] = distance.toDouble();
    }
    return result;
  }
  List<List<String>> _staffSummary(_ReportData data) {
    final distances = _distances(data);
    final staff = <String,String>{for(final d in data.staff) d.id:_s(d.data()['name'],'Staff')};
    final days = <String,Set<String>>{}, mins = <String,int>{}, km = <String,double>{}, missing = <String,int>{}, open = <String,int>{};
    for(final doc in data.attendance) {
      final d=doc.data(), id=_s(doc.data()['staffId'],doc.id);
      staff.putIfAbsent(id,()=>_s(d['staffName'],'Unknown staff'));
      final i=_date(d['checkInAt']), o=_date(d['checkOutAt']);
      if(i==null) continue;
      days.putIfAbsent(id,()=> <String>{}).add(_day(i));
      if(o!=null && !o.isBefore(i)) { mins[id]=(mins[id]??0)+o.difference(i).inMinutes; } else {open[id]=(open[id]??0)+1;}
      if(distances.containsKey(doc.id)) {km[id]=(km[id]??0)+distances[doc.id]!/1000;} else {missing[id]=(missing[id]??0)+1;}
    }
    final result=<List<String>>[];
    for(final e in staff.entries) {
      final id=e.key, m=mins[id]??0;
      result.add([e.value,(days[id]?.length??0).toString(),(m/60).toStringAsFixed(1)+' h',(open[id]??0).toString(),km.containsKey(id)?km[id]!.toStringAsFixed(2)+' km':'Not recorded',(missing[id]??0).toString()]);
    }
    return result.where((r)=>r.first.toLowerCase().contains(query)).toList()..sort((a,b)=>a.first.compareTo(b.first));
  }
  List<List<String>> _rows(_ReportData data) {
    final finalBills = data.orders.where((d) => _final(d.data())).toList();
    final billed = finalBills.where((d) => _within(d.data()['finalBillAt'] ?? d.data()['createdAt'])).toList();
    final groups = <String,_Group>{};
    final rows = <List<String>>[];
    final brandNames = {for(final d in data.brands) d.id:_s(d.data()['name'],'Unknown brand')};
    final masters = {for(final d in data.products) d.id:d.data()};
    final current = {for(final d in data.stock) _s(d.data()['productId'],d.id):d.data()};
    if (mode == 'Sales') {
      for (final doc in billed) {
        final d = doc.data();
        rows.add([_dayLabel(d['finalBillAt'] ?? d['createdAt']),_s(d['invoiceNumber'],doc.id),_shop(d),_money(_paise(d['totalAmount'])),_money(_paise(d['amountPaid'])),_money(_due(d))]);
      }
    } else if (mode == 'Brands' || mode == 'Products' || mode == 'Stock') {
      final names = <String,String>{};
      if(mode=='Brands') {
        for(final b in brandNames.values) { if(brand.isEmpty||brand==b) groups.putIfAbsent(b,()=>_Group(b)); }
      }
      _Group? group(String id,_Data item) {
        final p=masters[id]??item;
        final b=_brand(p,brandNames);
        if(brand.isNotEmpty && b!=brand) return null;
        final n=_s(p['name']??p['productName'],_s(item['productName'],id));
        final key=mode=='Brands'?b:id;
        names[key]=b;
        return groups.putIfAbsent(key,()=>_Group(mode=='Brands'?b:n));
      }
      // Include unsold products and brands, not only products in invoices.
      for(final id in {...masters.keys,...current.keys}) {
        final p=masters[id]??current[id]!;
        final g=group(id,p);
        if(g==null) continue;
        final qty=_units(current[id]?['quantity']);
        g.stock+=qty;
        final raw=p['sellingPrice']??p['wholesalePrice']??p['distributorPrice'];
        final price=raw is num ? raw.toDouble() : double.tryParse(_s(raw));
        if(price==null || !price.isFinite || price<0) { if(qty!=0) g.unknownPrice++; }
        else {g.stockValue+=qty*_paise(price);}
      }
      if(mode!='Stock') {
        for(final doc in billed) {
          for(final i in _items(doc.data())) {
            final id=_s(i['productId'],_s(i['productName'])+'|'+_s(i['brandName']));
            final g=group(id,i);
            if(g==null) continue;
            g.units+=_units(i['quantity']); g.amount+=_line(i);
          }
        }
      } else {
        for(final doc in data.history) {
          final d=doc.data();
          if(!_within(d['createdAt'])) continue;
          final g=group(_s(d['productId'],doc.id),d);
          if(g==null) continue;
          if(d['type']=='IN') g.input+=_units(d['quantity']);
          if(d['type']=='OUT') g.output+=_units(d['quantity']);
        }
      }
      for(final e in groups.entries) {
        final g=e.value;
        rows.add([g.name,if(mode!='Brands') names[e.key]??'Unknown brand',if(mode=='Stock') ...[g.input.toString(),g.output.toString()] else ...[g.units.toString(),_money(g.amount)],g.stock.toString(),_priceValue(g)]);
      }
    } else if (mode == 'Retailers') {
      final last=<String,DateTime>{};
      final now=DateTime.now(), cutoff=DateTime(now.year,now.month,now.day-3);
      for(final doc in data.orders) {
        final d=doc.data();
        if(_s(d['status']).toLowerCase()=='cancelled') continue;
        final id=_s(d['retailerId']), date=_date(d['createdAt']);
        if(id.isEmpty || date==null) continue;
        if(last[id]==null||date.isAfter(last[id]!)) last[id]=date;
      }
      for(final doc in billed) {
        final d=doc.data(), id=_retailerKey(doc.data(),doc.id);
        final g=groups.putIfAbsent(id,()=>_Group(_shop(d)));
        g.count++;g.amount+=_paise(d['totalAmount']);g.due+=_due(d);
      }
      for(final doc in data.retailers) {
        final d=doc.data(), date=last[doc.id], g=groups[doc.id];
        final active=date!=null&&!date.isBefore(cutoff)&&date.isBefore(DateTime(now.year,now.month,now.day+1));
        rows.add([_s(d['shopName']??d['businessName'],_s(d['name']??d['retailerName'],'Retailer')),_mobile(d),date==null?'No order recorded':_day(date),active?'Active':'Inactive',(g?.count??0).toString(),_money(g?.amount??0),_money(g?.due??0)]);
      }
    } else if (mode == 'Credit') {
      for(final doc in billed) {
        final d=doc.data();
        if(_due(d)<=0) continue;
        rows.add([_shop(d),_mobile(d),_dayLabel(d['finalBillAt']??d['createdAt']),_s(d['invoiceNumber'],doc.id),_money(_paise(d['totalAmount'])),_money(_paise(d['amountPaid'])),_money(_due(d))]);
      }
    } else if (mode == 'Payments') {
      final orders={for(final doc in data.orders) doc.id:doc.data()};
      for(final doc in data.payments) {
        final d=doc.data(), o=orders[_s(doc.data()['orderId'])];
        if(!_within(d['createdAt'])) continue;
        rows.add([_dayLabel(d['createdAt']),_s(o?['invoiceNumber'],_s(d['orderId'],'Not linked')),_s(o?['shopName'],_s(d['retailerName'],_s(o?['retailerName'],'Unknown'))),_s(d['collectorName'],_s(d['receivedByName'],'Staff')),_s(d['paymentMode'],'Not recorded'),_s(d['status'],'Legacy record'),_money(_paise(d['amountReceived'])),_dayLabel(d['reviewedAt'])]);
      }
    } else {
      final distances=_distances(data);
      for(final doc in data.attendance) {
        final d=doc.data(), i=_date(doc.data()['checkInAt']), o=_date(doc.data()['checkOutAt']);
        if(i==null) continue;
        rows.add([_s(d['staffName'],'Unknown staff'),_day(i),_time(d['checkInAt']),_time(d['checkOutAt']),o!=null&&!o.isBefore(i)?(o.difference(i).inMinutes/60).toStringAsFixed(2)+' h':'Open / missing',distances.containsKey(doc.id)?(distances[doc.id]!/1000).toStringAsFixed(2)+' km':'Not recorded']);
      }
    }
    return rows.where((r)=>r.join(' ').toLowerCase().contains(query)).toList()..sort((a,b)=>a.first.toLowerCase().compareTo(b.first.toLowerCase()));
  }
  String get _caption => mode == 'Credit' ? 'Unpaid final invoices in selected period. Due is the current balance, not historical credit at bill issue.'
    : mode == 'Stock' ? 'Movements in selected period; stock and selling value as of latest refresh.'
    : mode == 'Payments' ? 'All collection records by collection date; pending and rejected are not approved collections.'
    : mode == 'Retailers' ? 'Active = non-cancelled order in last 4 calendar days. Billing columns follow selected period; reminder opens WhatsApp.'
    : mode == 'Sales' ? 'Final bills by bill date (order date if missing); paid and due are current totals.'
    : mode == 'Staff' ? 'Attendance sessions by check-in date; travel is recorded GPS distance only. Missing or expired records are not zero.'
    : 'Final-billed items by bill date; current stock value at saved selling price, not purchase cost.';
  Future<void> _remind(List<String> row) async {
    try {
      var phone=row[1].replaceAll(RegExp(r'[^0-9]'),'');
      if(phone.length==10) phone='91'+phone;
      if(phone.length==11&&phone.startsWith('0')) phone='91'+phone.substring(1);
      if(!RegExp(r'^[1-9][0-9]{10,14}$').hasMatch(phone)) throw Exception('Please update retailer mobile number.');
      final message='Hello '+row[0]+', this is Unique Agency. Please place your next order when convenient. Thank you!';
      final link=Uri.https('wa.me','/'+phone,{'text':message});
      if(!await launchUrl(link,mode:LaunchMode.externalApplication)) throw Exception('WhatsApp could not be opened.');
    } catch(e) {if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(e.toString())));}
  }
  List<List<String>> _creditSummary(_ReportData data) {
    final groups=<String,_Group>{}, phones=<String,String>{};
    for(final doc in data.orders) {
      final d=doc.data(), due=_due(doc.data());
      if(!_final(d)||due<=0) continue;
      final id=_retailerKey(d,doc.id);
      final g=groups.putIfAbsent(id,()=>_Group(_shop(d)));
      g.count++;g.due+=due;phones[id]=_mobile(d);
    }
    return groups.entries.map((e)=>[e.value.name,phones[e.key]??'',e.value.count.toString(),_money(e.value.due)]).where((r)=>r.join(' ').toLowerCase().contains(query)).toList()..sort((a,b)=>a.first.compareTo(b.first));
  }
  int _salesSince(_ReportData data, DateTime start, DateTime end) {
    return data.orders.where((doc){
      final d=doc.data(), time=_date(doc.data()['finalBillAt']??doc.data()['createdAt']);
      return _final(d)&&time!=null&&!time.isBefore(start)&&time.isBefore(end);
    }).fold<int>(0,(sum,doc)=>sum+_paise(doc.data()['totalAmount']));
  }
  Widget _record(List<String> labels,List<String> row,{Widget? action}) => Card(child:Padding(padding:const EdgeInsets.all(12),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
    ...List.generate(labels.length,(i)=>Padding(padding:const EdgeInsets.symmetric(vertical:3),child:Row(children:[Expanded(child:Text(labels[i],style:const TextStyle(color:Colors.blueGrey))),Expanded(child:Text(row[i],textAlign:TextAlign.end,style:const TextStyle(color:_navy,fontWeight:FontWeight.w700)))]))),
    if(action!=null) action,
  ])));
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
    final period=_day(range.start)+' - '+_day(range.end);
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
      final brandNames={for(final doc in data.brands) doc.id:_s(doc.data()['name'],'Unknown brand')};
      final brands=<String>{...brandNames.values};
      for(final doc in data.products){brands.add(_brand(doc.data(),brandNames));}
      for(final doc in finalBills){for(final i in _items(doc.data())){brands.add(_brand(i,brandNames));}}
      final now=DateTime.now(), tomorrow=DateTime(now.year,now.month,now.day+1);
      final today=DateTime(now.year,now.month,now.day), week=DateTime(now.year,now.month,now.day-now.weekday+1), month=DateTime(now.year,now.month);
      final activeIds=data.orders.where((doc){
        final d=doc.data(), date=_date(doc.data()['createdAt']);
        return _s(d['status']).toLowerCase()!='cancelled'&&date!=null&&!date.isBefore(DateTime(now.year,now.month,now.day-3))&&date.isBefore(tomorrow);
      }).map((doc)=>_s(doc.data()['retailerId'])).toSet();
      final activeRetailers=data.retailers.where((doc)=>activeIds.contains(doc.id)).length;
      final rangeDue=periodBills.fold<int>(0,(s,d)=>s+_due(d.data()));
      final collected=data.payments.where((d)=>_within(d.data()['createdAt'])&&d.data()['status']=='Approved'&&ids.contains(_s(d.data()['orderId']))).fold<int>(0,(s,d)=>s+_paise(d.data()['amountReceived']));
      final awaiting=data.payments.where((d)=>_within(d.data()['createdAt'])&&d.data()['status']=='Pending').fold<int>(0,(s,d)=>s+_paise(d.data()['amountReceived']));
      final sorted=brands.toList()..sort();
      return ListView(padding:const EdgeInsets.all(12),children:[
        FilledButton.icon(onPressed:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>const PurchaseInvoicesScreen(reportOnly:true))),icon:const Icon(Icons.inventory_2),label:const Text('Purchase Report')),

        Wrap(spacing:8,runSpacing:4,children:[
          OutlinedButton(onPressed:()=>_preset(0),child:const Text('Today')),
          OutlinedButton(onPressed:()=>_preset(1),child:const Text('This week')),
          OutlinedButton(onPressed:()=>_preset(2),child:const Text('This month')),
          OutlinedButton(onPressed:()=>_preset(3),child:const Text('3 months')),
        ]),
        OutlinedButton.icon(onPressed:_selectRange,icon:const Icon(Icons.date_range),label:Text(_day(range.start)+' - '+_day(range.end))),
        if(mode=='Sales') ...[
          Row(children:[_metric('Today sales',_money(_salesSince(data,today,tomorrow)),Colors.blue.shade800),_metric('This week sales',_money(_salesSince(data,week,tomorrow)),Colors.blue.shade800)]),
          Row(children:[_metric('This month sales',_money(_salesSince(data,month,tomorrow)),Colors.blue.shade800),_metric('Selected period sales',_money(sales),Colors.blue.shade800)]),
        ],
        if(mode=='Retailers') Row(children:[_metric('Active (4 days)',activeRetailers.toString(),Colors.green.shade800),_metric('Inactive (4 days)',(data.retailers.length-activeRetailers).toString(),Colors.red.shade700)]),
        if(mode=='Payments') Row(children:[_metric('Approved by collection date',_money(collected),Colors.green.shade800),_metric('Pending collections',_money(awaiting),Colors.orange.shade800)]),
        if(mode=='Credit') Row(children:[_metric('Selected bills due now',_money(rangeDue),Colors.red.shade700),_metric('All-time outstanding',_money(due),Colors.red.shade700)]),
        if(mode=='Sales') ...[
          Row(children:[_metric('Approved (approval date)',_money(received),Colors.green.shade800),_metric('Final bills',periodBills.length.toString(),Colors.purple.shade700)]),
          Row(children:[_metric('Pending orders',pending.toString(),Colors.orange.shade800),_metric('Pending payments',pendingPayments.toString(),Colors.orange.shade800)]),
        ],
        const SizedBox(height:12),
        GridView.count(crossAxisCount:MediaQuery.sizeOf(context).width<450?2:4,crossAxisSpacing:10,mainAxisSpacing:10,childAspectRatio:2.1,shrinkWrap:true,physics:const NeverScrollableScrollPhysics(),
          children:List.generate(modes.length,(i)=>Material(color:mode==modes[i]?_navy:Colors.white,elevation:3,borderRadius:BorderRadius.circular(15),
            child:InkWell(borderRadius:BorderRadius.circular(15),onTap:()=>setState((){mode=modes[i];brand='';search.clear();query='';if(mode=='Staff'){final now=DateTime.now();final today=DateTime(now.year,now.month,now.day);range=DateTimeRange(start:today,end:today);report=_load();}}),
              child:Row(mainAxisAlignment:MainAxisAlignment.center,children:[Icon(icons[i],color:mode==modes[i]?_gold:_navy),const SizedBox(width:8),
                Flexible(child:Text(modes[i],style:TextStyle(color:mode==modes[i]?Colors.white:_navy,fontWeight:FontWeight.bold)))]))))),
        const SizedBox(height:16),Text(mode+' Report',style:const TextStyle(color:_navy,fontSize:22,fontWeight:FontWeight.w900)),
        Text(_caption,style:const TextStyle(fontSize:12,color:Colors.blueGrey)),const SizedBox(height:8),
        if(mode=='Brands'||mode=='Products'||mode=='Stock')DropdownButtonFormField<String>(
          value:brand.isEmpty||brands.contains(brand)?brand:'',isExpanded:true,decoration:const InputDecoration(labelText:'Brand',border:OutlineInputBorder()),
          items:[const DropdownMenuItem(value:'',child:Text('All Brands')),...sorted.map((b)=>DropdownMenuItem(value:b,child:Text(b,overflow:TextOverflow.ellipsis)))],
          onChanged:(v)=>setState(()=>brand=v??'')),
        const SizedBox(height:8),TextField(controller:search,onChanged:(v)=>setState(()=>query=v.trim().toLowerCase()),decoration:const InputDecoration(prefixIcon:Icon(Icons.search),labelText:'Search report',border:OutlineInputBorder())),
        const SizedBox(height:8),Row(children:[
          Expanded(child:OutlinedButton.icon(onPressed:exporting||rows.isEmpty?null:()=>_export(rows,true),icon:const Icon(Icons.picture_as_pdf),label:const Text('PDF / Print'))),
          const SizedBox(width:8),Expanded(child:OutlinedButton.icon(onPressed:exporting||rows.isEmpty?null:()=>_export(rows,false),icon:const Icon(Icons.share),label:const Text('CSV / Share'))),
        ]),
        if(mode=='Credit') ...[
          const Text('Retailer outstanding totals (all dates)',style:TextStyle(fontWeight:FontWeight.bold)),
          ..._creditSummary(data).map((r)=>_record(['Shop','Mobile','Unpaid invoices','Outstanding'],r)),
          const Text('Unpaid bill details in selected period',style:TextStyle(fontWeight:FontWeight.bold)),
        ],
        if(mode=='Staff') ...[
          const Text('Long GPS ranges may require more cloud reads. Use Today or This week for routine checking.',style:TextStyle(fontSize:12,color:Colors.blueGrey)),
          if(data.gpsError!=null) Text(data.gpsError!,style:const TextStyle(color:Colors.red)),
          const Text('Staff totals for selected period',style:TextStyle(fontWeight:FontWeight.bold)),
          ..._staffSummary(data).map((r)=>_record(['Staff','Attendance days','Completed shift hours','Open / incomplete shifts','Recorded travel','Shifts without GPS'],r)),
          const Text('Daily attendance details',style:TextStyle(fontWeight:FontWeight.bold)),
        ],
        Text(rows.length.toString()+' records',style:const TextStyle(fontWeight:FontWeight.bold)),
        if(rows.isEmpty)const Padding(padding:EdgeInsets.all(22),child:Center(child:Text('No matching records'))),
        ...rows.map((r)=>_record(cols,r,action:mode=='Retailers'&&r[3]=='Inactive'?OutlinedButton.icon(onPressed:()=>_remind(r),icon:const Icon(Icons.send),label:const Text('Send order reminder via WhatsApp')):null)),
      ]);
    }),
  );
}

