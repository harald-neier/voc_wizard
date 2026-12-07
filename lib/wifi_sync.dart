import 'languages.dart';
import 'dart:convert';
import 'dart:async';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'children.dart';
import 'dart:io';
import 'dart:math';
import 'package:cryptography/cryptography.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:sqflite/sqflite.dart';
import 'data_transfer.dart';

final _cipher=AesGcm.with256bits();
String _randomKey()=>base64UrlEncode(List.generate(32,(_)=>Random.secure().nextInt(256)));
Future<String> seal(String key,Object payload,String purpose) async {
 final box=await _cipher.encrypt(utf8.encode(jsonEncode(payload)),secretKey:SecretKey(base64Url.decode(key)),aad:utf8.encode(purpose));
 return base64UrlEncode(box.concatenation());
}
Future<dynamic> unseal(String key,String payload,String purpose) async {
 final box=SecretBox.fromConcatenation(base64Url.decode(payload),nonceLength:12,macLength:16);
 return jsonDecode(utf8.decode(await _cipher.decrypt(box,secretKey:SecretKey(base64Url.decode(key)),aad:utf8.encode(purpose))));
}
const _storage=FlutterSecureStorage();
const _port=42037;
String _slot(String child,bool parent)=>'vw110_${parent?'parent':'child'}_$child';
Future<String?> savedPair(String child,bool parent)=>_storage.read(key:_slot(child,parent));
Future<void> savePair(String child,bool parent,String? value) async {if(value==null){await _storage.delete(key:_slot(child,parent));}else{await _storage.write(key:_slot(child,parent),value:value);}}
class PairScanner extends StatelessWidget {
 const PairScanner({super.key});
 @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('QR-Code scannen')),body:MobileScanner(onDetect:(capture){final value=capture.barcodes.firstOrNull?.rawValue;if(value!=null&&value.contains('|')&&context.mounted&&ModalRoute.of(context)?.isCurrent==true)Navigator.pop(context,value);}));
}
class WifiSync extends StatefulWidget {
 final Database db;final String profile;final bool parentOnly,childOnly,switchParent; final ValueChanged<String>? onRegistered;
 const WifiSync({super.key,required this.db,required this.profile,this.parentOnly=false,this.childOnly=false,this.switchParent=false,this.onRegistered}):assert(!(parentOnly&&childOnly));
 @override State<WifiSync> createState()=>_WifiSyncState();
}
class _WifiSyncState extends State<WifiSync>{
 HttpServer? server;String? key;String address='';String status='';bool busy=false;
 final code=TextEditingController();final name=TextEditingController();final seen=<String,String>{};
 @override void initState(){super.initState();unawaited(load());}
 Future<void> load() async {try{final saved=await savedPair(widget.profile,false);if(!mounted)return;if(widget.switchParent)return;if(saved!=null)setState(()=>code.text=saved);if(widget.parentOnly){await start();}else if(widget.profile.isNotEmpty&&saved!=null){await sync();}}catch(e){report("Kopplung konnte nicht geladen werden: $e");}}
 @override void dispose(){code.dispose();name.dispose();super.dispose();}
 void report(String s){if(mounted)setState(()=>status=s);}
 Future<void> start() async {
 if(busy)return;setState(()=>busy=true);
 try{await parentServer.start(widget.db);if(mounted)setState((){server=parentServer.server;key=parentServer.key;address=parentServer.address;status=parentServer.status;});}catch(e){report('Start fehlgeschlagen: $e');}finally{if(mounted)setState(()=>busy=false);}
 }
 Future<void> sync() async {
 if(busy)return;setState(()=>busy=true);
 try{final old=await savedPair(widget.profile,false);
 final explicit=widget.profile.isNotEmpty&&(widget.switchParent||old==null||old.split('|').last!=code.text.trim().split('|').last);
 if(explicit){if(!mounted)return;final yes=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(title:const Text('Parent verbinden?'),content:const Text('Der Lernstoff des neuen Parents ersetzt den bisherigen. Fortschritt zu nicht vorhandenen Vokabeln geht verloren.'),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('Abbrechen')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('Verbinden'))]));if(yes!=true)return;}
 final id=await synchronize(widget.db,widget.profile,code.text,explicit?await childName(widget.db,widget.profile):name.text,report,registerExisting:explicit);if(mounted){code.text=await savedPair(id,false)??code.text;if(mounted)widget.onRegistered?.call(id);}}
 catch(e){report('Synchronisierung fehlgeschlagen. Eltern-App öffnen und WLAN prüfen. $e');}finally{if(mounted)setState(()=>busy=false);}
 }
 @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:Text(widget.onRegistered!=null?'Willkommen bei Voc Wizard':'WLAN-Synchronisierung')),body:SafeArea(child:ListView(padding:const EdgeInsets.all(20),children:[const Text('Beide Geräte müssen im selben privaten WLAN sein. Die Eltern-App geöffnet lassen.'),const SizedBox(height:16),if(widget.parentOnly)...[
 FilledButton(onPressed:busy||server!=null?null:start,child:const Text('Server starten')),
 if(server!=null)...[Center(child:QrImageView(data:'$address|$key',size:220,backgroundColor:Colors.white)),SelectableText('$address|$key'),OutlinedButton(onPressed:()=>Clipboard.setData(ClipboardData(text:'$address|$key')),child:const Text('Kopplungscode kopieren')),OutlinedButton(onPressed:() async {await parentServer.stop();if(mounted)setState((){server=null;key=null;status='Server beendet';});},child:const Text('Server beenden'))],
 ]else ...[
 if(widget.onRegistered!=null)TextField(controller:name,enabled:!busy,maxLength:80,decoration:const InputDecoration(labelText:'Dein Name')),
 if(Platform.isAndroid || Platform.isIOS || Platform.isMacOS) OutlinedButton.icon(onPressed:busy?null:() async {final value=await Navigator.push<String>(context,MaterialPageRoute(builder:(_)=>const PairScanner()));if(value!=null&&mounted)setState(()=>code.text=value);},icon:const Icon(Icons.qr_code_scanner),label:const Text('QR-Code scannen')),
 TextField(controller:code,enabled:!busy,decoration:const InputDecoration(labelText:'Kopplungscode vom Elterngerät')),
 FilledButton(onPressed:busy?null:sync,child:Text(widget.onRegistered!=null?'Registrieren und synchronisieren':'Synchronisieren'))],if(busy)const LinearProgressIndicator(),const SizedBox(height:16),Text(status)])));
}

Future<void> createSyncState(Database db) async {
 await db.execute('CREATE TABLE IF NOT EXISTS sync_confirmed(profile TEXT NOT NULL, entry TEXT NOT NULL, snapshot TEXT NOT NULL, PRIMARY KEY(profile,entry))');
}
String progressEntry(Map item)=>jsonEncode([item['identity'],item['row']['direction'],item['row']['mode']]);
String progressSnapshot(Map item)=>jsonEncode([for(final f in ['streak','due','attempts','correct','last_rating']) item['row'][f]]);
Future<List<Map<String,Object?>>> progressSnapshotRows(Database db,String profile)=>db.transaction((t) async {
 final words={for(final w in await t.query('words'))w['id']:identity(w)};
 return [for(final r in await t.query('progress',where:'profile=?',whereArgs:[profile]))if(words.containsKey(r['word'])){'identity':words[r['word']],'row':r}];
});
Future<int> pendingProgress(Database db,String profile) async {
 final rows=await progressSnapshotRows(db,profile);
 final confirmed={for(final r in await db.query('sync_confirmed',where:'profile=?',whereArgs:[profile]))r['entry']:r['snapshot']};
 return rows.where((r)=>confirmed[progressEntry(r)]!=progressSnapshot(r)).length;
}
Future<String> lastSyncLabel(String profile,{bool parent=false}) async {
 final raw=await _storage.read(key:parent?'vw110_last_$profile':'vw110_child_last_$profile');
 final d=DateTime.tryParse(raw??'')?.toLocal();
 if(d==null)return 'Noch keine bestätigte Synchronisierung';
 String two(int n)=>n.toString().padLeft(2,'0');
 return 'Letzte Synchronisierung: ${two(d.day)}.${two(d.month)}.${d.year}, ${two(d.hour)}:${two(d.minute)}';
}
final syncRequest=ValueNotifier<int>(0);
void requestSync()=>syncRequest.value++;
final parentServer=ParentServer();
class ParentServer {
 HttpServer? server;String? key;String address='',status='';bool starting=false;
 final seen=<String,String>{};
 void report(String value){status=value;}
 Future<void> stop() async {await server?.close(force:true);server=null;}
 Future<void> start(Database db) async {
 while(starting){await Future<void>.delayed(const Duration(milliseconds:100));}starting=true;
 try{final ips=await privateIps();if(ips.isEmpty)throw StateError('Kein privates WLAN gefunden');
 final ip=ips.firstWhere((a)=>a.startsWith('192.168.'),orElse:()=>ips.first);
 final secret=await savedPair('server',true)??_randomKey();await savePair('server',true,secret);
 if(server==null){final listener=await HttpServer.bind(InternetAddress.anyIPv4,_port);server=listener;listener.listen((r)=>handle(r,secret,db));}
 key=secret;address='$ip:$_port';status='Server bereit';
 }finally{starting=false;}
 }
 Future<void> handle(HttpRequest r,String secret,Database db) async {
 try{
 if(r.method!='POST'||!['/sync','/ack','/register','/probe'].contains(r.uri.path)||r.contentLength>16000000){r.response.statusCode=400;return;}
 final b=<int>[];await for(final chunk in r.timeout(const Duration(seconds:30))){b.addAll(chunk);if(b.length>16000000)throw const FormatException('Zu groß');}
 final raw=await unseal(secret,utf8.decode(b),r.uri.path=='/ack'?'ack':'request');
 if(r.uri.path=='/probe'){r.response.write(await seal(secret,raw,'response'));return;}
 if(r.uri.path=='/register'){
 if(raw is! Map||raw['name'] is! String||raw['uid'] is! String)throw const FormatException('Registrierung ungültig');
 final n=(raw['name'] as String).trim(), uid=raw['uid'] as String;
 if(n.isEmpty||n.length>80||base64Url.decode(uid).length!=32)throw const FormatException('Registrierung ungültig');
 await db.transaction((t) async {final added=await t.query('children',where:'uid=?',whereArgs:[uid]);await t.insert('children',{'uid':uid,'name':n},conflictAlgorithm:ConflictAlgorithm.ignore);if(added.isEmpty)await saveLanguagePermissions(t,uid,['en']);});
 r.response.write(await seal(secret,{'uid':uid},'response'));report('$n registriert');return;
 }
 if(raw is! Map||raw['profile'] is! String)throw const FormatException('Profil ungültig');
 final child=raw['profile'] as String;
 final registered=await db.query('children',where:'uid=?',whereArgs:[child]);
 if(registered.isEmpty)throw const FormatException('Kind nicht registriert');
 var display=registered.first['name'] as String;
 if(r.uri.path=='/ack'){if(raw is! Map||raw['profile']!=child||seen[raw['nonce']]!=child)throw const FormatException('Bestätigung ungültig');await _storage.write(key:'vw110_last_$child',value:DateTime.now().toIso8601String());r.response.write(await seal(secret,{'nonce':raw['nonce']},'ack-response'));report('$display: Import bestätigt. ${DateTime.now().toLocal()}');return;}
 if(raw is! Map||raw['profile']!=child||raw['nonce'] is! String||raw['progress'] is! List)throw const FormatException('Ungültige Anfrage');
 final nonce=raw['nonce'] as String;if(seen.containsKey(nonce))throw const FormatException('Anfrage bereits verarbeitet');seen[nonce]=child;if(seen.length>2048)seen.remove(seen.keys.first);
 final accepted=<String>[];
 List<String> permissions=[];
 final catalog=await db.transaction((t) async {
 permissions=(await allowedLanguages(t,child)).toList();
 if(raw['rename'] is String){final n=(raw['rename'] as String).trim();if(n.isEmpty||n.length>80)throw const FormatException('Name ungültig');await t.update('children',{'name':n},where:'uid=?',whereArgs:[child]);display=n;}
 final words=await t.query('words');final ids={for(final w in words)identity(w):w['id']};
 for(final item in raw['progress'] as List){if(item is! Map||item['identity'] is! String||item['row'] is! Map)throw const FormatException('Fortschritt ungültig');final id=ids[item['identity']];if(id==null)continue;final row=Map<String,Object?>.from(item['row']);if(row['profile']!=child||!['EN → DE','DE → EN'].contains(row['direction'])||!['Karteikarten','Schriftlich'].contains(row['mode']))throw const FormatException('Profil ungültig');for(final f in ['streak','due','attempts','correct']){if(row[f] is! int||(row[f] as int)<0)throw const FormatException('Zähler ungültig');}if(![null,0,1,2].contains(row['last_rating'])||(row['correct'] as int)>(row['attempts'] as int))throw const FormatException('Bewertung ungültig');
 final old=await t.query('progress',where:'word=? AND profile=? AND direction=? AND mode=?',whereArgs:[id,child,row['direction'],row['mode']]);if(old.isNotEmpty&&(old.first['attempts'] as int)>(row['attempts'] as int))continue;
 await t.insert('progress',{for(final f in columns['progress']!)f:f=='word'?id:row[f]},conflictAlgorithm:ConflictAlgorithm.replace);
 accepted.add(progressEntry(item));
 }
 final catalog={for(final table in catalogTables)table:(await t.query(table)).toList()};
 catalog['learning_profiles']!.removeWhere((p)=>p['owner']!=child&&p['owner']!='Beide');
 final allowed=catalog['learning_profiles']!.map((p)=>p['id']).toSet();
 catalog['learning_units']!.removeWhere((u)=>!allowed.contains(u['profile_id']));return catalog;
 });
 r.response.write(await seal(secret,{'nonce':nonce,'name':display,'accepted':accepted,'allowedLanguages':permissions,'catalog':{'format':'voc-wizard','version':catalogFormatVersion,'kind':'learning','tables':catalog}},'response'));report('$display: Lernstoff gesendet, warte auf Importbestätigung.');
 }catch(e){r.response.statusCode=400;report('Synchronisierung abgelehnt.');}finally{await r.response.close();}
 }
 }
Future<List<String>> privateIps() async => (await NetworkInterface.list(type:InternetAddressType.IPv4,includeLoopback:false)).where((i)=>i.name!="lo").expand((i)=>i.addresses).map((a)=>a.address).where((a)=>a.startsWith('192.168.')||a.startsWith('10.')||RegExp(r'^172\.(1[6-9]|2[0-9]|3[01])\.').hasMatch(a)).toList();
Future<Uri> findServer(Uri saved,String key) async {
 Future<bool> probe(Uri uri) async {
 final c=HttpClient()..connectionTimeout=const Duration(milliseconds:450);
 try{final nonce=_randomKey();final req=await c.postUrl(uri.replace(path:'/probe')).timeout(const Duration(milliseconds:700));req.write(await seal(key,nonce,'request'));final res=await req.close().timeout(const Duration(milliseconds:900));if(res.statusCode!=200)return false;return await unseal(key,await utf8.decoder.bind(res).join().timeout(const Duration(milliseconds:900)),'response')==nonce;}catch(_){return false;}finally{c.close(force:true);}
 }
 if(await probe(saved))return saved;
 final local=saved.replace(host:'127.0.0.1');if(local!=saved&&await probe(local))return local;
 final hosts=<String>{};for(final ip in await privateIps()){final prefix=ip.substring(0,ip.lastIndexOf('.')+1);for(var i=1;i<255;i++){final host='$prefix$i';if(host!=ip)hosts.add(host);}}
 final list=hosts.toList();for(var i=0;i<list.length;i+=32){final batch=list.skip(i).take(32).map((h)=>saved.replace(host:h,port:_port)).toList();final found=await Future.wait(batch.map((u) async => await probe(u)?u:null));for(final u in found){if(u!=null)return u;}}
 throw const SocketException('Elternserver nicht gefunden');
}
bool syncInProgress=false;
Future<void> renameChild(Database db,String profile,String name) async {
 await _storage.write(key:'vw120_rename_$profile',value:name);
 await db.update('children',{'name':name},where:'uid=?',whereArgs:[profile]);
}
Future<String> synchronize(Database db,String initialProfile,String pairCode,String enteredName,void Function(String) report,{bool registerExisting=false}) async {
 if(syncInProgress)throw StateError('Synchronisierung läuft bereits');syncInProgress=true;
 final client=HttpClient()..connectionTimeout=const Duration(seconds:5);
 try{
 var pair=pairCode.trim();final parts=pair.split('|');if(parts.length!=2||base64Url.decode(parts[1]).length!=32)throw const FormatException('Kopplungscode ungültig');
 var uri=Uri.parse('http://${parts[0]}/sync');final ip=InternetAddress.tryParse(uri.host);if(ip==null||ip.type!=InternetAddressType.IPv4||!(uri.host=='127.0.0.1'||uri.host.startsWith('192.168.')||uri.host.startsWith('10.')||RegExp(r'^172\.(1[6-9]|2[0-9]|3[01])\.').hasMatch(uri.host)))throw const FormatException('Nur private WLAN-Adressen erlaubt');
 uri=await findServer(uri,parts[1]);pair='${uri.host}:${uri.port}|${parts[1]}';
 var profile=initialProfile;
 if(profile.isEmpty||registerExisting){
 final n=enteredName.trim();if(n.isEmpty||n.length>80)throw const FormatException('Bitte Namen eingeben');
 if(profile.isEmpty){profile=await _storage.read(key:'vw110_pending')??_randomKey();await _storage.write(key:'vw110_pending',value:profile);}
 final reg=await client.postUrl(uri.replace(path:'/register'));reg.write(await seal(parts[1],{'uid':profile,'name':n},'request'));
 final rr=await reg.close().timeout(const Duration(seconds:30));if(rr.statusCode!=200)throw StateError('Registrierung abgelehnt');
 final result=await unseal(parts[1],await utf8.decoder.bind(rr).join().timeout(const Duration(seconds:30)),'response');if(result is! Map||result['uid']!=profile)throw const FormatException('Registrierung ungültig');
 }
 final progress=await progressSnapshotRows(db,profile);
 final rename=await _storage.read(key:'vw120_rename_$profile');
 final nonce=_randomKey();final request=await client.postUrl(uri);request.write(await seal(parts[1],{'profile':profile,'nonce':nonce,'progress':progress,if(rename!=null)'rename':rename},'request'));final response=await request.close().timeout(const Duration(seconds:90));if(response.statusCode!=200)throw StateError('Gegenstelle hat die Anfrage abgelehnt. Profil und Code prüfen.');
 final raw=await unseal(parts[1],await utf8.decoder.bind(response).join().timeout(const Duration(seconds:90)),'response');if(raw is! Map||raw['nonce']!=nonce)throw const FormatException('Antwort ungültig');final data=await readTransfer(jsonEncode(raw['catalog']),false);
 await db.transaction((t) async {
 final incoming=data['learning_profiles']!.map((p)=>(p['name'],p['owner'])).toSet();
 for(final old in await t.query('learning_profiles')){if(!incoming.contains((old['name'],old['owner'])))await t.delete('learning_profiles',where:'id=?',whereArgs:[old['id']]);}
 final incomingWords=data['words']!.map(identity).toSet();
 for(final old in await t.query('words')){if(!incomingWords.contains(identity(old)))await t.delete('words',where:'id=?',whereArgs:[old['id']]);}
 final incomingUnits=data['units']!.map((u)=>(u['book'],u['name'])).toSet();
 for(final old in await t.query('units')){if(!incomingUnits.contains((old['book'],old['name'])))await t.delete('units',where:'book=? AND name=?',whereArgs:[old['book'],old['name']]);}
 final incomingBooks=data['books']!.map((b)=>b['name']).toSet();
 for(final old in await t.query('books')){if(!incomingBooks.contains(old['name']))await t.delete('books',where:'name=?',whereArgs:[old['name']]);}
 if((raw['catalog'] as Map)['version']==3){await t.delete('languages');}
 await mergeCatalog(t,data);
 await createLanguages(t);
 final pending=await _storage.read(key:'vw120_rename_$profile');
 await t.insert('children',{'uid':profile,'name':pending??raw['name'] as String},conflictAlgorithm:ConflictAlgorithm.replace);
 if(raw['allowedLanguages'] is List)await saveLanguagePermissions(t,profile,(raw['allowedLanguages'] as List).whereType<String>().where(validLanguageCode));
 });
 await savePair(profile,false,pair);
 await _storage.delete(key:'vw110_pending');
 if(rename!=null&&await _storage.read(key:'vw120_rename_$profile')==rename)await _storage.delete(key:'vw120_rename_$profile');
 try{final ack=await client.postUrl(uri.replace(path:'/ack'));ack.write(await seal(parts[1],{'profile':profile,'nonce':nonce},'ack'));final ar=await ack.close().timeout(const Duration(seconds:30));final confirmation=await unseal(parts[1],await utf8.decoder.bind(ar).join().timeout(const Duration(seconds:30)),'ack-response');if(ar.statusCode!=200||confirmation is! Map||confirmation['nonce']!=nonce)throw StateError('Bestätigung ungültig');}catch(e){report('Lernstoff importiert; Bestätigung fehlgeschlagen: $e');return profile;}
 final accepted=raw['accepted'];
 if(accepted is List){final keys=accepted.whereType<String>().toSet();await db.transaction((t) async {for(final item in progress){final entry=progressEntry(item);if(keys.contains(entry))await t.insert('sync_confirmed',{'profile':profile,'entry':entry,'snapshot':progressSnapshot(item)},conflictAlgorithm:ConflictAlgorithm.replace);}});}
 await _storage.write(key:'vw110_child_last_${profile}',value:DateTime.now().toIso8601String());report('Synchronisiert: ${data['words']!.length} Vokabeln, ${data['learning_profiles']!.length} Lernprofile.');return profile;
 }finally{client.close(force:true);syncInProgress=false;}
}

Future<void> disconnectParent(Database db,String profile,{bool reset=false}) async {
 if(syncInProgress)throw StateError('Bitte Synchronisierung abwarten.');
 syncInProgress=true;
 try{
 await savePair(profile,false,null);
 await _storage.delete(key:'vw110_child_last_$profile');
 await _storage.delete(key:'vw110_pending');
 await db.transaction((t) async {
 await t.delete('sync_confirmed',where:'profile=?',whereArgs:[profile]);
 if(reset){await clearLibrary(t);for(final table in ['appearance','child_languages','language_permissions','children','languages']){await t.delete(table);}await createLanguages(t);}
 });
 if(reset){await _storage.delete(key:'vw120_rename_$profile');for(final key in (await _storage.readAll()).keys){if(key.startsWith('voc_speech_'))await _storage.delete(key:key);}}
 }finally{syncInProgress=false;}
}
