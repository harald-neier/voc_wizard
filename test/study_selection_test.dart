import 'dart:math';
import 'package:flutter_test/flutter_test.dart';
import 'package:vocab_trainer/study_selection.dart';
Map<String,Object?> word(int streak)=>{'streak':streak,'attempts':3,'due':0,'last_rating':2,'priority':1.0};
void main(){
 test('last missing word wins even when recently asked',(){
 final words=[...List.generate(99,(_)=>word(3)),word(2)];
 for(var i=0;i<100;i++){expect(pickStudyWord(words,[99],{},0,Random(i),0),99);}
 });
 test('last five exclude green and avoid immediate repeat',(){
 final words=[...List.generate(10,(_)=>word(3)),...List.generate(5,(_)=>word(2))];
 for(var i=0;i<100;i++){expect(pickStudyWord(words,[10,11,12,13,14],{},0,Random(i),0),inInclusiveRange(10,13));}
 });
 test('all green permits continued practice',(){expect(pickStudyWord([word(3),word(3)],[0],{},0,Random(1),0),1);});
}
