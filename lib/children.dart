import 'package:flutter/material.dart';
import 'package:sqflite/sqflite.dart';
import 'progress_view.dart';
import 'languages.dart';
import 'wifi_sync.dart';
import 'dart:async';
Future<void> createChildren(Database db) => db.execute('CREATE TABLE children(uid TEXT PRIMARY KEY, name TEXT NOT NULL)');
Future<String> childName(Database db,String id) async {
 if(id=='Beide')return 'Alle Kinder';
 final rows=await db.query('children',where:'uid=?',whereArgs:[id]);
 return rows.isEmpty?'Unbekannt':rows.first['name'] as String;
}
class ChildrenPage extends StatefulWidget {
 final Database db;
 const ChildrenPage({super.key,required this.db});
 @override State<ChildrenPage> createState()=>_ChildrenPageState();
}
class _ChildrenPageState extends State<ChildrenPage>{
 Timer? refreshTimer;
 @override void initState(){super.initState();refreshTimer=Timer.periodic(const Duration(seconds:15),(_){if(mounted)setState((){});});}
 @override void dispose(){refreshTimer?.cancel();super.dispose();}
 Future<void> permissions(Map<String,Object?> row) async {
 final id=row['uid'] as String;
 final all=await listLanguages(widget.db);final selected=await allowedLanguages(widget.db,id);
 if(!mounted)return;
 final yes=await showDialog<bool>(context:context,builder:(c)=>StatefulBuilder(builder:(c,update)=>AlertDialog(title:Text('Lernsprachen: ${row['name']}'),content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[for(final l in all) CheckboxListTile(title:Text(l['name'] as String),value:selected.contains(l['code']),onChanged:(v)=>update((){if(v==true){selected.add(l['code'] as String);}else{selected.remove(l['code']);}}))])),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('Abbrechen')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('Speichern'))])));
 if(yes==true){await widget.db.transaction((t)=>saveLanguagePermissions(t,id,selected));if(mounted)setState((){});}
 }
 Future<void> edit(Map<String,Object?> row,bool remove) async {
 final controller=TextEditingController(text:row['name'] as String);
 final result=await showDialog<String>(context:context,builder:(c)=>AlertDialog(title:Text(remove?'Kind löschen?':'Kind umbenennen'),content:remove?const Text('Fortschritte und persönliche Lernprofile werden gelöscht.'):TextField(controller:controller,maxLength:80),actions:[TextButton(onPressed:()=>Navigator.pop(c),child:const Text('Abbrechen')),FilledButton(onPressed:()=>Navigator.pop(c,controller.text.trim()),child:Text(remove?'Löschen':'Speichern'))]));
 controller.dispose();if(result==null||result.isEmpty)return;
 final id=row['uid'];
 await widget.db.transaction((t) async {
 if(remove){await t.delete('child_languages',where:'uid=?',whereArgs:[id]);await t.delete('language_permissions',where:'uid=?',whereArgs:[id]);for(final table in ['progress','study_settings','appearance']){await t.delete(table,where:'profile=?',whereArgs:[id]);}await t.delete('learning_profiles',where:'owner=?',whereArgs:[id]);await t.delete('children',where:'uid=?',whereArgs:[id]);}
 else {await t.update('children',{'name':result},where:'uid=?',whereArgs:[id]);}
 });if(mounted)setState((){});
 }
 @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('Kinder verwalten')),body:FutureBuilder<List<Map<String,Object?>>>(future:widget.db.query('children',orderBy:'name'),builder:(c,s){if(s.hasError)return Center(child:Text('${s.error}'));if(!s.hasData)return const Center(child:CircularProgressIndicator());return ListView(children:[if(s.data!.isEmpty)const ListTile(title:Text('Noch keine Kinder registriert. Starte die WLAN-Synchronisierung.')),for(final r in s.data!) ListTile(title:Text(r['name'] as String),subtitle:FutureBuilder<String>(future:lastSyncLabel(r['uid'] as String,parent:true),builder:(c,s)=>Text(s.data??'')),onTap:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>ProgressView(db:widget.db,profile:r['uid'] as String))),trailing:PopupMenuButton<String>(onSelected:(v){if(v=='languages'){permissions(r);}else{edit(r,v=='delete');}},itemBuilder:(_)=>const [PopupMenuItem(value:'languages',child:Text('Lernsprachen freigeben')),PopupMenuItem(value:'rename',child:Text('Umbenennen')),PopupMenuItem(value:'delete',child:Text('Löschen'))]))]);}));
}
