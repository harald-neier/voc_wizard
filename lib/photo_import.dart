import 'languages.dart';
import 'dart:math' as math;
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:sqflite/sqflite.dart';

class Candidate {
  String en,de,example;
  bool selected, uncertain;
  Candidate(this.en,this.de,{this.example='',this.uncertain=false,this.selected=true});
}
class PhotoImport extends StatefulWidget {
  final Database db;
  final String initialBook,initialUnit;
  const PhotoImport({super.key,required this.db,this.initialBook='',this.initialUnit=''});
  @override State<PhotoImport> createState()=>_PhotoImportState();
}
class _PhotoImportState extends State<PhotoImport> {
  final book=TextEditingController(), unit=TextEditingController();
  @override void initState(){super.initState();book.text=widget.initialBook;unit.text=widget.initialUnit;}
  final picker=ImagePicker();
  final candidates=<Candidate>[];
  final rawPages=<String>[];
  bool busy=false;
  double split=.5, first=.28, second=.69, margin=.065;
  bool intensive=true;
  final reports=<String>[];
  bool threeColumns=true, automatic=true;
  final paths=<String>[];
  final sizes=<String,Future<Size>>{};
  int previewPage=0;
  Future<Size> imageSize(String path) async {final codec=await ui.instantiateImageCodec(await File(path).readAsBytes());try{final frame=await codec.getNextFrame();try{return Size(frame.image.width.toDouble(),frame.image.height.toDouble());}finally{frame.image.dispose();}}finally{codec.dispose();}}
  Widget _preview(){final path=paths[previewPage];final lines=usable(recognized[previewPage]);return Column(children:[if(paths.length>1) Row(mainAxisAlignment:MainAxisAlignment.center,children:[IconButton(onPressed:previewPage>0?()=>setState(()=>previewPage--):null,icon:const Icon(Icons.chevron_left)),Text('Seite ${previewPage+1}'),IconButton(onPressed:previewPage+1<paths.length?()=>setState(()=>previewPage++):null,icon:const Icon(Icons.chevron_right))]),FutureBuilder<Size>(future:sizes.putIfAbsent(path,()=>imageSize(path)),builder:(context,snapshot){if(!snapshot.hasData)return const SizedBox();final size=snapshot.data!;final boundaries=lines.isEmpty?<double>[]:[size.width*margin,...cuts(lines)];return AspectRatio(aspectRatio:size.width/size.height,child:LayoutBuilder(builder:(context,box)=>Stack(fit:StackFit.expand,children:[Image.file(File(path),fit:BoxFit.fill),for(final x in boundaries) Positioned(left:(x/size.width*box.maxWidth).clamp(0.0,math.max(0.0,box.maxWidth-2)).toDouble(),top:0,bottom:0,width:2,child:Container(color:Colors.orange))])));}),const Text('Spaltengrenzen (Vorschau). Änderungen mit Neu zuordnen übernehmen.')]);}

  bool englishLeft=true;
  int pages=0;
  final recognized=<RecognizedText>[];
  @override void dispose(){book.dispose();unit.dispose();super.dispose();}
  void message(String s){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(s)));}
  Future<void> pick(bool camera) async {
    setState(()=>busy=true);
    final recognizer=TextRecognizer(script:TextRecognitionScript.latin);
    try {
      final List<XFile> files;
      if(camera){final f=await picker.pickImage(source:ImageSource.camera);files=f==null?[]:[f];}
      else {files=await picker.pickMultiImage();}
      for(final f in files){
        final result=await recognizer.processImage(InputImage.fromFilePath(f.path));
        final parsed=await enhanced(f.path,result,recognizer);
        if(!mounted)return;
        setState((){recognized.add(result);paths.add(f.path);rawPages.add(result.text);pages++;candidates.addAll(parsed);});
      }
    }catch(e){message('Fotoimport fehlgeschlagen: $e');}
    finally{await recognizer.close();if(mounted)setState(()=>busy=false);}
  }
  // Detect horizontal table boundaries using the quiet left reference column.
  List<int> tableRows(ByteData data,int w,int h,int left,int right){
    final values=<double>[];
    for(int y=0;y<h;y++){
      double sum=0;int n=0;
      for(int x=left;x<right;x+=2){final k=(y*w+x)*4;sum+=(data.getUint8(k)+data.getUint8(k+1)+data.getUint8(k+2))/3;n++;}
      values.add(n==0?255:sum/n);
    }
    final peaks=<int>[];int last=-20;
    for(int y=3;y<h-3;y++){
      final d=(values[y-3]-values[y+3]).abs();
      if(d>5&&values[y-3]>180&&values[y+3]>180){if(y-last>8){peaks.add(y);}else if(peaks.isNotEmpty){peaks[peaks.length-1]=y;}last=y;}
    }
    return peaks;
  }
  Future<List<Candidate>> enhanced(String path,RecognizedText original,TextRecognizer recognizer) async {
    final baseline=parse(original);
    if(!threeColumns||!intensive)return baseline;
    final codec=await ui.instantiateImageCodec(await File(path).readAsBytes());
    final frame=await codec.getNextFrame();codec.dispose();final img=frame.image;
    final temp=await Directory.systemTemp.createTemp('vocab_ocr_');
    try{
      final w=img.width,h=img.height;final lines=usable(original);if(lines.isEmpty)return baseline;
      final c=cuts(lines);final x=[(w*margin).round(),c[0].round(),c[1].round(),w];
      if(x[0]>=x[1]||x[1]>=x[2]||x[2]>=w)return baseline;
      int seq=0;
      Future<RecognizedText> crop(int l,int t,int r,int b,double scale) async {
        final rec=ui.PictureRecorder();final canvas=Canvas(rec);
        final ww=((r-l)*scale).round(),hh=((b-t)*scale).round();
        canvas.drawRect(Rect.fromLTWH(0,0,ww.toDouble(),hh.toDouble()),Paint()..color=Colors.white);
        canvas.drawImageRect(img,Rect.fromLTRB(l.toDouble(),t.toDouble(),r.toDouble(),b.toDouble()),Rect.fromLTWH(0,0,ww.toDouble(),hh.toDouble()),Paint()..filterQuality=FilterQuality.high);
        final pic=rec.endRecording();final out=await pic.toImage(ww,hh);pic.dispose();
        try{final bytes=await out.toByteData(format:ui.ImageByteFormat.png);final f=File('${temp.path}/crop${seq++}.png');await f.writeAsBytes(bytes!.buffer.asUint8List());return await recognizer.processImage(InputImage.fromFilePath(f.path));}finally{out.dispose();}
      }
      final cols=List.generate(3,(_)=><_Piece>[]);
      for(int j=0;j<3;j++){
        final result=await crop(x[j],0,x[j+1],h,1.5);
        for(final block in result.blocks){for(final line in block.lines){if(ignored(line.text)||line.text.trim().isEmpty)continue;final r=line.boundingBox;cols[j].add(_Piece(line.text,Rect.fromLTRB(r.left/1.5+x[j],r.top/1.5,r.right/1.5+x[j],r.bottom/1.5)));}}
      }
      final data=await img.toByteData(format:ui.ImageByteFormat.rawRgba);
      final heights=lines.map((l)=>l.boundingBox.height).toList();final textH=median(heights);
      final anchors=<double>[...cols[0].map((p)=>p.y),...cols[2].map((p)=>p.y)]..sort();
      final centers=<double>[];for(final y in anchors){if(centers.isEmpty||y-centers.last>textH*.75){centers.add(y);}else{centers[centers.length-1]=(centers.last+y)/2;}}
      if(centers.isEmpty)return baseline;
      final gaps=<double>[];for(int i=1;i<centers.length;i++){gaps.add(centers[i]-centers[i-1]);}final pitch=gaps.isEmpty?textH*1.8:median(gaps);
      final edges=data==null?<int>[]:tableRows(data,w,h,x[0]+3,math.min(x[1]-3,x[0]+(w*.008).round()+12));
      // Accept pixel boundaries only if they bracket the text centers consistently.
      final boundaries=<int>[];for(final e in edges){if(centers.any((y)=>(y-e).abs()<textH*.55))continue;if(boundaries.isEmpty||e-boundaries.last>pitch*.55)boundaries.add(e);}
      final valid=boundaries.length>=centers.length&&boundaries.length<=centers.length+4&&centers.every((y)=>boundaries.any((e)=>e<y&&y-e<pitch)&&boundaries.any((e)=>e>y&&e-y<pitch));
      final ranges=<List<int>>[];
      if(valid){for(int i=1;i<boundaries.length;i++){final a=boundaries[i-1],b=boundaries[i];if(b-a>=pitch*.55&&b-a<=pitch*2.2)ranges.add([a,b]);}}
      else{for(int i=0;i<centers.length;i++){ranges.add([math.max(0,(i==0?centers[i]-pitch/2:(centers[i-1]+centers[i])/2).round()),math.min(h,(i==centers.length-1?centers[i]+pitch/2:(centers[i]+centers[i+1])/2).round())]);}}
      final result=<Candidate>[];
      for(final range in ranges){final a=range[0],b=range[1];if(b<=a)continue;
        final texts=<String>[];bool uncertain=false;
        for(int j=0;j<3;j++){
          final ps=cols[j].where((p)=>p.y>=a&&p.y<b).toList()..sort((p,q)=>p.y.compareTo(q.y));
          var t=ps.map((p)=>p.text).join(' ').trim();
          if(t.isEmpty||t.length<=3||RegExp(r'^I[a-z]').hasMatch(t)){
            final retry=await crop(x[j],a,x[j+1],b,3);
            final alt=retry.text.replaceAll(RegExp(r'\s+'),' ').trim();
            if(alt.isNotEmpty&&!ignored(alt)){if(t.isNotEmpty&&t!=alt)uncertain=true;t=alt;}
          }
          texts.add(t);
        }
        if(texts.every((t)=>t.isEmpty)) {if(valid)result.add(Candidate('','',uncertain:true,selected:false));continue;}
        if(ignored(texts[0]))continue;
        uncertain=uncertain||texts[0].isEmpty||texts[2].isEmpty;
        final match=baseline.where((p)=>p.de==texts[2]&&p.de.isNotEmpty).toList();
        if(match.length==1&&(match.first.en!=texts[0]||match.first.example!=texts[1]))uncertain=true;
        result.add(Candidate(texts[0],texts[2],example:texts[1],uncertain:uncertain,selected:!uncertain));
      }
      // Never silently discard complete baseline entries not represented by a crop.
      for(final p in baseline){if(p.de.isNotEmpty&&!result.any((q)=>q.de==p.de||q.en.isNotEmpty&&q.en==p.en)){p.uncertain=true;p.selected=false;result.add(p);}}
      reports.add(valid?'Tabellenlinien erkannt · ${ranges.length} Zeilen':'Zeilen aus Textpositionen geschätzt – Vollständigkeit prüfen');
      return result.isEmpty?baseline:result;
    }finally{img.dispose();await temp.delete(recursive:true);}
  }
  List<Candidate> parse(RecognizedText result)=>threeColumns?parseThree(result):parseTwo(result);
  bool ignored(String text)=>RegExp(r'^(?:MORE\s+)?Words\s+and\s+Phrases$|^\d+$',caseSensitive:false).hasMatch(text.trim());
  List<TextLine> usable(RecognizedText r)=>r.blocks.expand((b)=>b.lines).where((l)=>l.text.trim().isNotEmpty&&!ignored(l.text)).toList();
  double median(List<double> v){v.sort();return v[v.length~/2];}
  List<double> bounds(List<TextLine> lines){
    final left=lines.map((l)=>l.boundingBox.left).reduce(math.min);
    final right=lines.map((l)=>l.boundingBox.right).reduce(math.max);
    return [left,right];
  }
  List<double> cuts(List<TextLine> lines){
    final b=bounds(lines);final w=math.max(1.0,b[1]-b[0]);
    if(!automatic)return [b[0]+w*first,b[0]+w*second];
    final xs=lines.map((l)=>l.boundingBox.left).toList()..sort();
    final groups=<List<double>>[];
    for(final x in xs){if(groups.isEmpty||x-groups.last.last>w*.045){groups.add([x]);}else{groups.last.add(x);}}
    final ranked=groups.where((g)=>g.length>=2).toList()..sort((a,b)=>b.length.compareTo(a.length));
    if(ranked.length>=3){final centers=ranked.take(3).map((g)=>median(g)).toList()..sort();
      if(centers[1]-centers[0]>w*.10&&centers[2]-centers[1]>w*.15)return [centers[1]-w*.035,centers[2]-w*.035];}
    return [b[0]+w*first,b[0]+w*second];
  }
  List<Candidate> parseThree(RecognizedText result){
    final lines=usable(result);if(lines.isEmpty)return [];
    final c=cuts(lines);final h=math.max(1.0,median(lines.map((l)=>l.boundingBox.height).toList()));
    final cols=List.generate(3,(_)=><_Piece>[]);
    for(final l in lines){
      final elements=l.elements.toList()..sort((a,b)=>a.boundingBox.left.compareTo(b.boundingBox.left));
      if(elements.isEmpty){final r=l.boundingBox;cols[r.left<c[0]?0:r.left<c[1]?1:2].add(_Piece(l.text,r));continue;}
      var words=<String>[];Rect? rect;
      void flush(){if(rect==null)return;final r=rect!;final t=words.join(' ');if(!ignored(t))cols[r.left<c[0]?0:r.left<c[1]?1:2].add(_Piece(t,r));words=[];rect=null;}
      for(final e in elements){final r=e.boundingBox; if(rect!=null&&r.left-rect!.right>h*1.3&&((rect!.left<c[0]&&r.left>=c[0])||(rect!.left<c[1]&&r.left>=c[1])))flush();words.add(e.text);rect=rect==null?r:rect!.expandToInclude(r);}
      flush();
    }
    for(final col in cols){col.sort((a,b)=>a.y.compareTo(b.y));}
    final anchors=cols[0];if(anchors.isEmpty)return cols[2].map((p)=>Candidate('',p.text,uncertain:true,selected:false)).toList();
    final gaps=<double>[];for(int i=1;i<anchors.length;i++){final d=anchors[i].y-anchors[i-1].y;if(d>h*.8)gaps.add(d);}
    final pitch=gaps.isEmpty?h*1.8:median(gaps);
    // Estimate the vertical offset between columns from nearby row starts.
    double offset(List<_Piece> ps){final ds=<double>[];for(final p in ps){final a=anchors.reduce((a,b)=>(a.y-p.y).abs()<(b.y-p.y).abs()?a:b);final d=p.y-a.y;if(d.abs()<pitch*.48)ds.add(d);}return ds.isEmpty?0:median(ds);}
    final offsets=[0.0,offset(cols[1]),offset(cols[2])];
    final rows=List.generate(anchors.length,(_)=>List.generate(3,(_)=><_Piece>[]));
    for(int i=0;i<anchors.length;i++){rows[i][0].add(anchors[i]);}
    final orphan=<_Piece>[];
    for(int col=1;col<3;col++){for(final p in cols[col]){final y=p.y-offsets[col];int best=0;for(int i=1;i<anchors.length;i++){if((anchors[i].y-y).abs()<(anchors[best].y-y).abs())best=i;}
      if((anchors[best].y-y).abs()<=math.max(h*.85,pitch*.49)){rows[best][col].add(p);}else if(col==2){orphan.add(p);}}}
    String join(List<_Piece> ps)=>ps.map((p)=>p.text).join(' ').trim();
    final out=<Candidate>[];
    for(int i=0;i<rows.length;i++){final r=rows[i];final en=join(r[0]),de=join(r[2]),ex=join(r[1]);final suspect=de.isEmpty||r[2].length>1||r[1].length>1;out.add(Candidate(en,de,example:ex,uncertain:suspect,selected:!suspect));}
    for(final p in orphan){out.add(Candidate('',p.text,uncertain:true,selected:false));}
    return out;
  }
  List<Candidate> parseTwo(RecognizedText result){
    final lines=usable(result);
    if(lines.isEmpty)return [];
    final left=lines.map((l)=>l.boundingBox.left).reduce((a,b)=>a<b?a:b);
    final right=lines.map((l)=>l.boundingBox.right).reduce((a,b)=>a>b?a:b);
    final boundary=left+(right-left)*split;
    final a=<TextLine>[],b=<TextLine>[];
    for(final l in lines){(l.boundingBox.center.dx<boundary?a:b).add(l);}
    a.sort((x,y)=>x.boundingBox.center.dy.compareTo(y.boundingBox.center.dy));
    b.sort((x,y)=>x.boundingBox.center.dy.compareTo(y.boundingBox.center.dy));
    final used=<TextLine>{};final out=<Candidate>[];
    for(final l in a){
      TextLine? best;double distance=double.infinity;
      for(final r in b){if(used.contains(r))continue;final d=(r.boundingBox.center.dy-l.boundingBox.center.dy).abs();if(d<distance){best=r;distance=d;}}
      final match=best!=null&&distance<=l.boundingBox.height*1.1;
      final other=match?best!.text.trim():'';
      if(match)used.add(best!);
      final first=l.text.trim();
      final suspect=!match||distance>l.boundingBox.height*.45||first.length>65||other.length>65||l.boundingBox.right>boundary;
      out.add(Candidate(englishLeft?first:other,englishLeft?other:first,uncertain:suspect,selected:match&&!suspect));
    }
    for(final r in b.where((r)=>!used.contains(r))){out.add(Candidate(englishLeft?'':r.text.trim(),englishLeft?r.text.trim():'',uncertain:true,selected:false));}
    return out;
  }
  Future<void> reparse() async {
    final yes=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:const Text('Neu zuordnen?'),content:const Text('Manuelle Änderungen an der Vorschau gehen verloren.'),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Abbrechen')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Neu zuordnen'))]));
    if(yes!=true||!mounted)return;
    setState(()=>busy=true);
    final recognizer=TextRecognizer(script:TextRecognitionScript.latin);
    try{final next=<Candidate>[];reports.clear();for(int i=0;i<paths.length;i++){next.addAll(await enhanced(paths[i],recognized[i],recognizer));}if(mounted)setState((){candidates.clear();candidates.addAll(next);});}catch(e){message('Zuordnung fehlgeschlagen: $e');}finally{await recognizer.close();if(mounted)setState(()=>busy=false);}
  }
  Future<void> edit(Candidate c) async {
    final en=TextEditingController(text:c.en),de=TextEditingController(text:c.de),ex=TextEditingController(text:c.example);
    final ok=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:const Text('Eintrag prüfen'),content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[TextField(controller:en,decoration:const InputDecoration(labelText:'Englisch')),const SizedBox(height:16),TextField(controller:de,decoration:const InputDecoration(labelText:'Deutsch')),const SizedBox(height:16),TextField(controller:ex,decoration:const InputDecoration(labelText:'Beispielsatz'),maxLines:3)])),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Abbrechen')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Übernehmen'))]));
    if(ok==true&&mounted)setState((){c.en=en.text.trim();c.de=de.text.trim();c.example=ex.text.trim();c.uncertain=c.en.isEmpty||c.de.isEmpty;c.selected=!c.uncertain;});
  }
  Future<void> save() async {
    if(book.text.trim().isEmpty||unit.text.trim().isEmpty){message('Bitte Schulbuch und Unit eingeben.');return;}
    final selected=candidates.where((c)=>c.selected).toList();
    if(selected.isEmpty||selected.any((c)=>c.en.trim().isEmpty||c.de.trim().isEmpty)){message('Bitte vollständige Einträge auswählen.');return;}
    setState(()=>busy=true);
    int added=0,duplicates=0;
    try{
      await widget.db.transaction((txn) async {
        await ensureBookLanguage(txn,book.text.trim(),defaultForeignLanguage);
        final existing=await txn.query('words',where:'book=? AND unit=?',whereArgs:[book.text.trim(),unit.text.trim()]);
        String key(String en,String de)=>'${en.trim().toLowerCase()}\u0000${de.trim().toLowerCase()}';
        final keys=existing.map((w)=>key(w['en'] as String,w['de'] as String)).toSet();
        for(final c in selected){if(!keys.add(key(c.en,c.de))){duplicates++;continue;}await txn.insert('words',{'book':book.text.trim(),'unit':unit.text.trim(),'en':c.en.trim(),'de':c.de.trim(),'example':c.example.trim()});added++;}
      });
      if(!mounted)return;
      message('$added importiert, $duplicates Duplikate übersprungen.');Navigator.pop(context);
    }catch(e){message('Speichern fehlgeschlagen: $e');}
    finally{if(mounted)setState(()=>busy=false);}
  }
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('Fotoimport')),body:SafeArea(child:ListView(padding:const EdgeInsets.all(16),children:[
    TextField(controller:book,decoration:const InputDecoration(labelText:'Schulbuch')),
    const SizedBox(height:20),
    TextField(controller:unit,decoration:const InputDecoration(labelText:'Unit / Abschnitt / Seite')),
    const SizedBox(height:12),
    Wrap(spacing:8,runSpacing:8,children:[FilledButton.icon(onPressed:busy?null:()=>pick(true),icon:const Icon(Icons.camera_alt),label:const Text('Kamera')),OutlinedButton.icon(onPressed:busy?null:()=>pick(false),icon:const Icon(Icons.photo_library),label:const Text('Galerie'))]),
    if(busy)const LinearProgressIndicator(),
    Text('$pages Seiten · ${candidates.length} Vorschläge · ${candidates.where((c)=>c.example.isNotEmpty).length} Beispiele · ${candidates.where((c)=>c.uncertain).length} unsicher'),
    for(final report in reports) Text(report),
    if(pages>0)...[
      const Text('Bitte jede Zuordnung prüfen. Einzelne Seiten liefern meist bessere Ergebnisse als Doppelseiten.'),
      ExpansionTile(title:const Text('Spaltenzuordnung einstellen'),children:[SwitchListTile(title:const Text('Drei Spalten (mit Beispielsatz)'),value:threeColumns,onChanged:busy?null:(v)=>setState(()=>threeColumns=v)),if(threeColumns)...[SwitchListTile(title:const Text('Intensive Tabellenerkennung'),value:intensive,onChanged:busy?null:(v)=>setState(()=>intensive=v)),Text('Ignorierter linker Rand: ${(margin*100).round()} %'),Slider(value:margin,min:0,max:.18,onChanged:busy?null:(v)=>setState(()=>margin=v)),SwitchListTile(title:const Text('Spalten automatisch erkennen'),value:automatic,onChanged:busy?null:(v)=>setState(()=>automatic=v)),if(!automatic)...[Text('Englisch / Beispiel: ${(first*100).round()} %'),Slider(value:first,min:.08,max:.45,onChanged:busy?null:(v)=>setState(()=>first=v)),Text('Beispiel / Deutsch: ${(second*100).round()} %'),Slider(value:second,min:.5,max:.92,onChanged:busy?null:(v)=>setState(()=>second=v))],if(paths.isNotEmpty) _preview()] else ...[SwitchListTile(title:const Text('Englisch links'),value:englishLeft,onChanged:busy?null:(v)=>setState(()=>englishLeft=v)),Text('Spaltengrenze: ${(split*100).round()} %'),Slider(value:split,min:.2,max:.8,onChanged:busy?null:(v)=>setState(()=>split=v))],OutlinedButton(onPressed:busy?null:reparse,child:const Text('Neu zuordnen'))]),
      ExpansionTile(title:const Text('Erkannter Originaltext'),children:[for(int i=0;i<rawPages.length;i++) Padding(padding:const EdgeInsets.all(8),child:SelectableText('Seite ${i+1}\n${rawPages[i]}'))]),
    ],
    Wrap(spacing:8,children:[TextButton(onPressed:busy?null:()=>setState(()=>candidates.add(Candidate('','',selected:false,uncertain:true))),child:const Text('Eintrag ergänzen')),TextButton(onPressed:busy?null:()=>setState((){for(final c in candidates){c.selected=false;}}),child:const Text('Alle abwählen'))]),
    for(final c in candidates)Card(child:ListTile(leading:Checkbox(value:c.selected,onChanged:busy?null:(v)=>setState(()=>c.selected=v!)),title:Text('${c.en} — ${c.de}'),subtitle:Text([if(c.uncertain)'Zuordnung unsicher',if(c.example.isNotEmpty)c.example].join('\n')),trailing:IconButton(onPressed:busy?null:()=>edit(c),icon:const Icon(Icons.edit)),onTap:busy?null:()=>edit(c))),
    FilledButton(onPressed:busy||candidates.isEmpty?null:save,child:Text('${candidates.where((c)=>c.selected).length} Einträge importieren')),
  ])));
}

class _Piece { final String text; final Rect rect; _Piece(this.text,this.rect); double get y=>rect.center.dy; }
