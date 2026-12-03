import 'package:flutter_test/flutter_test.dart';
import '../lib/wifi_sync.dart';
void main(){
 test('Progress confirmation distinguishes changed snapshots and modes',(){
  final row=<String,Object?>{'direction':'EN → DE','mode':'Karteikarten','streak':1,'due':123,'attempts':1,'correct':1,'last_rating':2};
  final item={'identity':'word','row':row};
  final entry=progressEntry(item), snapshot=progressSnapshot(item);
  row['attempts']=2;
  expect(progressEntry(item),entry);
  expect(progressSnapshot(item),isNot(snapshot));
  row['mode']='Schriftlich';
  expect(progressEntry(item),isNot(entry));
 });
}
