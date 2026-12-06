import 'dart:typed_data';
import 'languages.dart';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:share_plus/share_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

const fields = ['book','unit','en','de','example'];
const headers = ['Buch','Unit','Englisch','Deutsch','Beispielsatz'];
String encodeCsv(List<Map<String,Object?>> rows,{String language='en'}) {
  String quote(Object? v) => '"${(v ?? '').toString().replaceAll('"','""')}"';
  return '\uFEFF${[[headers[0],headers[1],languageName(language),headers[3],headers[4]].join(';'), ...rows.map((r)=>fields.map((f)=>quote(r[f])).join(';'))].join('\r\n')}\r\n';
}
List<List<String>> parseCsv(String text, String sep) {
  if(text.startsWith('\uFEFF')) text=text.substring(1);
  final rows=<List<String>>[]; var row=<String>[]; var cell=StringBuffer();
  var quoted=false; var closed=false;
  void field(){row.add(cell.toString());cell=StringBuffer();closed=false;}
  void line(){field();if(row.any((v)=>v.trim().isNotEmpty))rows.add(row);row=<String>[];}
  for(var i=0;i<text.length;i++) {
    final c=text[i];
    if(quoted){if(c=='"'){if(i+1<text.length&&text[i+1]=='"'){cell.write('"');i++;}else{quoted=false;closed=true;}}else{cell.write(c);}continue;}
    if(c==sep){field();continue;}
    if(c=='\r'||c=='\n'){if(c=='\r'&&i+1<text.length&&text[i+1]=='\n')i++;line();continue;}
    if(closed)throw const FormatException('Zeichen nach schließendem Anführungszeichen');
    if(c=='"'){if(cell.isNotEmpty)throw const FormatException('Unerwartetes Anführungszeichen');quoted=true;}else{cell.write(c);}
  }
  if(quoted)throw const FormatException('Nicht geschlossenes Anführungszeichen');
  if(cell.isNotEmpty||row.isNotEmpty||closed)line();return rows;
}
String wordKey(Map<String,Object?> r)=>jsonEncode(['book','unit','en','de'].map((f)=>r[f].toString().trim().toLowerCase().replaceAll(RegExp(r'\s+'),' ')).toList());
Future<void> exportWords(BuildContext context, Database db,{String? book,String? unit,String language='en'}) async {
  try {
    final rows=await db.query('words',where:'book IN (SELECT name FROM books WHERE language=?)'+(book==null?'':' AND book=?')+(unit==null?'':' AND unit=?'),whereArgs:[language,if(book!=null)book,if(unit!=null)unit],orderBy:'id');
    final name='voc_wizard_${DateTime.now().millisecondsSinceEpoch}.csv';
    final bytes=utf8.encode(encodeCsv(rows,language:language));
    if(!context.mounted)return;
    final share=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:Text('${rows.length} Vokabeln exportieren'),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Abbrechen')),TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Speichern')),if(!Platform.isLinux) FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Teilen'))]));
    if(share==null)return;
    if(share){final dir=await getTemporaryDirectory();final file=await File('${dir.path}/$name').writeAsBytes(bytes);await Share.shareXFiles([XFile(file.path,mimeType:'text/csv')]);}
    else {final path=await FilePicker.platform.saveFile(dialogTitle:'CSV speichern',fileName:name,type:FileType.custom,allowedExtensions:['csv'],bytes:bytes);if(path==null)return;if(Platform.isWindows || Platform.isLinux || Platform.isMacOS)await File(path).writeAsBytes(bytes);}
  }catch(e){if(context.mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Export fehlgeschlagen: $e')));}
}
class CsvImport extends StatefulWidget {
  final Database db; final String language; final String? incomingName; final Uint8List? incomingBytes; const CsvImport({super.key,required this.db,this.language='en',this.incomingName,this.incomingBytes});
  @override State<CsvImport> createState()=>_CsvImportState();
}
class _CsvImportState extends State<CsvImport>{
  final rows=<Map<String,Object?>>[]; final errors=<String>[]; final existing=<String,int>{};
  bool update=false,busy=false;
  String? filename;
  @override void initState(){super.initState();if(widget.incomingBytes!=null)WidgetsBinding.instance.addPostFrameCallback((_) {if(mounted)pick(incoming:true);});}
  Future<void> pick({bool incoming=false}) async {
    setState(()=>busy=true);
    try{
      String name;String text;
      if(incoming){name=widget.incomingName??'Import.csv';text=utf8.decode(widget.incomingBytes!);}else{final result=await FilePicker.platform.pickFiles(type:FileType.custom,allowedExtensions:['csv'],withData:true);if(result==null)return;final file=result.files.single;name=file.name;text=utf8.decode(file.bytes??await File(file.path!).readAsBytes());}
      List<List<String>>? parsed; List<int>? indexes;
      for(final sep in [';',',']){try{final p=parseCsv(text,sep);if(p.isEmpty)continue;final h=p.first.map((v)=>v.trim().toLowerCase()).toList();final ix=List.generate(fields.length,(i){if(i==2){for(final name in [languageName(widget.language).toLowerCase(),widget.language,'fremdsprache','foreign',if(widget.language=='en')'englisch']){final j=h.indexOf(name);if(j>=0)return j;}return -1;}final j=h.indexOf(headers[i].toLowerCase());return j>=0?j:h.indexOf(fields[i]);});if(ix.take(4).every((v)=>v>=0)){parsed=p;indexes=ix;break;}}on FormatException{continue;}}
      if(parsed==null||indexes==null)throw FormatException('CSV benötigt Buch, Unit, ${languageName(widget.language)} (oder Fremdsprache), Deutsch. UTF-8 verwenden.');
      final valid=<Map<String,Object?>>[];final invalid=<String>[];
      for(var i=1;i<parsed.length;i++){final r=parsed[i];final m=<String,Object?>{for(var j=0;j<fields.length;j++)fields[j]:indexes[j]>=0&&indexes[j]<r.length?r[indexes[j]].trim():''};if(r.length!=parsed.first.length||fields.take(4).any((f)=>m[f]=='')){invalid.add('Datensatz ${i+1}: Spaltenzahl oder Pflichtfeld ungültig');}else{valid.add(m);}}
      final old=await widget.db.query('words',orderBy:'id');if(!mounted)return;
      setState((){filename=name;rows..clear()..addAll(valid);errors..clear()..addAll(invalid);existing.clear();for(final r in old){existing.putIfAbsent(wordKey(r),()=>r['id'] as int);}});
    }catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Importdatei ungültig: $e')));}
    finally{if(mounted)setState(()=>busy=false);}
  }
  Future<void> edit(int i) async {
    final values=Map<String,Object?>.from(rows[i]);final key=GlobalKey<FormState>();
    final yes=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:const Text('Vokabel bearbeiten'),content:SingleChildScrollView(child:Form(key:key,child:Column(mainAxisSize:MainAxisSize.min,children:[for(var j=0;j<fields.length;j++)Padding(padding:const EdgeInsets.only(bottom:16),child:TextFormField(initialValue:values[fields[j]].toString(),decoration:InputDecoration(labelText:j==2?languageName(widget.language):headers[j]),onChanged:(v)=>values[fields[j]]=v.trim(),validator:(v)=>j<4&&(v??'').trim().isEmpty?'Pflichtfeld':null))]))),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Abbrechen')),FilledButton(onPressed:(){if(key.currentState!.validate())Navigator.pop(ctx,true);},child:const Text('Übernehmen'))]));if(yes==true&&mounted)setState(()=>rows[i]=values);
  }
  (int,int,int) counts(){final seen=existing.keys.toSet();var a=0,b=0,c=0;for(final r in rows){if(seen.add(wordKey(r))){a++;}else if(update){b++;}else{c++;}}return(a,b,c);}
  Future<void> commit() async {
    setState(()=>busy=true);
    try{final result=await widget.db.transaction((t) async {final old=await t.query('words',orderBy:'id');final ids=<String,int>{};for(final r in old){ids.putIfAbsent(wordKey(r),()=>r['id'] as int);}var a=0,b=0,c=0;for(final r in rows){await ensureBookLanguage(t,r['book'] as String,widget.language);final k=wordKey(r);final id=ids[k];if(id==null){ids[k]=await t.insert('words',r);a++;}else if(update){await t.update('words',r,where:'id=?',whereArgs:[id]);b++;}else{c++;}}return(a,b,c);});if(!mounted)return;await showDialog<void>(context:context,builder:(ctx)=>AlertDialog(title:const Text('Import abgeschlossen'),content:Text('${result.$1} neu, ${result.$2} aktualisiert, ${result.$3} übersprungen, ${errors.length} ungültig.'),actions:[FilledButton(onPressed:()=>Navigator.pop(ctx),child:const Text('OK'))]));if(mounted)Navigator.pop(context);
    }catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Import fehlgeschlagen: $e')));}finally{if(mounted)setState(()=>busy=false);}
  }
  @override Widget build(BuildContext context){final c=counts();return Scaffold(appBar:AppBar(title:Text('CSV-Import – ${languageName(widget.language)}')),body:Column(children:[Padding(padding:const EdgeInsets.all(12),child:Column(children:[FilledButton.icon(onPressed:busy?null:()=>pick(),icon:const Icon(Icons.file_open),label:const Text('CSV-Datei auswählen')),if(filename!=null)Text(filename!),SwitchListTile(title:const Text('Duplikate aktualisieren'),subtitle:const Text('Gleiches Buch, Unit, Fremdsprache und Deutsch; sonst überspringen.'),value:update,onChanged:busy?null:(v)=>setState(()=>update=v)),Text('${c.$1} neu · ${c.$2} aktualisieren · ${c.$3} überspringen · ${errors.length} ungültig'),if(errors.isNotEmpty)TextButton(onPressed:()=>showDialog<void>(context:context,builder:(ctx)=>AlertDialog(title:const Text('Ungültige Datensätze (werden ausgelassen)'),content:SingleChildScrollView(child:Text(errors.join('\n'))),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('OK'))])),child:const Text('Fehler anzeigen')),if(busy)const LinearProgressIndicator()])),Expanded(child:ListView.builder(itemCount:rows.length,itemBuilder:(ctx,i){final r=rows[i];return ListTile(title:Text('${r['en']} – ${r['de']}'),subtitle:Text('${r['book']} / ${r['unit']}\n${r['example']}'),onTap:busy?null:()=>edit(i),trailing:IconButton(icon:const Icon(Icons.close),onPressed:busy?null:()=>setState(()=>rows.removeAt(i))));})),SafeArea(child:FilledButton(onPressed:busy||rows.isEmpty?null:commit,child:const Text('Import bestätigen')))]));}
}

class IncomingCsv extends StatefulWidget {
 final Database db;final String name;final Uint8List bytes;
 const IncomingCsv({super.key,required this.db,required this.name,required this.bytes});
 @override State<IncomingCsv> createState()=>_IncomingCsvState();
}
class _IncomingCsvState extends State<IncomingCsv>{
 String? language;
 late final data=listLanguages(widget.db);
 @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('CSV-Import')),body:FutureBuilder<List<Map<String,Object?>>>(future:data,builder:(context,s){if(s.hasError)return Center(child:Text('${s.error}'));if(!s.hasData)return const Center(child:CircularProgressIndicator());final languages=s.data!;return SafeArea(child:ListView(padding:const EdgeInsets.all(20),children:[Text(widget.name),const SizedBox(height:20),DropdownButtonFormField<String>(initialValue:language,decoration:const InputDecoration(labelText:'Zielsprache'),items:[for(final l in languages)DropdownMenuItem(value:l['code'] as String,child:Text(l['name'] as String))],onChanged:(v)=>setState(()=>language=v)),const SizedBox(height:20),FilledButton(onPressed:language==null?null:()=>Navigator.pushReplacement(context,MaterialPageRoute(builder:(_)=>CsvImport(db:widget.db,language:language!,incomingName:widget.name,incomingBytes:widget.bytes))),child:const Text('Import prüfen'))]));}));
}
