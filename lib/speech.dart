import 'package:flutter/material.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:sqflite/sqflite.dart';
import 'dart:convert';
import 'languages.dart';
import 'dart:io';

const speechLocales = <String,List<String>>{
  'en':['en-GB','en-US'], 'it':['it-IT'], 'fr':['fr-FR','fr-CA'],
  'es':['es-ES','es-MX'], 'pt':['pt-PT','pt-BR'], 'de':['de-DE'],
  'ko':['ko-KR'], 'ja':['ja-JP'], 'zh':['zh-CN','zh-TW'], 'tr':['tr-TR'],
};
List<String> localesFor(String code)=>speechLocales[code]??[code];
String speechLocale(String code,String? saved)=>localesFor(code).contains(saved)?saved!:localesFor(code).first;
String spokenLocale(bool foreign,SpeechPrefs prefs)=>foreign?prefs.accent:'de-DE';

class SpeechPrefs {
  final String language;
  bool enabled=true, autoQuestion=false, autoAnswer=true;
  late String accent=speechLocale(language,null);
  double speed=.85;
  SpeechPrefs([this.language='en']);
  static const storage=FlutterSecureStorage();
  String get key=>language=='en'?'voc_speech_v1':'voc_speech_v2_$language';
  static Future<SpeechPrefs> load([String language='en']) async {
    final p=SpeechPrefs(language);
    try {
      final raw=await storage.read(key:p.key);
      if(raw!=null){final m=jsonDecode(raw);p.enabled=m['enabled']!=false;p.autoQuestion=m['autoQuestion']==true;p.autoAnswer=m['autoAnswer']!=false;p.accent=speechLocale(language,m['accent'] as String?);p.speed=((m['speed'] as num?)?.toDouble()??.85).clamp(.5,1.25).toDouble();}
    } catch (_) {}
    return p;
  }
  Future<void> save()=>storage.write(key:key,value:jsonEncode({'enabled':enabled,'autoQuestion':autoQuestion,'autoAnswer':autoAnswer,'accent':accent,'speed':speed}));
}
class SpeechPlayer {
  final tts=FlutterTts();
  Process? _linuxSpeech;
  int generation=0;
  void _stopLinux() {
    _linuxSpeech?.kill();
    _linuxSpeech = null;
  }
  Future<void> _speakLinux(String text, String lang, double speed, int ticket) async {
    _stopLinux();
    final voice = lang.toLowerCase();
    final wordsPerMinute = (175 * speed).round().toString();
    final Process process;
    try {
      process = await Process.start('espeak-ng', ['-v', voice, '-s', wordsPerMinute, '--stdin']);
    } on ProcessException {
      throw StateError('Bitte espeak-ng installieren (sudo apt install espeak-ng).');
    }
    if (ticket != generation) { process.kill(); } else { _linuxSpeech = process; }
    final errors = process.stderr.transform(utf8.decoder).join();
    final output = process.stdout.drain<void>();
    try {
      if (ticket == generation) process.stdin.write(text);
      await process.stdin.close();
      final code = await process.exitCode;
      final message = await errors;
      await output;
      if (ticket == generation && code != 0) {
        throw StateError('Linux-Sprachausgabe ($lang): $message');
      }
    } finally {
      if (identical(_linuxSpeech, process)) _linuxSpeech = null;
    }
  }
  Future<void> stop() async {generation++;if(Platform.isLinux){_stopLinux();return;}try{await tts.stop();}catch(_) {}}
  Future<void> speak(String text,bool foreign,SpeechPrefs prefs) async {
    final ticket=++generation;
    if (Platform.isLinux) {
      await _speakLinux(text, spokenLocale(foreign,prefs), prefs.speed, ticket);
      return;
    }
    await tts.stop();
    if(ticket!=generation)return;
    final lang=spokenLocale(foreign,prefs);
    final bool available;
    if (Platform.isWindows) {
      final languages = await tts.getLanguages;
      final normalized = lang.toLowerCase().replaceAll('_', '-');
      available = (languages as List).any(
        (language) =>
            language.toString().toLowerCase().replaceAll('_', '-') ==
            normalized,
      );
    } else {
      available = await tts.isLanguageAvailable(lang) == true;
    }
    if(ticket!=generation)return;
    if(available!=true)throw StateError('Keine Stimme für $lang. Bitte installiere das passende Sprachpaket in den Systemeinstellungen.');
    await tts.setLanguage(lang);
    if(ticket!=generation)return;
    await tts.setSpeechRate(.5*prefs.speed);
    if(ticket!=generation)return;
    await tts.speak(text);
  }
}
class SpeechSettings extends StatefulWidget {
  final Database db;
  final String profile;
  const SpeechSettings({super.key,required this.db,required this.profile});
  @override State<SpeechSettings> createState()=>_SpeechSettingsState();
}
class _SpeechSettingsState extends State<SpeechSettings>{
  SpeechPrefs? prefs;
  List<Map<String,Object?>> languages=[];
  bool loading=true;
  String? error;
  final player=SpeechPlayer();
  @override void initState(){super.initState();init();}
  Future<void> init() async {
    try {
      final allowed=await allowedLanguages(widget.db,widget.profile);
      final rows=(await listLanguages(widget.db)).where((r)=>allowed.contains(r['code'])).toList();
      if(!mounted)return;
      setState(()=>languages=rows);
      if(rows.isEmpty){setState(()=>loading=false);return;}
      await select(rows.first['code'] as String);
    }catch(e){if(mounted)setState((){error='$e';loading=false;});}
  }
  Future<void> select(String code) async {
    setState(()=>loading=true);
    await player.stop();
    final p=await SpeechPrefs.load(code);
    if(mounted)setState((){prefs=p;loading=false;});
  }
  @override void dispose(){player.stop();super.dispose();}
  Future<void> update(VoidCallback change) async {setState(change);final p=prefs!;try{await p.save();}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Sprachausgabe-Einstellungen konnten nicht gespeichert werden.')));}}
  Future<void> preview(SpeechPrefs p,bool foreign) async {
    final samples={'en':'Hello! Let’s learn some English.','it':'Ciao! Impariamo insieme.','fr':'Bonjour !','es':'¡Hola!','pt':'Olá!','ko':'안녕하세요','ja':'こんにちは','zh':'你好','tr':'Merhaba','la':'Salve'};
    try {
      String? sample=foreign?samples[p.language]:'Hallo! Wir lernen gemeinsam.';
      if(sample==null){final rows=await widget.db.rawQuery('SELECT w.en FROM words w JOIN books b ON w.book=b.name WHERE b.language=? LIMIT 1',[p.language]);if(rows.isNotEmpty)sample=rows.first['en'] as String;}
      if(!mounted||prefs!=p||loading)return;
      if(sample==null)throw StateError('Noch keine Vokabel zum Testen vorhanden.');
      await player.speak(sample,foreign,p);
    }catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Sprachausgabe nicht verfügbar: $e')));}
  }
  @override Widget build(BuildContext context){final p=prefs;return Scaffold(appBar:AppBar(title:const Text('Sprachausgabe')),body:loading?const Center(child:CircularProgressIndicator()):error!=null?Center(child:Text(error!)):p==null?const Center(child:Text('Keine Lernsprache freigegeben.')):ListView(padding:const EdgeInsets.all(16),children:[
    if(languages.length>1) DropdownButtonFormField<String>(value:p.language,decoration:const InputDecoration(labelText:'Lernsprache'),items:[for(final row in languages)DropdownMenuItem(value:row['code'] as String,child:Text(row['name'] as String))],onChanged:(v){if(v!=null)select(v);}),
    if(languages.length==1) ListTile(title:Text(languages.first['name'] as String)),
    SwitchListTile(title:const Text('Sprachausgabe aktivieren'),value:p.enabled,onChanged:(v)=>update((){p.enabled=v;if(!v)player.stop();})),
    SwitchListTile(title:const Text('Frage automatisch vorlesen'),value:p.autoQuestion,onChanged:p.enabled?(v)=>update(()=>p.autoQuestion=v):null),
    SwitchListTile(title:const Text('Lösung automatisch vorlesen'),value:p.autoAnswer,onChanged:p.enabled?(v)=>update(()=>p.autoAnswer=v):null),
    const ListTile(title:Text('Aussprache der Lernsprache')),
    for(final locale in localesFor(p.language)) RadioListTile<String>(title:Text(locale=='en-GB'?'Britisches Englisch':locale=='en-US'?'Amerikanisches Englisch':locale),value:locale,groupValue:p.accent,onChanged:p.enabled?(v)=>update(()=>p.accent=v!):null),
    ListTile(title:Text('Sprechgeschwindigkeit: ${(p.speed*100).round()} %')),
    Slider(value:p.speed,min:.5,max:1.25,divisions:15,onChanged:p.enabled?(v)=>setState(()=>p.speed=v):null,onChangeEnd:(v)=>update(()=>p.speed=v)),
    FilledButton.icon(onPressed:p.enabled?()=>preview(p,true):null,icon:const Icon(Icons.volume_up),label:const Text('Lernsprache testen')),
    OutlinedButton.icon(onPressed:p.enabled?()=>preview(p,false):null,icon:const Icon(Icons.volume_up),label:const Text('Deutsch testen')),
    const ListTile(subtitle:Text('Offline verfügbar, wenn die passende Systemstimme installiert ist. Deutsch wird immer mit deutscher Stimme vorgelesen.')),
  ]));}
}
