import 'package:flutter_test/flutter_test.dart';
import 'package:vocab_trainer/speech.dart';
void main(){
 test('Locale defaults and preserved English variants',(){
  expect(speechLocale('en',null),'en-GB');
  expect(speechLocale('en','en-US'),'en-US');
  expect(speechLocale('it','en-US'),'it-IT');
  expect(speechLocale('nl',null),'nl');
 });
 test('Separate settings and correct spoken language',(){
  final en=SpeechPrefs();final it=SpeechPrefs('it');
  expect(en.key,'voc_speech_v1');expect(it.key,'voc_speech_v2_it');
  expect(spokenLocale(true,it),'it-IT');expect(spokenLocale(false,it),'de-DE');
  it.speed=.7;expect(en.speed,.85);
 });
}
