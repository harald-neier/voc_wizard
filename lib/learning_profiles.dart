import 'package:flutter/material.dart';
import 'children.dart';
import 'languages.dart';
import 'package:sqflite/sqflite.dart';

Future<void> createLearningProfiles(Database db) async {
  await db.execute('ALTER TABLE progress ADD COLUMN last_rating INTEGER');
  await db.execute('CREATE TABLE learning_profiles(id INTEGER PRIMARY KEY, name TEXT NOT NULL, owner TEXT NOT NULL)');
  await db.execute('CREATE TABLE learning_units(profile_id INTEGER NOT NULL REFERENCES learning_profiles(id) ON DELETE CASCADE, book TEXT NOT NULL, unit TEXT NOT NULL, priority REAL NOT NULL, PRIMARY KEY(profile_id,book,unit))');
}
int naturalCompare(String a,String b){
  final x=RegExp(r'\d+|\D+').allMatches(a.toLowerCase()).map((m)=>m.group(0)!).toList();
  final y=RegExp(r'\d+|\D+').allMatches(b.toLowerCase()).map((m)=>m.group(0)!).toList();
  for(int i=0;i<x.length&&i<y.length;i++){final n=int.tryParse(x[i]),m=int.tryParse(y[i]);final c=n!=null&&m!=null?n.compareTo(m):x[i].compareTo(y[i]);if(c!=0)return c;}
  return x.length.compareTo(y.length);
}
int compareGroups(Map<String,Object?> a,Map<String,Object?> b){final c=naturalCompare(a['book'] as String,b['book'] as String);return c==0?naturalCompare(a['unit'] as String,b['unit'] as String):c;}
double learningWeight(Map<String,Object?> w,int now){
  final attempts=w['attempts'] as int, streak=w['streak'] as int, due=w['due'] as int;
  final rating=w['last_rating'];
  double need=attempts==0?8:streak==0?(rating==1?6:10):streak==1?3:streak<4?1:0.3;
  if(attempts>0&&streak>0&&now>due){final overdue=(now-due)/86400000;if(overdue>=1)need=(need*(1+overdue/7)).clamp(0.3,8).toDouble();}
  return need*(w['priority'] as num).toDouble();
}
final priorityLabels={0.5:'Niedrig (0,5×)',1.0:'Normal (1×)',2.0:'Hoch (2×)',4.0:'Sehr hoch (4×)'};
class LearningProfiles extends StatefulWidget {
  final Database db; const LearningProfiles({super.key,required this.db});
  @override State<LearningProfiles> createState()=>_LearningProfilesState();
}
class _LearningProfilesState extends State<LearningProfiles>{
  late Future<List<Map<String,Object?>>> data;
  @override void initState(){super.initState();refresh();}
  void refresh(){data=widget.db.rawQuery('SELECT p.*, (SELECT COUNT(*) FROM learning_units u WHERE u.profile_id=p.id) AS count FROM learning_profiles p ORDER BY name COLLATE NOCASE');}
  Future<void> edit([Map<String,Object?>? row]) async {await Navigator.push(context,MaterialPageRoute(builder:(_)=>ProfileEditor(db:widget.db,row:row)));if(mounted)setState(refresh);}
  Future<void> remove(Map<String,Object?> row) async {
    final yes=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(title:Text("${row['name']} löschen?"),content:const Text('Vokabeln und Lernfortschritte bleiben erhalten.'),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('Abbrechen')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('Löschen'))]));
    if(yes==true){await widget.db.delete('learning_profiles',where:'id=?',whereArgs:[row['id']]);if(mounted)setState(refresh);}
  }
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('Lernprofile verwalten')),floatingActionButton:FloatingActionButton.extended(onPressed:()=>edit(),icon:const Icon(Icons.add),label:const Text('Lernprofil')),body:FutureBuilder<List<Map<String,Object?>>>(future:data,builder:(c,s){if(s.hasError)return Center(child:Text('${s.error}'));if(!s.hasData)return const Center(child:CircularProgressIndicator());return ListView(padding:const EdgeInsets.only(bottom:90),children:[if(s.data!.isEmpty)const ListTile(title:Text('Noch keine Lernprofile.')),for(final r in s.data!) ListTile(leading:const Icon(Icons.school),title:Text(r['name'] as String),subtitle:FutureBuilder<String>(future:childName(widget.db,r['owner'] as String),builder:(c,s)=>Text("${s.data??''} · ${r['count']} Units")),onTap:()=>edit(r),trailing:IconButton(icon:const Icon(Icons.delete_outline),onPressed:()=>remove(r)))]);}));
}
class ProfileEditor extends StatefulWidget{
  final Database db;final Map<String,Object?>? row;const ProfileEditor({super.key,required this.db,this.row});
  @override State<ProfileEditor> createState()=>_ProfileEditorState();
}
class _ProfileEditorState extends State<ProfileEditor>{
  late final TextEditingController name;late String owner;late final Future<List<Map<String,Object?>>> data;
  List<Map<String,Object?>> children=[], languages=[];
  final selected=<(String,String)>{};final weights=<(String,String),double>{};final bulk=<String,double>{};bool busy=false;
  @override void initState(){super.initState();name=TextEditingController(text:widget.row?['name'] as String? ?? '');owner=widget.row?['owner'] as String? ?? 'Beide';data=load();}
  Future<List<Map<String,Object?>>> load() async {
    children=await widget.db.query('children',orderBy:'name');languages=await listLanguages(widget.db);
    final rows=(await widget.db.rawQuery('SELECT u.book,u.name AS unit,b.language,(SELECT COUNT(*) FROM words w WHERE w.book=u.book AND w.unit=u.name) AS count FROM units u JOIN books b ON b.name=u.book')).toList();rows.sort(compareGroups);
    if(widget.row!=null){for(final r in await widget.db.query('learning_units',where:'profile_id=?',whereArgs:[widget.row!['id']])){final k=(r['book'] as String,r['unit'] as String);selected.add(k);weights[k]=(r['priority'] as num).toDouble();}}
    return rows;
  }
  @override void dispose(){name.dispose();super.dispose();}
  Future<void> save() async {
    if(name.text.trim().isEmpty||selected.isEmpty){ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Bitte Namen und mindestens eine Unit auswählen.')));return;}
    setState(()=>busy=true);
    try{await widget.db.transaction((t) async {final values={'name':name.text.trim(),'owner':owner};final int id;if(widget.row==null){id=await t.insert('learning_profiles',values);}else{id=widget.row!['id'] as int;await t.update('learning_profiles',values,where:'id=?',whereArgs:[id]);await t.delete('learning_units',where:'profile_id=?',whereArgs:[id]);}for(final k in selected){await t.insert('learning_units',{'profile_id':id,'book':k.$1,'unit':k.$2,'priority':weights[k]??1.0});}});if(mounted)Navigator.pop(context);}catch(e){if(mounted){setState(()=>busy=false);ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Speichern fehlgeschlagen: $e')));}}
  }
  Widget priority(double value,ValueChanged<double>? change)=>DropdownButton<double>(value:value,items:priorityLabels.entries.map((e)=>DropdownMenuItem(value:e.key,child:Text(e.value))).toList(),onChanged:change==null?null:(v)=>change(v!));
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('Lernprofil bearbeiten')),body:FutureBuilder<List<Map<String,Object?>>>(future:data,builder:(c,s){if(s.hasError)return Center(child:Text('${s.error}'));if(!s.hasData)return const Center(child:CircularProgressIndicator());final rows=s.data!;final books=rows.map((r)=>r['book'] as String).toSet();return ListView(padding:const EdgeInsets.all(16),children:[TextField(controller:name,enabled:!busy,decoration:const InputDecoration(labelText:'Profilname')),const SizedBox(height:20),DropdownButtonFormField<String>(initialValue:owner,decoration:const InputDecoration(labelText:'Verfügbar für'),items:[const DropdownMenuItem(value:'Beide',child:Text('Alle Kinder')),for(final r in children) DropdownMenuItem(value:r['uid'] as String,child:Text(r['name'] as String))],onChanged:busy?null:(v)=>setState(()=>owner=v!)),for(final lang in languages) if(rows.any((r)=>r['language']==lang['code'])) ...[Padding(padding:const EdgeInsets.only(top:20,bottom:8),child:Text(lang['name'] as String,style:Theme.of(context).textTheme.titleLarge)),for(final book in books.where((b)=>rows.any((r)=>r['book']==b&&r['language']==lang['code']))) bookTile(book,rows.where((r)=>r['book']==book).toList())],Text('${selected.length} Units ausgewählt'),FilledButton(onPressed:busy?null:save,child:const Text('Speichern'))]);}));
  Widget bookTile(String book,List<Map<String,Object?>> rows){final keys=rows.map((r)=>(book,r['unit'] as String)).toList();final all=keys.every(selected.contains);return ExpansionTile(key:PageStorageKey(book),title:Text(book),subtitle:Text('${keys.where(selected.contains).length} / ${keys.length} Units'),children:[CheckboxListTile(title:const Text('Alle Units auswählen'),value:all,onChanged:busy?null:(v)=>setState((){if(v==true){selected.addAll(keys);}else{selected.removeAll(keys);}})),Wrap(crossAxisAlignment:WrapCrossAlignment.center,spacing:8,children:[const Text('Buch-Priorität:'),priority(bulk[book]??1.0,busy?null:(v)=>setState(()=>bulk[book]=v)),OutlinedButton(onPressed:busy?null:()=>setState((){for(final k in keys){weights[k]=bulk[book]??1.0;}}),child:const Text('Übernehmen'))]),for(final k in keys) Row(children:[Expanded(child:CheckboxListTile(contentPadding:EdgeInsets.zero,title:Text(k.$2),value:selected.contains(k),onChanged:busy?null:(v)=>setState((){if(v==true){selected.add(k);}else{selected.remove(k);}}))),priority(weights[k]??1.0,busy||!selected.contains(k)?null:(v)=>setState(()=>weights[k]=v))])]);}
}
