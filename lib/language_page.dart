import 'package:flutter/material.dart';
import 'package:sqflite/sqflite.dart';
import 'languages.dart';

class LanguagePage extends StatefulWidget {
  final Database db;
  const LanguagePage({super.key,required this.db});
  @override State<LanguagePage> createState()=>_LanguagePageState();
}
class _LanguagePageState extends State<LanguagePage> {
  late Future<List<Map<String,Object?>>> data;
  @override void initState(){super.initState();data=listLanguages(widget.db);}
  void refresh(){if(mounted)setState((){data=listLanguages(widget.db);});}
  void message(String text){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(text)));}
  Future<void> edit([Map<String,Object?>? row]) async {
    String code=row?['code'] as String? ?? '', name=row?['name'] as String? ?? '';
    final key=GlobalKey<FormState>();
    final yes=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:Text(row==null?'Sprache hinzufügen':'Sprache bearbeiten'),content:Form(key:key,child:Column(mainAxisSize:MainAxisSize.min,children:[TextFormField(initialValue:code,enabled:row==null,decoration:const InputDecoration(labelText:'Sprachcode (z. B. it)'),onChanged:(v)=>code=v.trim().toLowerCase(),validator:(_)=>validLanguageCode(code)?null:'Ungültiger Sprachcode'),TextFormField(initialValue:name,decoration:const InputDecoration(labelText:'Name (z. B. Italienisch)'),onChanged:(v)=>name=v.trim(),validator:(_)=>name.isEmpty?'Name eingeben':null)])),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Abbrechen')),FilledButton(onPressed:(){if(key.currentState!.validate())Navigator.pop(ctx,true);},child:const Text('Speichern'))]));
    if(yes!=true)return;
    try{if(row==null&&(await listLanguages(widget.db)).any((r)=>r['code']==code))throw const FormatException('Sprache existiert bereits');await widget.db.insert('languages',{'code':code,'name':name},conflictAlgorithm:ConflictAlgorithm.replace);refresh();}catch(e){message('$e');}
  }
  Future<void> remove(String code) async {
    if(code=='en')return;
    final yes=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:const Text('Sprache löschen?'),content:const Text('Nur Sprachen ohne Bücher können gelöscht werden.'),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Abbrechen')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Löschen'))]));
    if(yes!=true)return;
    try{await widget.db.transaction((t) async {if((await t.query('books',where:'language=?',whereArgs:[code])).isNotEmpty)throw const FormatException('Sprache enthält noch Bücher.');await t.delete('child_languages',where:'code=?',whereArgs:[code]);await t.delete('languages',where:'code=?',whereArgs:[code]);});refresh();}catch(e){message('$e');}
  }
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('Sprachen verwalten')),floatingActionButton:FloatingActionButton.extended(onPressed:()=>edit(),icon:const Icon(Icons.add),label:const Text('Sprache')),body:FutureBuilder<List<Map<String,Object?>>>(future:data,builder:(ctx,s){if(s.hasError)return Center(child:Text('${s.error}'));if(!s.hasData)return const Center(child:CircularProgressIndicator());return ListView(children:[for(final r in s.data!)ListTile(leading:const Icon(Icons.language),title:Text(r['name'] as String),subtitle:Text(r['code'] as String),onTap:()=>edit(r),trailing:r['code']=='en'?null:IconButton(icon:const Icon(Icons.delete_outline),onPressed:()=>remove(r['code'] as String)))]);}));
}
