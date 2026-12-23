import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'dart:typed_data';
import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' as ffi;
import 'languages.dart';
import 'language_page.dart';
import 'speech.dart';
import 'dart:async';
import 'dart:math';

import 'data_transfer.dart';
import 'wifi_sync.dart';
import 'children.dart';
import 'dart:convert';
import 'progress_view.dart';
import 'learning_profiles.dart';
import 'study_selection.dart';
import 'csv_transfer.dart';
import 'package:flutter/material.dart';
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart' as p;

bool studyOpen=false;
const appRole = String.fromEnvironment('APP_ROLE', defaultValue: 'child');
const isParent = appRole == 'parent';
const appTitle = isParent ? 'Voc Wizard Parent' : 'Voc Wizard';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final desktop = Platform.isWindows || Platform.isLinux;
  if (desktop) {
    ffi.sqfliteFfiInit();
    databaseFactory = ffi.databaseFactoryFfi;
  }
  final dbDir = desktop
      ? (await getApplicationSupportDirectory()).path
      : await getDatabasesPath();
  await Directory(dbDir).create(recursive: true);
  final db = await openDatabase(p.join(dbDir, isParent ? 'voc_parent_v11.db' : 'voc_child_v11.db'), version: 10, onUpgrade: (db, old, _) async { if(old<2) await createCatalog(db); if(old<3) await createLearningProfiles(db); if(old<4) await createSettings(db); if(old<5) await createAppearance(db); if(old<6) await createSyncState(db); if(old<7) await addBookLanguage(db); if(old<8) await createLanguages(db); if(old<9) await migrateLanguagePermissions(db); if(old<10) await migrateCatalogTriggers(db); }, onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'), onCreate: (db, _) async {
    await db.execute('CREATE TABLE words(id INTEGER PRIMARY KEY, book TEXT NOT NULL, unit TEXT NOT NULL, en TEXT NOT NULL, de TEXT NOT NULL, example TEXT NOT NULL)');
    await db.execute('CREATE TABLE progress(word INTEGER NOT NULL REFERENCES words(id) ON DELETE CASCADE, profile TEXT NOT NULL, direction TEXT NOT NULL, mode TEXT NOT NULL, streak INTEGER NOT NULL, due INTEGER NOT NULL, attempts INTEGER NOT NULL, correct INTEGER NOT NULL, PRIMARY KEY(word,profile,direction,mode))');
    await createChildren(db);
    await createCatalog(db);
    await createLearningProfiles(db);
    await createSettings(db);
    await createAppearance(db);
    await createSyncState(db);
    await addBookLanguage(db);
    await createLanguages(db);
    await createLanguagePermissions(db);
  });
  final rows=await db.query('appearance');
  final children=await db.query('children');
  runApp(WizardApp(db:db, initial: isParent || children.isEmpty ? '' : children.first['uid'] as String, saved:{for(final r in rows) r['profile'] as String:r['design'] as String}));
}

Future<void> createSettings(Database db) async {
  await db.execute('CREATE TABLE IF NOT EXISTS study_settings(profile TEXT PRIMARY KEY, selection TEXT NOT NULL, mode TEXT NOT NULL, direction TEXT NOT NULL)');
}
Future<void> createAppearance(Database db) async {
  await db.execute('CREATE TABLE IF NOT EXISTS appearance(profile TEXT PRIMARY KEY, design TEXT NOT NULL)');
}
const palettes=<String,List<Color>>{
 'Tokyo':[Color(0xff192e3d),Color(0xff327c83),Color(0xffdc685b),Color(0xfff1f5f6)],
 'Seoul':[Color(0xff22242e),Color(0xff6475cf),Color(0xff49c7b5),Color(0xfff2f3f7)],
 'Sakura':[Color(0xff624477),Color(0xff9470c4),Color(0xffeaa6c3),Color(0xfffff5fa)],
 'Kyoto':[Color(0xff344e41),Color(0xff527b60),Color(0xffc7a46c),Color(0xfff5f1e8)],
};
ThemeData wizardTheme(String design){
 final c=palettes[design]??palettes['Tokyo']!;
 final scheme=ColorScheme.fromSeed(seedColor:c[1],surface:c[3]);
 return ThemeData(useMaterial3:true,colorScheme:scheme,scaffoldBackgroundColor:c[3],appBarTheme:AppBarTheme(backgroundColor:c[0],foregroundColor:Colors.white),cardTheme:CardThemeData(color:Colors.white,elevation:0,margin:const EdgeInsets.symmetric(vertical:6),shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(16))),inputDecorationTheme:InputDecorationTheme(filled:true,fillColor:Colors.white,contentPadding:const EdgeInsets.symmetric(horizontal:16,vertical:18),border:OutlineInputBorder(borderRadius:BorderRadius.circular(12))),filledButtonTheme:FilledButtonThemeData(style:FilledButton.styleFrom(backgroundColor:c[0],foregroundColor:Colors.white,padding:const EdgeInsets.symmetric(vertical:16,horizontal:20))),listTileTheme:ListTileThemeData(iconColor:c[1]));
}
class WizardApp extends StatefulWidget {
 final Database db; final Map<String,String> saved; final String initial;
 const WizardApp({super.key,required this.db,required this.saved,required this.initial});
 @override State<WizardApp> createState()=>_WizardAppState();
}
class _WizardAppState extends State<WizardApp>{

 final navigator=GlobalKey<NavigatorState>();
 static const csvChannel=MethodChannel('vocwizard/csv');
 bool receiving=false;
 @override void initState(){super.initState();if(isParent){csvChannel.setMethodCallHandler((call) async {if(call.method=='available') await receiveCsv();});WidgetsBinding.instance.addPostFrameCallback((_)=>receiveCsv());}}
 @override void dispose(){if(isParent)csvChannel.setMethodCallHandler(null);super.dispose();}
 Future<void> receiveCsv() async {
 if(receiving||!mounted)return;receiving=true;
 try{while(mounted){final file=await csvChannel.invokeMapMethod<String,dynamic>('take');if(file==null)break;final nav=navigator.currentState;if(nav==null)break;
 await nav.push(MaterialPageRoute(builder:(_)=>IncomingCsv(db:widget.db,name:file['name'] as String,bytes:file['bytes'] as Uint8List)));}}
 on MissingPluginException{} catch(e){if(mounted&&navigator.currentContext!=null)ScaffoldMessenger.maybeOf(navigator.currentContext!)?.showSnackBar(SnackBar(content:Text('CSV konnte nicht geöffnet werden: $e')));}finally{receiving=false;}
 }
 late String profile=widget.initial;
 String get design=>palettes.containsKey(widget.saved[profile])?widget.saved[profile]!:'Tokyo';
 Future<void> changeDesign(String value) async {
  final target=profile;
  await widget.db.insert('appearance',{'profile':target,'design':value},conflictAlgorithm:ConflictAlgorithm.replace);
  if(mounted)setState(()=>widget.saved[target]=value);
 }
 @override Widget build(BuildContext context)=>MaterialApp(navigatorKey:navigator,debugShowCheckedModeBanner:false,title:appTitle,theme:wizardTheme(design),home:!isParent && profile.isEmpty ? WifiSync(db:widget.db,profile:'',childOnly:true,onRegistered:(id)=>setState(()=>profile=id)) : Home(db:widget.db,profile:profile,design:design,onProfile:(v)=>setState(()=>profile=v),onDesign:changeDesign));
}
class MountainMark extends StatelessWidget {
 final List<Color> colors;
 const MountainMark({super.key,required this.colors});
 @override Widget build(BuildContext context)=>CustomPaint(size:const Size(86,70),painter:_MountainPainter(colors));
}
class _MountainPainter extends CustomPainter {
 final List<Color> colors;
 _MountainPainter(this.colors);
 @override void paint(Canvas canvas,Size size){
  canvas.save();canvas.scale(size.width/86,size.height/70);
  canvas.drawCircle(const Offset(55,23),19,Paint()..color=colors[2]);
  canvas.drawPath(Path()..moveTo(2,61)..lineTo(32,18)..lineTo(48,40)..lineTo(59,29)..lineTo(84,61)..close(),Paint()..color=colors[1]);
  canvas.drawPath(Path()..moveTo(32,18)..lineTo(19,37)..lineTo(32,31)..lineTo(43,34)..close(),Paint()..color=Colors.white);
  canvas.restore();
 }
 @override bool shouldRepaint(covariant _MountainPainter oldDelegate)=>oldDelegate.colors!=colors;
}
String bookKey(String book)=>'b:${jsonEncode(book)}';
String unitKey(Map<String,Object?> g)=>'u:${jsonEncode([g['book'],g['unit']])}';

// Catalog entries also exist before the first vocabulary item is added.
Future<void> createCatalog(Database db) async {
  await db.execute('CREATE TABLE IF NOT EXISTS books(name TEXT PRIMARY KEY)');
  await db.execute('CREATE TABLE IF NOT EXISTS units(book TEXT NOT NULL, name TEXT NOT NULL, PRIMARY KEY(book,name))');
  await db.execute('INSERT OR IGNORE INTO books(name) SELECT DISTINCT book FROM words');
  await db.execute('INSERT OR IGNORE INTO units SELECT DISTINCT book,unit FROM words');
  await db.execute('CREATE TRIGGER IF NOT EXISTS catalog_insert AFTER INSERT ON words BEGIN INSERT INTO books(name) SELECT NEW.book WHERE NOT EXISTS (SELECT 1 FROM books WHERE name=NEW.book); INSERT INTO units(book,name) SELECT NEW.book,NEW.unit WHERE NOT EXISTS (SELECT 1 FROM units WHERE book=NEW.book AND name=NEW.unit); END');
  await db.execute('CREATE TRIGGER IF NOT EXISTS catalog_update AFTER UPDATE OF book,unit ON words BEGIN INSERT INTO books(name) SELECT NEW.book WHERE NOT EXISTS (SELECT 1 FROM books WHERE name=NEW.book); INSERT INTO units(book,name) SELECT NEW.book,NEW.unit WHERE NOT EXISTS (SELECT 1 FROM units WHERE book=NEW.book AND name=NEW.unit); END');
}

class Home extends StatefulWidget {
  final Database db;
 
  final String profile,design; final ValueChanged<String> onProfile; final Future<void> Function(String) onDesign;
  const Home({super.key,required this.db,required this.profile,required this.design,required this.onProfile,required this.onDesign});
  @override State<Home> createState()=>_HomeState();
}
class _HomeState extends State<Home> with WidgetsBindingObserver {
 String syncStatus='';
 String lastSync='';
 int pending=0;
 String language='en';
 List<Map<String,Object?>> availableLanguages=[];
 Future<void> refreshLanguages() async {final all=await listLanguages(widget.db);final books=await widget.db.query('books',distinct:true,columns:['language']);final codes=books.map((b)=>b['language']).toSet();final allowed=await allowedLanguages(widget.db,profile);final choices=all.where((l)=>codes.contains(l['code'])&&allowed.contains(l['code'])).toList();if(mounted)setState((){availableLanguages=choices;if(!choices.any((l)=>l['code']==language))language=choices.isEmpty?'en':choices.first['code'] as String;});}

 bool connecting=false, foreground=true, queued=false;
 Timer? retryTimer;
 @override void initState(){super.initState();WidgetsBinding.instance.addObserver(this);syncRequest.addListener(trigger);retryTimer=Timer.periodic(const Duration(seconds:60),(_){if(foreground&&!isParent)unawaited(connect());});unawaited(connect());if(!isParent)unawaited(refreshLanguages());}
 void trigger(){if(!isParent&&foreground){if(connecting){queued=true;}else{unawaited(connect());}}}
 @override void dispose(){retryTimer?.cancel();syncRequest.removeListener(trigger);WidgetsBinding.instance.removeObserver(this);super.dispose();}
 @override void didChangeAppLifecycleState(AppLifecycleState state){foreground=state==AppLifecycleState.resumed;if(foreground)unawaited(connect());}
 Future<void> connect() async {
 if(connecting||!foreground||!mounted||(!isParent&&studyOpen))return;
 connecting=true;
 try{
 if(isParent){await parentServer.start(widget.db);if(mounted)setState(()=>syncStatus='Server bereit – Lernfortschritte können empfangen werden');return;}
 final count=await pendingProgress(widget.db,profile);final last=await lastSyncLabel(profile);
 if(mounted)setState((){pending=count;lastSync=last;});
 if(syncInProgress)return;
 final pair=await savedPair(profile,false);if(pair==null){if(mounted)setState(()=>syncStatus='Noch nicht gekoppelt');return;}
 if(studyOpen||syncInProgress||pair!=await savedPair(profile,false)||studyOpen||syncInProgress)return;
 if(mounted)setState(()=>syncStatus='Synchronisierung läuft …');
 await synchronize(widget.db,profile,pair,'',(v){if(mounted)setState(()=>syncStatus=v);});
 }catch(_){if(mounted)setState(()=>syncStatus=isParent?'Server nicht erreichbar – WLAN prüfen':'Offline – Fortschritt lokal gespeichert');}
 finally{
 if(!isParent){try{await refreshLanguages();final count=await pendingProgress(widget.db,profile);final last=await lastSyncLabel(profile);if(mounted)setState((){pending=count;lastSync=last;});}catch(_) {}}
 connecting=false;if(queued&&mounted&&foreground){queued=false;unawaited(connect());}
 }
 }

  String get profile=>widget.profile;
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text(appTitle),actions:[IconButton(tooltip:'Einstellungen',icon:const Icon(Icons.settings),onPressed:() async {await Navigator.push(context,MaterialPageRoute(builder:(_)=>AppSettings(db:widget.db,profile:profile,design:widget.design,onDesign:widget.onDesign,onReset:()=>widget.onProfile(''))));if(mounted){if(!isParent)await refreshLanguages();if(mounted)setState((){});requestSync();}})]),body:SafeArea(child:ListView(primary:true,padding:const EdgeInsets.fromLTRB(20,20,20,40),children:[
    Container(padding:const EdgeInsets.all(20),decoration:BoxDecoration(color:palettes[widget.design]![0],borderRadius:BorderRadius.circular(20)),child:Row(children:[Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[const Text(appTitle,style:TextStyle(fontSize:26,fontWeight:FontWeight.bold,color:Colors.white)),const SizedBox(height:8),Text(isParent?'Lernstoff verwalten':'Bereit zum Lernen?',style:const TextStyle(fontSize:18,color:Colors.white)),const Text(isParent?'Vokabeln und Lernfortschritte':'Dein Tempo. Dein Fortschritt.',style:TextStyle(color:Colors.white70))])),MountainMark(colors:palettes[widget.design]!)])),
    const SizedBox(height:20),
    if(!isParent) FutureBuilder<String>(future:childName(widget.db,profile),builder:(c,s)=>Text(s.data??'',style:Theme.of(c).textTheme.titleLarge)),
    if(isParent) Card(child:ListTile(leading:const Icon(Icons.language),title:const Text('Sprachen verwalten'),onTap:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>LanguagePage(db:widget.db))))),
    if(isParent) Card(child:ListTile(leading:const Icon(Icons.library_books),title:const Text('Vokabeln verwalten'),subtitle:const Text('Bücher, Units und Vokabeln verwalten'),onTap:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>Library(db:widget.db))))),
    if(isParent) Card(child:ListTile(leading:const Icon(Icons.school),title:const Text('Profile verwalten'),onTap:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>LearningProfiles(db:widget.db))))),
    if(isParent) Card(child:ListTile(leading:const Icon(Icons.people),title:const Text('Kinder verwalten'),onTap:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>ChildrenPage(db:widget.db))))),
    if(isParent) Card(child:ListTile(leading:const Icon(Icons.wifi),title:const Text('WLAN-Synchronisierung'),onTap:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>WifiSync(db:widget.db,profile:profile,parentOnly:isParent,childOnly:!isParent))))),
    if(!isParent && availableLanguages.length>1) Padding(padding:const EdgeInsets.symmetric(vertical:16),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text('Welche Sprache möchtest du lernen?',style:Theme.of(context).textTheme.titleMedium),const SizedBox(height:12),Wrap(spacing:12,runSpacing:12,children:[for(final l in availableLanguages) ChoiceChip(label:Padding(padding:const EdgeInsets.symmetric(vertical:12,horizontal:8),child:Text(l['name'] as String)),avatar:const Icon(Icons.language),selected:language==l['code'],onSelected:(_)=>setState(()=>language=l['code'] as String))])])),
    if(!isParent && availableLanguages.isEmpty) const Card(child:ListTile(title:Text('Keine Lernsprache verfügbar'),subtitle:Text('Bitte Sprachfreigabe und WLAN-Synchronisierung prüfen.'))),
    if(!isParent && availableLanguages.isNotEmpty) Card(child:ListTile(leading:const Icon(Icons.school),title:const Text('Jetzt lernen'),subtitle:const Text('Karteikarten oder schriftliche Abfrage'),onTap:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>Setup(db:widget.db,profile:profile,language:language))))),
    if(!isParent && availableLanguages.isNotEmpty) Card(child:ListTile(leading:const Icon(Icons.play_circle),title:const Text('Weiterlernen'),subtitle:const Text('Mit deinen letzten Einstellungen'),onTap:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>Setup(db:widget.db,profile:profile,language:language,quick:true))))),
    if(syncStatus.isNotEmpty) Card(child:ListTile(leading:Icon(isParent?Icons.wifi:pending>0?Icons.cloud_upload_outlined:Icons.cloud_done_outlined),title:Text(syncStatus),subtitle:isParent?null:Text('${pending>0?"$pending Fortschrittseinträge warten auf Bestätigung":"Keine unbestätigten Fortschrittseinträge"}\n$lastSync'))),
    if(!isParent) Card(child:ListTile(leading:const Icon(Icons.bar_chart),title:const Text('Lernfortschritt'),onTap:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>ProgressView(db:widget.db,profile:profile,initialLanguage:language))))),
  ])));
}
class AppSettings extends StatefulWidget {
 final Database db; final String profile;
 final String design;final Future<void> Function(String) onDesign;final VoidCallback onReset;
 const AppSettings({super.key,required this.db,required this.profile,required this.design,required this.onDesign,required this.onReset});
 @override State<AppSettings> createState()=>_AppSettingsState();
}
class _AppSettingsState extends State<AppSettings>{
 Database get db=>widget.db;String get profile=>widget.profile;late String design=widget.design;
 Future<void> editName() async {var value=await childName(db,profile);if(!mounted)return;
 final result=await showDialog<String>(context:context,builder:(c)=>AlertDialog(title:const Text('Name ändern'),content:TextFormField(initialValue:value,maxLength:80,onChanged:(v)=>value=v),actions:[TextButton(onPressed:()=>Navigator.pop(c),child:const Text('Abbrechen')),FilledButton(onPressed:(){if(value.trim().isNotEmpty)Navigator.pop(c,value.trim());},child:const Text('Speichern'))]));
 if(result!=null){await renameChild(db,profile,result);if(mounted)setState((){});}
 }

 Future<void> disconnect(bool reset) async {
 final yes=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(title:Text(reset?'App vollständig zurücksetzen?':'Parent-Verbindung trennen?'),content:Text(reset?'Alle lokalen Vokabeln, Fortschritte und Einstellungen werden gelöscht.':'Vokabeln und Lernfortschritt bleiben lokal erhalten.'),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('Abbrechen')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('Bestätigen'))]));
 if(yes!=true||!mounted)return;
 try{await disconnectParent(db,profile,reset:reset);if(!mounted)return;if(reset){Navigator.pop(context);widget.onReset();}else{setState((){});requestSync();}}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('$e')));}
 }
 @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('Einstellungen')),body:SafeArea(child:ListView(padding:const EdgeInsets.all(20),children:[
 if(!isParent) Card(child:ListTile(leading:const Icon(Icons.person),title:const Text('Name bearbeiten'),subtitle:FutureBuilder<String>(future:childName(db,profile),builder:(c,s)=>Text(s.data??'')),onTap:editName)),
 Card(child:ListTile(leading:const Icon(Icons.palette_outlined),title:const Text('Layout auswählen'),subtitle:Text(design),onTap:() async {final value=await showDialog<String>(context:context,builder:(c)=>SimpleDialog(title:const Text('Dein Design'),children:[for(final entry in palettes.entries)SimpleDialogOption(onPressed:()=>Navigator.pop(c,entry.key),child:Row(children:[Expanded(child:Text(entry.key)),for(final color in entry.value)Container(width:20,height:24,color:color)]))]));if(value!=null){await widget.onDesign(value);if(mounted)setState(()=>design=value);}})),
 Card(child:ListTile(leading:const Icon(Icons.wifi),title:const Text('WLAN-Synchronisierung'),subtitle:const Text(isParent?'Lernstoff bereitstellen':'Lernstoff empfangen und Fortschritt übertragen'),onTap:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>WifiSync(db:db,profile:profile,parentOnly:isParent,childOnly:!isParent))))),
 if(!isParent) Card(child:ListTile(title:const Text('Parent-Verbindung trennen'),onTap:()=>disconnect(false))),
 if(!isParent) Card(child:ListTile(title:const Text('Parent wechseln'),onTap:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>WifiSync(db:db,profile:profile,childOnly:true,switchParent:true))))),
 if(!isParent) Card(child:ListTile(title:const Text('App vollständig zurücksetzen'),onTap:()=>disconnect(true))),
 if(!isParent) Card(child:ListTile(leading:const Icon(Icons.volume_up),title:const Text('Sprachausgabe'),onTap:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>SpeechSettings(db:db,profile:profile))))),
 if(isParent) Card(child:ListTile(leading:const Icon(Icons.storage),title:const Text('Datenverwaltung'),onTap:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>DataSettings(db:db))))),
 FutureBuilder<PackageInfo>(future:PackageInfo.fromPlatform(),builder:(c,s)=>Center(child:Text('$appTitle ${s.data?.version ?? ""}'))),
 ])));
}
class Library extends StatefulWidget {
  final Database db; const Library({super.key,required this.db});
  @override State<Library> createState()=>_LibraryState();
}
class _LibraryState extends State<Library> {
  final openBooks=<String>{};
  final openUnits=<(String,String)>{};
  String search='';
  String language='en';
  List<Map<String,Object?>> languages=[];
  late Future<List<List<Map<String,Object?>>>> data;
  @override void initState(){super.initState();data=load();}
  Future<List<List<Map<String,Object?>>>> load() async => widget.db.transaction((t) async {languages=await listLanguages(t); final books=await t.query('books',where:'language=?',whereArgs:[language]); return [books,await t.rawQuery('SELECT u.* FROM units u JOIN books b ON b.name=u.book WHERE b.language=?',[language]),await t.rawQuery('SELECT w.* FROM words w JOIN books b ON b.name=w.book WHERE b.language=? ORDER BY w.id',[language])];});
  void refresh(){if(mounted)setState((){data=load();});}
  void message(String text){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(text)));}
  int natural(String a,String b)=>naturalCompare(a,b);
  Future<String?> nameDialog(String title,[String initial='']) async {
    String value=initial;
    return showDialog<String>(context:context,builder:(ctx)=>AlertDialog(title:Text(title),content:TextFormField(initialValue:initial,autofocus:true,onChanged:(v)=>value=v,decoration:const InputDecoration(labelText:'Name')),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Abbrechen')),FilledButton(onPressed:(){if(value.trim().isNotEmpty)Navigator.pop(ctx,value.trim());},child:const Text('Speichern'))]));
  }
  Future<void> bookAction([String? old]) async {
    final name=await nameDialog(old==null?'Neues Buch':'Buch umbenennen',old??'');if(name==null||name==old)return;
    try{await widget.db.transaction((t) async {
      final previous=old==null?null:(await t.query('books',where:'name=?',whereArgs:[old])).first;
      await t.insert('books',{'name':name,'language':previous?['language']??language});
      if(old!=null){await t.update('learning_units',{'book':name},where:'book=?',whereArgs:[old]);await t.update('units',{'book':name},where:'book=?',whereArgs:[old]);await t.update('words',{'book':name},where:'book=?',whereArgs:[old]);await t.delete('books',where:'name=?',whereArgs:[old]);}
    });if(old!=null){if(openBooks.remove(old))openBooks.add(name);final moved=openUnits.where((u)=>u.$1==old).toList();for(final u in moved){openUnits.remove(u);openUnits.add((name,u.$2));}}refresh();}catch(e){message('Buch konnte nicht gespeichert werden. Name bereits vorhanden?');}
  }
  Future<void> unitAction(String book,[String? old]) async {
    final name=await nameDialog(old==null?'Neue Unit':'Unit umbenennen',old??'');if(name==null||name==old)return;
    try{await widget.db.transaction((t) async {await t.insert('units',{'book':book,'name':name});if(old!=null){await t.update('learning_units',{'unit':name},where:'book=? AND unit=?',whereArgs:[book,old]);await t.update('words',{'unit':name},where:'book=? AND unit=?',whereArgs:[book,old]);await t.delete('units',where:'book=? AND name=?',whereArgs:[book,old]);}});openBooks.add(book);if(old!=null&&openUnits.remove((book,old)))openUnits.add((book,name));refresh();}catch(e){message('Unit konnte nicht gespeichert werden. Name bereits vorhanden?');}
  }
  Future<void> edit(String book,String unit,[Map<String,Object?>? word]) async {
    final fields=['book','unit','en','de','example'];
    final labels=['Schulbuch','Unit',languageName(language),'Deutsch (Alternativen mit ; trennen)','Beispielsatz (optional)'];
    final values=<String,String>{'book':book,'unit':unit,'en':word?['en']?.toString()??'','de':word?['de']?.toString()??'','example':word?['example']?.toString()??''};
    final key=GlobalKey<FormState>();
    final result=await showDialog<Map<String,Object?>>(context:context,builder:(ctx)=>AlertDialog(title:Text(word==null?'Neue Vokabel':'Vokabel bearbeiten / verschieben'),content:SingleChildScrollView(child:Form(key:key,child:Column(mainAxisSize:MainAxisSize.min,children:[for(int i=0;i<fields.length;i++) Padding(padding:const EdgeInsets.only(bottom:16),child:TextFormField(initialValue:values[fields[i]],onChanged:(v)=>values[fields[i]]=v,decoration:InputDecoration(labelText:labels[i]),validator:(v)=>i<4&&(v??'').trim().isEmpty?'Bitte ausfüllen':null))]))),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Abbrechen')),FilledButton(onPressed:(){if(key.currentState!.validate())Navigator.pop(ctx,{for(final f in fields) f:values[f]!.trim()});},child:const Text('Speichern'))]));
    if(result==null)return;
    try{await widget.db.transaction((t) async {await ensureBookLanguage(t,result['book'] as String,language);if(word==null){await t.insert('words',result);}else{await t.update('words',result,where:'id=?',whereArgs:[word['id']]);}});final b=result['book'] as String,u=result['unit'] as String;openBooks.add(b);openUnits.add((b,u));refresh();}catch(e){message('Speichern fehlgeschlagen: $e');}
  }
  Future<void> remove(Map<String,Object?> w) async {
    final yes=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:const Text('Vokabel löschen?'),content:const Text('Auch der zugehörige Lernfortschritt wird gelöscht.'),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Abbrechen')),TextButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Löschen'))]));
    if(yes==true){await widget.db.delete('words',where:'id=?',whereArgs:[w['id']]);refresh();}
  }
  Future<void> removeGroup(String book,[String? unit]) async {
    try {
    final where=unit==null?'book=?':'book=? AND unit=?';final args=<Object?>[book,if(unit!=null)unit];
    final count=Sqflite.firstIntValue(await widget.db.rawQuery('SELECT COUNT(*) FROM words WHERE $where',args))??0;
    final units=unit==null?(Sqflite.firstIntValue(await widget.db.rawQuery('SELECT COUNT(*) FROM units WHERE book=?',[book]))??0):1;
    if(!mounted)return;
    final yes=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:Text('${unit??book} löschen?'),content:Text('$units Unit(s), $count Vokabeln und deren Lernfortschritte werden gelöscht. Lernprofile werden bereinigt.'),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Abbrechen')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Löschen'))]));
    if(yes!=true)return;
    await widget.db.transaction((t) async {await t.rawDelete('DELETE FROM progress WHERE word IN (SELECT id FROM words WHERE $where)',args);await t.delete('learning_units',where:where,whereArgs:args);await t.delete('words',where:where,whereArgs:args);await t.delete('units',where:unit==null?'book=?':'book=? AND name=?',whereArgs:args);if(unit==null)await t.delete('books',where:'name=?',whereArgs:[book]);});if(mounted){if(unit==null){openBooks.remove(book);openUnits.removeWhere((u)=>u.$1==book);}else{openUnits.remove((book,unit));}refresh();message('${unit??book} gelöscht.');}}catch(e){message('Löschen fehlgeschlagen: $e');}
  }
  Widget wordTile(Map<String,Object?> w,{bool path=false})=>ListTile(key:ValueKey(w['id']),dense:true,contentPadding:EdgeInsets.only(left:path?16:52,right:8),title:Text('${w['en']} – ${w['de']}'),subtitle:Text([if(path) '${w['book']} / ${w['unit']}',if((w['example'] as String).isNotEmpty) w['example'] as String].join('\n')),onTap:()=>edit(w['book'] as String,w['unit'] as String,w),trailing:IconButton(tooltip:'Löschen',icon:const Icon(Icons.delete_outline),onPressed:()=>remove(w)));
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('Vokabelverwaltung'),actions:[PopupMenuButton<String>(tooltip:'CSV',icon:const Icon(Icons.import_export),onSelected:(v) async {if(v=='import'){await Navigator.push(context,MaterialPageRoute(builder:(_)=>CsvImport(db:widget.db,language:language)));refresh();}else{await exportWords(context,widget.db,language:language);}},itemBuilder:(_)=>const [PopupMenuItem(value:'import',child:Text('CSV importieren')),PopupMenuItem(value:'export',child:Text('Vokabeln dieser Sprache exportieren'))])]),floatingActionButton:FloatingActionButton.extended(onPressed:()=>bookAction(),icon:const Icon(Icons.add),label:const Text('Buch')),body:Column(children:[FutureBuilder<List<List<Map<String,Object?>>>>(future:data,builder:(ctx,s)=>!s.hasData?const SizedBox.shrink():Padding(padding:const EdgeInsets.all(12),child:DropdownButtonFormField<String>(key:ValueKey(language),initialValue:language,decoration:const InputDecoration(labelText:'Sprache'),items:[for(final l in languages)DropdownMenuItem(value:l['code'] as String,child:Text(l['name'] as String))],onChanged:(v){if(v!=null)setState((){language=v;openBooks.clear();openUnits.clear();data=load();});}))),Padding(padding:const EdgeInsets.all(12),child:TextField(decoration:const InputDecoration(prefixIcon:Icon(Icons.search),hintText:'Vokabeln suchen …',border:OutlineInputBorder()),onChanged:(v)=>setState(()=>search=v.trim().toLowerCase()))),Expanded(child:FutureBuilder<List<List<Map<String,Object?>>>>(future:data,builder:(context,s){
    if(s.connectionState!=ConnectionState.done)return const Center(child:CircularProgressIndicator());if(s.hasError)return Center(child:Text('${s.error}'));if(!s.hasData)return const Center(child:CircularProgressIndicator());
    final books=s.data![0].map((r)=>r['name'] as String).toList()..sort(natural);final units=s.data![1];final words=s.data![2];
    if(search.isNotEmpty){final found=words.where((w)=>['en','de','example','book','unit'].any((f)=>w[f].toString().toLowerCase().contains(search))).toList();return found.isEmpty?const Center(child:Text('Keine Treffer')):ListView(padding:const EdgeInsets.only(bottom:90),children:[for(final w in found)wordTile(w,path:true)]);}
    return ListView(padding:const EdgeInsets.only(bottom:90),children:[for(final book in books)...[
      ListTile(leading:Icon(openBooks.contains(book)?Icons.expand_more:Icons.chevron_right),title:Row(children:[const Icon(Icons.book,color:Colors.indigo),const SizedBox(width:8),Expanded(child:Text(book))]),subtitle:Text('${units.where((u)=>u['book']==book).length} Units · ${words.where((w)=>w['book']==book).length} Vokabeln'),onTap:()=>setState((){if(!openBooks.add(book))openBooks.remove(book);}),trailing:PopupMenuButton<String>(onSelected:(v){if(v=='delete'){removeGroup(book);}else if(v=='rename'){bookAction(book);}else if(v=='export'){exportWords(context,widget.db,language:language,book:book);}else{unitAction(book);}},itemBuilder:(_)=>const [PopupMenuItem(value:'delete',child:Text('Buch löschen')),PopupMenuItem(value:'rename',child:Text('Buch umbenennen')),PopupMenuItem(value:'add',child:Text('Neue Unit')),PopupMenuItem(value:'export',child:Text('CSV exportieren'))])),
      if(openBooks.contains(book)) for(final unit in (units.where((u)=>u['book']==book).map((u)=>u['name'] as String).toList()..sort(natural)))...[
        ListTile(contentPadding:const EdgeInsets.only(left:28,right:8),leading:Icon(openUnits.contains((book,unit))?Icons.expand_more:Icons.chevron_right),title:Row(children:[Icon(openUnits.contains((book,unit))?Icons.folder_open:Icons.folder,color:Colors.amber.shade800),const SizedBox(width:8),Expanded(child:Text(unit))]),subtitle:Text('${words.where((w)=>w['book']==book&&w['unit']==unit).length} Vokabeln'),onTap:()=>setState((){if(!openUnits.add((book,unit)))openUnits.remove((book,unit));}),trailing:PopupMenuButton<String>(onSelected:(v){if(v=='delete'){removeGroup(book,unit);}else if(v=='rename'){unitAction(book,unit);}else if(v=='export'){exportWords(context,widget.db,language:language,book:book,unit:unit);}else{edit(book,unit);}},itemBuilder:(_)=>[const PopupMenuItem(value:'delete',child:Text('Unit löschen')),const PopupMenuItem(value:'rename',child:Text('Unit umbenennen')),PopupMenuItem(value:'add',child:Text('Neue Vokabel')),PopupMenuItem(value:'export',child:Text('CSV exportieren'))])),
        if(openUnits.contains((book,unit))) for(final w in words.where((w)=>w['book']==book&&w['unit']==unit))wordTile(w),
      ],const Divider(),
    ],if(books.isEmpty)const Center(child:Text('Noch keine Bücher. Mit + Buch beginnen.'))]);
  }))]));
}
class DataSettings extends StatefulWidget {
  final Database db;
  const DataSettings({super.key,required this.db});
  @override State<DataSettings> createState()=>_DataSettingsState();
}
class _DataSettingsState extends State<DataSettings> {
  String profile='all';
  bool busy=false;
  Future<void> execute(bool deleteWords,{bool full=false}) async {
    if(busy)return;
    final target=profile;
    final who=target=='all'?'alle Kinder':await childName(widget.db,target);
    if(!mounted)return;
    final yes=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
      title:Text(full?'Gesamte Vokabelbibliothek löschen?':deleteWords?'Alle Vokabeln löschen?':'Lernfortschritt zurücksetzen?'),
      content:Text(full?'Alle Bücher, Units, Vokabeln, Lernprofile und Lernfortschritte werden gelöscht. Designs bleiben erhalten. Vorher eine Sicherung erstellen!':deleteWords?'Alle Vokabeln und ihre Lernfortschritte werden unwiderruflich gelöscht. Bücher und Units bleiben erhalten.':'Alle Bewertungen, Statistiken und Wiederholungsintervalle für $who werden unwiderruflich zurückgesetzt. Die Vokabeln bleiben erhalten.'),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Abbrechen')),FilledButton(style:FilledButton.styleFrom(backgroundColor:Theme.of(ctx).colorScheme.error,foregroundColor:Theme.of(ctx).colorScheme.onError),onPressed:()=>Navigator.pop(ctx,true),child:Text(deleteWords?'Alle löschen':'Zurücksetzen'))]));
    if(yes!=true||!mounted||busy)return;
    setState(()=>busy=true);
    try {
      await widget.db.transaction((t) async {
        if(full){await clearLibrary(t);}
        else if(deleteWords){await t.delete('progress');await t.delete('words');}
        else if(target=='all'){await t.delete('progress');}
        else {await t.delete('progress',where:'profile=?',whereArgs:[target]);}
      });
      if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(full?'Vokabelbibliothek vollständig geleert.':deleteWords?'Alle Vokabeln wurden gelöscht.':'Lernfortschritt wurde zurückgesetzt.')));
    }catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Aktion fehlgeschlagen: $e')));}
    finally{if(mounted)setState(()=>busy=false);}
  }
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('Einstellungen')),body:ListView(padding:const EdgeInsets.all(20),children:[
    ListTile(leading:const Icon(Icons.backup),title:const Text('Lernpakete & Datensicherung'),onTap:busy?null:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>DataTransfer(db:widget.db)))),
    const Divider(height:32),
    Text('Datenverwaltung',style:Theme.of(context).textTheme.headlineSmall),
    const SizedBox(height:20),
    Text('Lernfortschritt zurücksetzen',style:Theme.of(context).textTheme.titleMedium),
    const Text('Bewertungen und Wiederholungsintervalle löschen. Vokabeln bleiben erhalten.'),
    const SizedBox(height:12),
    FutureBuilder<List<Map<String,Object?>>>(future:widget.db.query('children',orderBy:'name'),builder:(c,s)=>DropdownButtonFormField<String>(initialValue:profile,decoration:const InputDecoration(labelText:'Benutzerprofil'),items:[const DropdownMenuItem(value:'all',child:Text('Alle Kinder')),for(final r in s.data??<Map<String,Object?>>[]) DropdownMenuItem(value:r['uid'] as String,child:Text(r['name'] as String))],onChanged:busy||!s.hasData?null:(v)=>setState(()=>profile=v!))),
    const SizedBox(height:12),
    OutlinedButton.icon(onPressed:busy?null:()=>execute(false),icon:const Icon(Icons.restart_alt),label:const Text('Lernfortschritt zurücksetzen')),
    const Divider(height:40),
    Text('Vokabeldatenbank löschen',style:Theme.of(context).textTheme.titleMedium),
    const Text('Alle Vokabeln und zugehörigen Lernfortschritte löschen. Bücher und Units bleiben erhalten.'),
    const SizedBox(height:12),
    OutlinedButton.icon(style:OutlinedButton.styleFrom(foregroundColor:Theme.of(context).colorScheme.error),onPressed:busy?null:()=>execute(true),icon:const Icon(Icons.delete_forever),label:const Text('Alle Vokabeln löschen')),
    const SizedBox(height:16),
    OutlinedButton.icon(onPressed:busy?null:()=>execute(true,full:true),icon:const Icon(Icons.delete_sweep),label:const Text('Gesamte Vokabelbibliothek löschen'),style:OutlinedButton.styleFrom(foregroundColor:Theme.of(context).colorScheme.error)),
    const Text('Auch Bücher, Units und Lernprofile entfernen.'),
    if(busy)const LinearProgressIndicator(),
  ]));
}
class Setup extends StatefulWidget {
  final Database db; final String profile,language; final bool quick; const Setup({super.key,required this.db,required this.profile,this.language='en',this.quick=false});
  @override State<Setup> createState()=>_SetupState();
}
class _SetupState extends State<Setup>{
  String get settingsProfile=>widget.language=='en'?widget.profile:'${widget.profile}:${widget.language}';
  String mode='Karteikarten',direction='EN → DE',selection='all'; bool busy=false; bool transitioning=false;
  final openBooks=<String>{};
  late final Future<List<List<Map<String,Object?>>>> data;
  @override void initState(){super.initState();studyOpen=true;data=load();}
  @override void dispose(){if(!transitioning){studyOpen=false;requestSync();}super.dispose();}
  Future<List<List<Map<String,Object?>>>> load() async {
    while(syncInProgress){await Future<void>.delayed(const Duration(milliseconds:200));if(!mounted)return [[],[]];}
    final groups=(await widget.db.rawQuery("SELECT DISTINCT w.book,w.unit FROM words w JOIN books b ON b.name=w.book WHERE b.language=?",[widget.language])).toList();
    groups.sort(compareGroups);
    final profiles=await widget.db.query('learning_profiles',where:'(owner=? OR owner=?) AND id IN (SELECT lu.profile_id FROM learning_units lu JOIN books b ON b.name=lu.book WHERE b.language=?)',whereArgs:[widget.profile,'Beide',widget.language],orderBy:'name COLLATE NOCASE');
    final saved=await widget.db.query('study_settings',where:'profile=?',whereArgs:[settingsProfile]);
    if(saved.isNotEmpty){final r=saved.first;final key=r['selection'] as String;final valid=key=='all'||groups.any((g)=>unitKey(g)==key||bookKey(g['book'] as String)==key)||profiles.any((p)=>"p:${p['id']}"==key);if(valid){selection=key;for(final g in groups){final book=g['book'] as String;if(unitKey(g)==key||bookKey(book)==key)openBooks.add(book);}}mode=r['mode'] as String;direction=r['direction'] as String;if(widget.quick&&valid&&mounted)WidgetsBinding.instance.addPostFrameCallback((_) {if(mounted&&!busy)start(groups,profiles,resume:true);});}
    return [groups,profiles];
  }
  Future<void> start(List<Map<String,Object?>> groups,List<Map<String,Object?>> profiles,{bool resume=false}) async {
    if(busy)return;
    setState(()=>busy=true);
    studyOpen=true;
    try {
      while(syncInProgress){await Future<void>.delayed(const Duration(milliseconds:200));if(!mounted)return;}
      if(!(await allowedLanguages(widget.db,widget.profile)).contains(widget.language)){if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Diese Lernsprache ist nicht freigegeben.')));return;}
      final weights=<(String,String),double>{};
      String label='Alle Vokabeln';
      if(selection.startsWith('p:')){
        final id=int.parse(selection.substring(2));
        label=profiles.firstWhere((r)=>r['id']==id)['name'] as String;
        for(final r in await widget.db.query('learning_units',where:'profile_id=?',whereArgs:[id])){weights[(r['book'] as String,r['unit'] as String)]=(r['priority'] as num).toDouble();}
      }else if(selection.startsWith('b:')){
        final book=jsonDecode(selection.substring(2)) as String;
        label=book;
        for(final g in groups.where((g)=>g['book']==book)){weights[(book,g['unit'] as String)]=1;}
      }else if(selection!='all'){
        final g=groups.firstWhere((g)=>unitKey(g)==selection);
        weights[(g['book'] as String,g['unit'] as String)]=1;
        label="${g['book']} / ${g['unit']}";
      }
      final rows=await widget.db.rawQuery('SELECT w.*, COALESCE(pr.streak,0) AS streak, COALESCE(pr.due,0) AS due, COALESCE(pr.attempts,0) AS attempts, COALESCE(pr.correct,0) AS correct, pr.last_rating FROM words w LEFT JOIN progress pr ON w.id=pr.word AND pr.profile=? AND pr.direction=? AND pr.mode=? WHERE w.book IN (SELECT name FROM books WHERE language=?)',[widget.profile,direction,mode,widget.language]);
      final words=rows.where((w)=>selection=='all'||weights.containsKey((w['book'],w['unit']))).map((w)=><String,Object?>{...w,'priority':weights[(w['book'],w['unit'])]??1.0}).toList();
      if(!mounted)return;
      if(words.isEmpty){ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Keine passenden Vokabeln.')));return;}
      if(shouldResetMasteredWords(words,resume:resume)){await widget.db.transaction((t) async {for(final w in words){if((w['streak'] as int)>=3){await t.update('progress',{'streak':2},where:'word=? AND profile=? AND direction=? AND mode=?',whereArgs:[w['id'],widget.profile,direction,mode]);w['streak']=2;}}});}
      await widget.db.insert('study_settings',{'profile':settingsProfile,'selection':selection,'mode':mode,'direction':direction},conflictAlgorithm:ConflictAlgorithm.replace);
      if(!mounted)return;
      transitioning=true;
      await Navigator.pushReplacement(context,MaterialPageRoute(builder:(_)=>Study(db:widget.db,profile:widget.profile,mode:mode,direction:direction,words:words,label:label,language:widget.language)));
      studyOpen=false;requestSync();
    }catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Lernstart fehlgeschlagen: $e')));}
    finally{if(transitioning)studyOpen=false;if(mounted)setState(()=>busy=false);}
  }
  Widget choice(String value,String label)=>ListTile(leading:Icon(selection==value?Icons.radio_button_checked:Icons.radio_button_unchecked),title:Text(label),selected:selection==value,onTap:busy?null:()=>setState(()=>selection=value));
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:Text('Lernen')),body:FutureBuilder<List<List<Map<String,Object?>>>>(future:data,builder:(context,s){if(s.hasError)return Center(child:Text('${s.error}'));if(!s.hasData)return const Center(child:CircularProgressIndicator());final groups=s.data![0],profiles=s.data![1];return SafeArea(top:false,child:ListView(padding:const EdgeInsets.all(20),children:[
    const Text('Lernstoff'),
    choice('all','Alle Vokabeln'),
    for(final r in profiles) choice("p:${r['id']}","Lernprofil: ${r['name']}"),
    for(final book in groups.map((g)=>g['book'] as String).toSet()) ...[
      ListTile(leading:Icon(openBooks.contains(book)?Icons.expand_more:Icons.chevron_right),title:Text(book),subtitle:Text('${groups.where((g)=>g['book']==book).length} Units'),trailing:const Icon(Icons.book_outlined),onTap:busy?null:()=>setState((){if(!openBooks.add(book))openBooks.remove(book); })),
      if(openBooks.contains(book)) Padding(padding:const EdgeInsets.only(left:24),child:Column(children:[
        choice(bookKey(book),'Ganzes Buch'),
        for(final g in groups.where((g)=>g['book']==book)) choice(unitKey(g),g['unit'] as String),
      ])),
    ],
    const Divider(),
    const SizedBox(height:20),
    DropdownButtonFormField<String>(initialValue:mode,decoration:const InputDecoration(labelText:'Lernmodus'),items:['Karteikarten','Schriftlich'].map((v)=>DropdownMenuItem(value:v,child:Text(v))).toList(),onChanged:busy?null:(v)=>setState(()=>mode=v!)),
    const SizedBox(height:20),
    const Text('Sprachrichtung'),
    const SizedBox(height:8),
    SegmentedButton<String>(segments:[ButtonSegment(value:'EN → DE',label:Text('${widget.language.toUpperCase()} → DE')),ButtonSegment(value:'DE → EN',label:Text('DE → ${widget.language.toUpperCase()}'))],selected:{direction},onSelectionChanged:busy?null:(v)=>setState(()=>direction=v.first)),
    const Padding(padding:EdgeInsets.symmetric(vertical:16),child:Text('Endlos lernen: schwierige Wörter kommen häufiger. Du kannst jederzeit aufhören.')),
    FilledButton(onPressed:busy?null:()=>start(groups,profiles),child:const Text('Lernen starten'))]));}));
}
class Study extends StatefulWidget {
  final Database db;final String profile,mode,direction,label,language;final List<Map<String,Object?>> words;
  const Study({super.key,required this.db,required this.profile,required this.mode,required this.direction,required this.words,required this.label,this.language='en'});
  @override State<Study> createState()=>_StudyState();
}
class _StudyState extends State<Study>{
  int index=0,known=0,unsure=0,missed=0;bool revealed=false,busy=false,correct=false;final input=TextEditingController();
  final random=Random(); final recent=<int>[]; final retry=<int,int>{}; final watch=Stopwatch()..start(); bool finished=false, goalCelebrated=false;
  @override void initState(){super.initState();index=pick();goalCelebrated=goalReached;SpeechPrefs.load(widget.language).then((p){if(!mounted||finished)return;setState(()=>speech=p);if(!revealed&&p.autoQuestion) speakWord(false);});}
  SpeechPrefs? speech;
  final player=SpeechPlayer();
  Future<void> speakWord(bool answer) async {
    final prefs=speech;if(prefs==null||!prefs.enabled||finished)return;
    final foreign=(widget.direction=='EN → DE')!=answer;
    final word=widget.words[index][foreign?'en':'de'] as String;
    try{await player.speak(word,foreign,prefs);}catch(e){if(mounted&&!finished)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Sprachausgabe nicht verfügbar: $e')));}
  }
  Widget spokenText(String value,bool answer,TextStyle? style)=>Row(children:[Expanded(child:Text(value,textAlign:TextAlign.center,style:style)),if(speech?.enabled==true)IconButton(tooltip:'Vorlesen',icon:const Icon(Icons.volume_up),onPressed:()=>speakWord(answer))]);
  int pick(){
    return pickStudyWord(widget.words,recent,retry,known+unsure+missed,random,DateTime.now().millisecondsSinceEpoch);
  }
  void finish(){if(!busy){player.stop();watch.stop();setState(()=>finished=true);requestSync();}}
  @override void dispose(){player.stop();input.dispose();requestSync();super.dispose();}
  String normalize(String s)=>s.trim().toLowerCase().replaceAll(RegExp(r'\s+'),' ');
  Future<void> rate(int rating) async {if(busy)return;player.stop();setState(()=>busy=true);final w=widget.words[index];final streak=rating==2?(w['streak'] as int)+1:0;final days=[1,2,4,7,14,30];final delay=rating==2?Duration(days:days[(streak-1).clamp(0,5).toInt()]):Duration(minutes:rating==1?30:5);try{await widget.db.insert('progress',{'word':w['id'],'profile':widget.profile,'direction':widget.direction,'mode':widget.mode,'streak':streak,'due':DateTime.now().add(delay).millisecondsSinceEpoch,'attempts':(w['attempts'] as int)+1,'correct':(w['correct'] as int)+(rating==2?1:0),'last_rating':rating},conflictAlgorithm:ConflictAlgorithm.replace);if(!mounted)return;setState((){if(rating==2){known++;}else if(rating==1){unsure++;}else{missed++;}w['streak']=streak;w['attempts']=(w['attempts'] as int)+1;w['correct']=(w['correct'] as int)+(rating==2?1:0);w['last_rating']=rating;w['due']=DateTime.now().add(delay).millisecondsSinceEpoch;retry.remove(index);if(rating!=2)retry[index]=known+unsure+missed+3;recent.add(index);while(recent.length>min(20,widget.words.length-1)){recent.removeAt(0);}index=pick();revealed=false;busy=false;input.clear();});if(goalReached&&!goalCelebrated){goalCelebrated=true;await celebrateGoal();}if(mounted&&!finished&&speech?.autoQuestion==true)speakWord(false);}catch(e){if(mounted){setState(()=>busy=false);ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Speichern fehlgeschlagen: $e')));}}}
  int masteryStatus(Map<String,Object?> w) {
    if ((w['attempts'] as int)==0) return 3;
    if ((w['streak'] as int)>=3) return 0;
    return w['last_rating']==0 ? 2 : 1;
  }
  List<int> get masteryCounts {
    final c=[0,0,0,0];
    for(final w in widget.words){c[masteryStatus(w)]++;}
    return c;
  }
  bool get goalReached => widget.words.isNotEmpty && masteryCounts[0]==widget.words.length;
  Future<void> celebrateGoal() async {
    final stop=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
      title:const Text('🎉 Lernziel erreicht!'),
      content:Column(mainAxisSize:MainAxisSize.min,children:[
        TweenAnimationBuilder<double>(tween:Tween(begin:0.2,end:1.0),duration:const Duration(milliseconds:800),curve:Curves.elasticOut,builder:(context,v,child)=>Transform.scale(scale:v,child:child),child:const Text('🎊🏆🎊',style:TextStyle(fontSize:42))),
        const SizedBox(height:12),const Text('Du beherrschst 100 % deiner ausgewählten Vokabeln sicher. Super gemacht!',textAlign:TextAlign.center),
      ]),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Weiterlernen')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Für heute fertig'))],
    ));
    if(mounted&&stop==true)finish();
  }
  Widget masteryPanel(){
    final c=masteryCounts,total=widget.words.length;
    final percent=100*c[0]~/total;
    const palette=[Color(0xff22a06b),Color(0xffeab308),Color(0xffef6464),Color(0xffa1a1aa)];
    const emoji=['😎','🤔','😵','🆕'];
    const names=['Sicher','Unsicher','Schwierig','Offen'];
    final message=percent==100?'🏆 Alles gemeistert!':percent>=90?'🔥 Gleich geschafft!':percent>=75?'🔥 Fast geschafft!':percent>=50?'💪 Auf einem guten Weg!':percent>=25?'🚀 Weiter so!':'🌱 Du legst gerade los!';
    return Card(margin:const EdgeInsets.fromLTRB(12,4,12,4),child:Padding(padding:const EdgeInsets.all(10),child:Column(mainAxisSize:MainAxisSize.min,children:[
      Row(children:[Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text(message,style:const TextStyle(fontWeight:FontWeight.bold)),Text('${c[0]} von $total sicher · Ziel 100 %',style:const TextStyle(fontSize:12))])),SizedBox(width:48,height:48,child:Stack(alignment:Alignment.center,children:[CircularProgressIndicator(value:c[0]/total,color:palette[0],backgroundColor:palette[3].withAlpha(70)),Text('$percent%',style:const TextStyle(fontSize:12,fontWeight:FontWeight.bold))]))]),
      const SizedBox(height:6),SizedBox(height:12,child:Stack(children:[ClipRRect(borderRadius:BorderRadius.circular(6),child:Row(children:[for(int i=0;i<4;i++)if(c[i]>0)Expanded(flex:c[i],child:Container(color:palette[i]))])),Align(alignment:Alignment.centerRight,child:Container(width:2,height:12,color:Theme.of(context).colorScheme.onSurface))])),
      const SizedBox(height:6),Row(children:[for(int i=0;i<4;i++)Expanded(child:Column(children:[Text('${emoji[i]} ${c[i]}',style:const TextStyle(fontWeight:FontWeight.bold)),FittedBox(fit:BoxFit.scaleDown,child:Text(names[i],style:const TextStyle(fontSize:11)))]))]),
    ])));
  }
  Widget ratingButton(int rating,String emoji,String label,Color bg,Color fg){
    return FilledButton(
      onPressed:busy?null:()=>rate(rating),
      style:FilledButton.styleFrom(
        backgroundColor:bg,foregroundColor:fg,
        disabledBackgroundColor:bg.withAlpha(100),disabledForegroundColor:fg.withAlpha(140),
        minimumSize:const Size(0,120),padding:const EdgeInsets.symmetric(horizontal:4,vertical:12),
        shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(20)),
        side:BorderSide(color:fg.withAlpha(65)),
      ),
      child:Column(mainAxisSize:MainAxisSize.min,children:[
        ExcludeSemantics(child:Text(emoji,style:const TextStyle(fontSize:32))),
        const SizedBox(height:8),
        Text(label,textAlign:TextAlign.center,style:const TextStyle(fontSize:14,fontWeight:FontWeight.w700)),
      ]),
    );
  }
  @override Widget build(BuildContext context){if(finished)return Scaffold(appBar:AppBar(title:const Text('Ergebnis')),body:Center(child:Column(mainAxisSize:MainAxisSize.min,children:[const Icon(Icons.emoji_events,size:64),Text('$known gewusst · $unsure unsicher · $missed falsch'),Text('${watch.elapsed.inMinutes} min · ${known+unsure+missed} Antworten'),const SizedBox(height:20),FilledButton(onPressed:()=>Navigator.pop(context),child:const Text('Fertig'))])));final w=widget.words[index];final en=widget.direction=='EN → DE';final question=w[en?'en':'de'] as String;final answer=w[en?'de':'en'] as String;final card=widget.mode=='Karteikarten';return Scaffold(appBar:AppBar(title:Text(widget.label),leading:IconButton(icon:const Icon(Icons.arrow_back),onPressed:busy?null:finish)),body:SafeArea(child:Column(children:[masteryPanel(),Expanded(child:ListView(padding:const EdgeInsets.all(20),children:[Text('${known+unsure+missed} abgefragt · $known richtig · $unsure unsicher · $missed falsch'),const SizedBox(height:24),Card(child:Padding(padding:const EdgeInsets.all(28),child:Column(children:[Text(en?'${languageName(widget.language)} → Deutsch':'Deutsch → ${languageName(widget.language)}'),const SizedBox(height:20),spokenText(question,false,Theme.of(context).textTheme.headlineMedium),if(revealed)...[const Divider(),spokenText(answer,true,Theme.of(context).textTheme.headlineSmall),if((w['example'] as String).isNotEmpty)Text(w['example'] as String)]]))),const SizedBox(height:20),if(!card&&!revealed)TextField(controller:input,decoration:const InputDecoration(labelText:'Deine Übersetzung',border:OutlineInputBorder())),if(!revealed)FilledButton(onPressed:(){setState((){correct=answer.split(';').any((a)=>normalize(a)==normalize(input.text));revealed=true;});if(speech?.autoAnswer==true)speakWord(true);},child:Text(card?'Lösung anzeigen':'Überprüfen')),if(revealed&&card)...[const Text('Wie gut hast du die Vokabel gewusst?',textAlign:TextAlign.center),const SizedBox(height:12),Row(crossAxisAlignment:CrossAxisAlignment.start,children:[Expanded(child:ratingButton(2,'😎','Gewusst',const Color(0xffdcfce7),const Color(0xff166534))),const SizedBox(width:8),Expanded(child:ratingButton(1,'🤔','Unsicher',const Color(0xfffef3c7),const Color(0xff92400e))),const SizedBox(width:8),Expanded(child:ratingButton(0,'😵','Nicht\ngewusst',const Color(0xfffee2e2),const Color(0xff991b1b)))])],if(revealed&&!card)...[TweenAnimationBuilder<double>(tween:Tween(begin:0.7,end:1),duration:const Duration(milliseconds:350),builder:(context,v,child)=>Transform.scale(scale:v,child:child),child:Text(correct?'Richtig! ✓':'Nicht richtig – vergleiche die Lösung.',textAlign:TextAlign.center,style:TextStyle(fontSize:20,color:correct?const Color(0xff26785d):Theme.of(context).colorScheme.error))),FilledButton(onPressed:busy?null:()=>rate(correct?2:0),child:const Text('Weiter'))],const SizedBox(height:20),OutlinedButton.icon(onPressed:busy?null:finish,icon:const Icon(Icons.stop),label:const Text('Lernen beenden'))]))])));}
}
