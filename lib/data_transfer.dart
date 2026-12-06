import 'languages.dart';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:sqflite/sqflite.dart';
import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

const catalogTables=['languages','books','units','words','learning_profiles','learning_units'];
const backupTables=[...catalogTables,'progress','study_settings','appearance','children','language_permissions','child_languages'];
const columns=<String,List<String>>{
 'languages':['code','name'], 'language_permissions':['uid'], 'child_languages':['uid','code'], 'children':['uid','name'], 'books':['name','language'], 'units':['book','name'], 'words':['id','book','unit','en','de','example'],
 'learning_profiles':['id','name','owner'], 'learning_units':['profile_id','book','unit','priority'],
 'progress':['word','profile','direction','mode','streak','due','attempts','correct','last_rating'],
 'study_settings':['profile','selection','mode','direction'], 'appearance':['profile','design']};
String identity(Map<String,Object?> w)=>jsonEncode([w['book'],w['unit'],w['en'],w['de']]);
Future<void> clearLibrary(Transaction t) async {for(final table in ['progress','learning_units','learning_profiles','words','units','books','study_settings']){await t.delete(table);}}
Future<Map<String,List<Map<String,Object?>>>> readTransfer(String source,bool backup) async {
 final raw=jsonDecode(source); final kind=backup?'backup':'learning';
 if(raw is! Map || raw['format']!='voc-wizard' || ![1,2,catalogFormatVersion].contains(raw['version']) || raw['kind']!=kind || raw['tables'] is! Map)throw const FormatException('Falscher Dateityp oder unbekannte Version.');
 final tables=backup?backupTables:catalogTables; final result=<String,List<Map<String,Object?>>>{};
 for(final table in tables){final rows=raw['tables'][table] ?? ((raw['version'] as int)<3 && ['languages','language_permissions','child_languages'].contains(table)?[]:null);if(rows is! List)throw FormatException('Tabelle fehlt: $table');result[table]=rows.map<Map<String,Object?>>((r){if(r is Map && table=='books' && raw['version']==1 && !r.containsKey('language'))r={...r,'language':defaultForeignLanguage};if(r is! Map || r.length!=columns[table]!.length || !columns[table]!.every(r.containsKey))throw FormatException('Ungültige Spalten: $table');final m=Map<String,Object?>.from(r);for(final e in m.entries){final k=e.key,v=e.value;if((k=='language'||k=='code')&&!validLanguageCode(v))throw const FormatException('Ungültiger Sprachcode');if(k=='priority'){if(v is! num || ![0.5,1,2,4].contains(v))throw const FormatException('Ungültige Priorität');}else if(['id','profile_id','word','streak','due','attempts','correct','last_rating'].contains(k)){if(v is! int && !(k=='last_rating'&&v==null))throw FormatException('Ungültige Zahl: $k');}else if(v is! String){throw FormatException('Ungültiger Text: $k');}}return m;}).toList();}
 final books=result['books']!.map((r)=>r['name']).toSet();final units=result['units']!.map((r)=>(r['book'],r['name'])).toSet();final ids=result['words']!.map((r)=>r['id']).toSet();final profiles=result['learning_profiles']!.map((r)=>r['id']).toSet();
 if(result['units']!.any((r)=>!books.contains(r['book']))||result['words']!.any((r)=>!units.contains((r['book'],r['unit'])))||result['learning_units']!.any((r)=>!profiles.contains(r['profile_id'])||!units.contains((r['book'],r['unit']))))throw const FormatException('Ungültige Katalogreferenzen');
 if(backup&&result['progress']!.any((r)=>!ids.contains(r['word'])))throw const FormatException('Ungültige Fortschrittsreferenzen');
 if(backup){final children=result['children']!.map((r)=>r['uid']).toSet();final permissions=result['language_permissions']!.map((r)=>r['uid']).toSet();if(!children.containsAll(permissions)||result['child_languages']!.any((r)=>!permissions.contains(r['uid'])))throw const FormatException('Ungültige Sprachfreigaben');}
 return result;
}
class DataTransfer extends StatefulWidget {
 final Database db;const DataTransfer({super.key,required this.db});
 @override State<DataTransfer> createState()=>_DataTransferState();
}
class _DataTransferState extends State<DataTransfer>{
 bool busy=false;
 void msg(String s){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(s)));}
 Future<void> run(Future<void> Function() action) async {if(busy)return;setState(()=>busy=true);try{await action();}catch(e){msg('Aktion fehlgeschlagen: $e');}finally{if(mounted)setState(()=>busy=false);}}
 Future<void> save(bool backup) async {
 final tables=await widget.db.transaction((t) async=>{for(final table in backup?backupTables:catalogTables)table:await t.query(table)});
 final bytes=utf8.encode(jsonEncode({'format':'voc-wizard','version':catalogFormatVersion,'kind':backup?'backup':'learning','tables':tables}));
 final ext=backup?'vwb':'vwp';final name='voc_wizard_${DateTime.now().millisecondsSinceEpoch}.$ext';
 if(!mounted)return;final share=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(title:Text(backup?'Datensicherung exportieren':'Lernpaket exportieren'),actions:[TextButton(onPressed:()=>Navigator.pop(c),child:const Text('Abbrechen')),TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('Speichern')),if(!Platform.isLinux) FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('Teilen'))]));if(share==null)return;
 if(share){final dir=await getTemporaryDirectory();final f=await File('${dir.path}/$name').writeAsBytes(bytes);await Share.shareXFiles([XFile(f.path,mimeType:'application/octet-stream')]);}else{final path=await FilePicker.platform.saveFile(fileName:name,bytes:bytes,type:FileType.custom,allowedExtensions:[ext]);if(path!=null){if(Platform.isWindows || Platform.isLinux || Platform.isMacOS)await File(path).writeAsBytes(bytes);msg('Datei gespeichert.');}}
 }
 Future<void> restore(bool backup) async {
 final picked=await FilePicker.platform.pickFiles(type:FileType.any,withData:true);if(picked==null)return;final f=picked.files.single;final data=await readTransfer(utf8.decode(f.bytes??await File(f.path!).readAsBytes()),backup);
 if(!mounted)return;final yes=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(title:Text(backup?'Sicherung wiederherstellen?':'Lernpaket übernehmen?'),content:Text('${data['words']!.length} Vokabeln, ${data['learning_profiles']!.length} Lernprofile.\n\n${backup?'Alle bisherigen Daten werden durch die Sicherung ersetzt.':'Neue Wörter werden ergänzt, vorhandene Wörter aktualisiert. Lernprofile gleichen Namens und Besitzers werden aktualisiert. Lokale Wörter und Lernfortschritte bleiben erhalten.'}'),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('Abbrechen')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('Übernehmen'))]));if(yes!=true)return;
 await widget.db.transaction((t) async {
 if(backup){await clearLibrary(t);await t.delete('appearance');await t.delete('child_languages');await t.delete('language_permissions');await t.delete('languages');await t.delete('sync_confirmed');await t.delete('children');for(final table in backupTables){for(final row in data[table]!){await t.insert(table,row,conflictAlgorithm:table=='books'||table=='units'?ConflictAlgorithm.ignore:ConflictAlgorithm.abort);}}await createLanguages(t);}
 else {
 await mergeCatalog(t,data);
 }
 });msg(backup?'Sicherung wiederhergestellt. App bitte neu starten, um Designs neu zu laden.':'Lernpaket übernommen.');
 }
 @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('Lernpakete & Sicherung')),body:SafeArea(child:ListView(padding:const EdgeInsets.all(20),children:[const Text('Lernpakete übertragen Vokabeln, Bücher, Units und Lernprofile ohne persönliche Fortschritte.'),const SizedBox(height:16),FilledButton.icon(onPressed:busy?null:()=>run(()=>save(false)),icon:const Icon(Icons.upload_file),label:const Text('Lernpaket exportieren')),const SizedBox(height:12),OutlinedButton.icon(onPressed:busy?null:()=>run(()=>restore(false)),icon:const Icon(Icons.download),label:const Text('Lernpaket importieren')),const Divider(height:40),const Text('Vollständige Sicherung inklusive Fortschritten, Lerneinstellungen und Designs.'),const SizedBox(height:16),FilledButton.icon(onPressed:busy?null:()=>run(()=>save(true)),icon:const Icon(Icons.backup),label:const Text('Datensicherung erstellen')),const SizedBox(height:12),OutlinedButton.icon(onPressed:busy?null:()=>run(()=>restore(true)),icon:const Icon(Icons.restore),label:const Text('Datensicherung wiederherstellen')),if(busy)const LinearProgressIndicator()])));
}

Future<void> mergeCatalog(Transaction t,Map<String,List<Map<String,Object?>>> data) async {
 for(final row in data['languages']!){await t.insert('languages',row,conflictAlgorithm:ConflictAlgorithm.replace);}
 for(final row in data['books']!){
  final existing=await t.query('books',where:'name=?',whereArgs:[row['name']]);
  if(existing.isNotEmpty && existing.first['language']!=row['language'])throw const FormatException('Buchname bereits einer anderen Sprache zugeordnet');
  await t.insert('books',row,conflictAlgorithm:ConflictAlgorithm.ignore);
 }
 for(final row in data['units']!){await t.insert('units',row,conflictAlgorithm:ConflictAlgorithm.ignore);}
 final existing=<String,int>{for(final w in await t.query('words'))identity(w):w['id'] as int};
 for(final w in data['words']!){final row=Map<String,Object?>.from(w)..remove('id');final key=identity(w);final id=existing[key];if(id==null){existing[key]=await t.insert('words',row);}else{await t.update('words',row,where:'id=?',whereArgs:[id]);}}
 final mapping=<int,int>{};for(final p in data['learning_profiles']!){final row=Map<String,Object?>.from(p)..remove('id');final found=await t.query('learning_profiles',where:'name=? AND owner=?',whereArgs:[p['name'],p['owner']],orderBy:'id',limit:1);final id=found.isEmpty?await t.insert('learning_profiles',row):found.first['id'] as int;mapping[p['id'] as int]=id;await t.delete('learning_units',where:'profile_id=?',whereArgs:[id]);}
 for(final u in data['learning_units']!){await t.insert('learning_units',{...u,'profile_id':mapping[u['profile_id']]},conflictAlgorithm:ConflictAlgorithm.replace);}
}
