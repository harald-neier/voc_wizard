import 'package:flutter/material.dart';
import 'package:sqflite/sqflite.dart';
import 'learning_profiles.dart';
import 'children.dart';
import 'languages.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

const labels=['Sicher','In Arbeit','Unsicher','Ungeübt'];
const colors=[Color(0xff69b69b),Color(0xffefbd65),Color(0xffdf8494),Color(0xffcbd0d9)];
int status(Map<String,Object?> w){
  if(w['attempts']==0)return 3;
  final need=learningWeight({...w,'priority':1.0},DateTime.now().millisecondsSinceEpoch);
  return need<=1?0:need<6?1:2;
}
List<int> counts(List<Map<String,Object?>> rows)=>List.generate(4,(i)=>rows.where((w)=>status(w)==i).length);
int sumField(List<Map<String,Object?>> rows,String key)=>rows.fold<int>(0,(n,w)=>n+(w[key] as int));
Widget summary(List<Map<String,Object?>> rows){
  final c=counts(rows);final total=rows.length;final a=sumField(rows,'attempts'),r=sumField(rows,'correct');
  return Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text('$total Vokabeln · ${total==0?0:(100*c[0]/total).round()} % sicher'),const SizedBox(height:6),if(total>0) ClipRRect(borderRadius:BorderRadius.circular(8),child:Row(children:[for(int i=0;i<4;i++)if(c[i]>0)Expanded(flex:c[i],child:Container(height:12,color:colors[i]))])),const SizedBox(height:5),Text(List.generate(4,(i)=>'${c[i]} ${labels[i]}').join(' · '),style:const TextStyle(fontSize:12)),Text('$a Abfragen · $r richtig${a==0?'':' (${(100*r/a).round()} %)'}',style:const TextStyle(fontSize:12))]);
}
class ProgressView extends StatefulWidget {
  final Database db;final String profile;final String? initialLanguage;
  const ProgressView({super.key,required this.db,required this.profile,this.initialLanguage});
  @override State<ProgressView> createState()=>_ProgressViewState();
}
class _ProgressViewState extends State<ProgressView>{
  String mode='Schriftlich',direction='DE → EN',selection='all',language='en';
 List<Map<String,Object?>> languages=[];
 bool initialized=false;
  late Future<List<List<Map<String,Object?>>>> data;
  @override void initState(){super.initState();data=load();}
  Future<List<List<Map<String,Object?>>>> load() async {
    final allowed=await allowedLanguages(widget.db,widget.profile);
    final all=await listLanguages(widget.db);languages=all.where((l)=>allowed.contains(l['code'])).toList();
    if(!initialized){language=widget.initialLanguage??await const FlutterSecureStorage().read(key:'feedback_language_${widget.profile}')??'en';initialized=true;}
    if(!languages.any((l)=>l['code']==language))language=languages.isEmpty?'':languages.first['code'] as String;
    final profiles=await widget.db.query('learning_profiles',where:'(owner=? OR owner=?) AND id IN (SELECT lu.profile_id FROM learning_units lu JOIN books b ON b.name=lu.book WHERE b.language=?)',whereArgs:[widget.profile,'Beide',language],orderBy:'name COLLATE NOCASE');
    if(selection!='all'&&!profiles.any((p)=>'${p['id']}'==selection))selection='all';
    final rows=(await widget.db.rawQuery('SELECT w.*, COALESCE(pr.streak,0) AS streak, COALESCE(pr.due,0) AS due, COALESCE(pr.attempts,0) AS attempts, COALESCE(pr.correct,0) AS correct, pr.last_rating FROM words w LEFT JOIN progress pr ON w.id=pr.word AND pr.profile=? AND pr.direction=? AND pr.mode=? JOIN books b ON b.name=w.book WHERE b.language=?',[widget.profile,direction,mode,language])).toList();
    rows.sort(compareGroups);
    if(selection!='all'){
      final units=await widget.db.query('learning_units',where:'profile_id=?',whereArgs:[int.parse(selection)]);
      final keys=units.map((u)=>(u['book'],u['unit'])).toSet();rows.removeWhere((w)=>!keys.contains((w['book'],w['unit'])));
    }
    return [profiles,rows];
  }
  void change(VoidCallback f){setState((){f();data=load();});}
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:FutureBuilder<String>(future:childName(widget.db,widget.profile),builder:(c,s)=>Text('Fortschritt: ${s.data??''}'))),body:FutureBuilder<List<List<Map<String,Object?>>>>(future:data,builder:(context,s){
    if(s.connectionState!=ConnectionState.done)return const Center(child:CircularProgressIndicator());if(s.hasError)return Center(child:Text('${s.error}'));if(!s.hasData)return const Center(child:CircularProgressIndicator());
    final profiles=s.data![0],rows=s.data![1];final books=rows.map((w)=>w['book'] as String).toSet();
    return ListView(padding:const EdgeInsets.all(16),children:[
      if(languages.length>1) Padding(padding:const EdgeInsets.only(bottom:16),child:DropdownButtonFormField<String>(key:ValueKey(language),initialValue:language,decoration:const InputDecoration(labelText:'Lernsprache'),items:[for(final l in languages)DropdownMenuItem(value:l['code'] as String,child:Text(l['name'] as String))],onChanged:(v){if(v!=null){const FlutterSecureStorage().write(key:'feedback_language_${widget.profile}',value:v);change((){language=v;selection='all';});}})),
      if(languages.isEmpty) const ListTile(title:Text('Keine Lernsprache freigegeben.')),
      if(languages.isNotEmpty) DropdownButtonFormField<String>(key:ValueKey(selection),initialValue:selection,isExpanded:true,decoration:const InputDecoration(labelText:'Lernstoff'),items:[const DropdownMenuItem(value:'all',child:Text('Alle Vokabeln')),for(final p in profiles)DropdownMenuItem(value:'${p['id']}',child:Text('${p['name']}'))],onChanged:(v)=>change(()=>selection=v!)),
      if(languages.isNotEmpty) const SizedBox(height:16),if(languages.isNotEmpty) SegmentedButton<String>(segments:const [ButtonSegment(value:'Karteikarten',label:Text('Mündlich')),ButtonSegment(value:'Schriftlich',label:Text('Schriftlich'))],selected:{mode},onSelectionChanged:(v)=>change(()=>mode=v.first)),
      if(languages.isNotEmpty) const SizedBox(height:16),if(languages.isNotEmpty) SegmentedButton<String>(segments:[ButtonSegment(value:'DE → EN',label:Text('DE → ${language.toUpperCase()}')),ButtonSegment(value:'EN → DE',label:Text('${language.toUpperCase()} → DE'))],selected:{direction},onSelectionChanged:(v)=>change(()=>direction=v.first)),
      if(languages.isNotEmpty) Card(child:Padding(padding:const EdgeInsets.all(16),child:summary(rows))),
      for(final book in books) Card(child:ExpansionTile(title:Text(book),subtitle:summary(rows.where((w)=>w['book']==book).toList()),children:[for(final unit in rows.where((w)=>w['book']==book).map((w)=>w['unit'] as String).toSet()) ListTile(title:Text(unit),subtitle:summary(rows.where((w)=>w['book']==book&&w['unit']==unit).toList()),trailing:const Icon(Icons.chevron_right),onTap:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>UnitProgress(title:'$book / $unit',mode:mode,direction:direction.replaceAll('EN',language.toUpperCase()),rows:rows.where((w)=>w['book']==book&&w['unit']==unit).toList()))))])),
    ]);
  }));
}
class UnitProgress extends StatefulWidget{
  final String title,mode,direction;final List<Map<String,Object?>> rows;
  const UnitProgress({super.key,required this.title,required this.mode,required this.direction,required this.rows});
  @override State<UnitProgress> createState()=>_UnitProgressState();
}
class _UnitProgressState extends State<UnitProgress>{
  bool difficult=true;
  @override Widget build(BuildContext context){final rows=widget.rows.toList();if(difficult)rows.sort((a,b)=>learningWeight({...b,'priority':1.0},DateTime.now().millisecondsSinceEpoch).compareTo(learningWeight({...a,'priority':1.0},DateTime.now().millisecondsSinceEpoch)));else{rows.sort((a,b)=>naturalCompare(a['en'] as String,b['en'] as String));}
    return Scaffold(appBar:AppBar(title:Text(widget.title)),body:ListView(padding:const EdgeInsets.all(16),children:[Text('${widget.mode} · ${widget.direction}'),Card(child:Padding(padding:const EdgeInsets.all(16),child:summary(rows))),SwitchListTile(title:const Text('Schwierige Wörter zuerst'),value:difficult,onChanged:(v)=>setState(()=>difficult=v)),for(final w in rows)Card(child:ListTile(title:Text('${w['en']}'),subtitle:Text('${w['de']}\n${w['correct']} richtig / ${w['attempts']} Abfragen'),trailing:Text(labels[status(w)],style:TextStyle(color:status(w)==2?const Color(0xffa52f52):const Color(0xff51376c))))) ]));
  }
}
