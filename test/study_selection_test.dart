import 'dart:math';
import 'package:flutter_test/flutter_test.dart';
import 'package:vocab_trainer/study_selection.dart';
Map<String,Object?> word(int streak)=>{'streak':streak,'attempts':3,'due':0,'last_rating':2,'priority':1.0};
void main(){
 test('new session resets only fully mastered selection',(){
 expect(shouldResetMasteredWords([word(3),word(5)],resume:false),isTrue);
 expect(shouldResetMasteredWords([...List.generate(99,(_)=>word(3)),word(2)],resume:false),isFalse);
 expect(shouldResetMasteredWords([word(3),word(0)],resume:false),isFalse);
 expect(shouldResetMasteredWords([word(0)],resume:false),isFalse);
 expect(shouldResetMasteredWords([],resume:false),isFalse);
 });
 test('resume never resets even fully mastered selection',(){
 expect(shouldResetMasteredWords([word(3),word(5)],resume:true),isFalse);
 });
 test('last missing word waits for three distinct other words',(){
 final words=[...List.generate(99,(_)=>word(3)),word(2)];
 final recent=<int>[99];
 final random=Random(1);
 for(var i=0;i<3;i++){
 final next=pickStudyWord(words,recent,{99:0},i,random,0);
 expect(recent, isNot(contains(next)));
 recent.add(next);
 }
 expect(pickStudyWord(words,recent,{99:0},3,random,0),99);
 });
 test('last five prefer eligible missing words',(){
 final words=[...List.generate(10,(_)=>word(3)),...List.generate(5,(_)=>word(2))];
 for(var i=0;i<100;i++){expect(pickStudyWord(words,[10,11,12,13,14],{},0,Random(i),0),inInclusiveRange(10,11));}
 });
 test('small selections use maximum possible spacing',(){
 for(var count=1;count<=5;count++){
 final words=List.generate(count,(_)=>word(0));
 final recent=<int>[];
 final random=Random(count);
 for(var i=0;i<50;i++){
 final next=pickStudyWord(words,recent,{},i,random,0);
 expect(recent.reversed.take(min(3,count-1)),isNot(contains(next)));
 recent.add(next);
 }
 }
 });
 test('single green among 200 cannot repeat after only three questions',(){
 final words=[word(3),...List.generate(199,(_)=>word(0))];
 final recent=<int>[0];
 final random=Random(42);
 for(var i=0;i<1000;i++){
 final next=pickStudyWord(words,recent,{},i,random,0);
 if(next==0) expect(recent.reversed.take(20),isNot(contains(0)));
 expect(recent.reversed.take(3),isNot(contains(next)));
 recent.add(next);
 }
 });
 test('green spacing yields to mandatory spacing when needed',(){
 final words=[word(3),word(3),word(3),word(0)];
 expect(pickStudyWord(words,[0,1,2,3],{},4,Random(1),0),0);
 });
 test('all green permits continued practice',(){expect(pickStudyWord([word(3),word(3)],[0],{},0,Random(1),0),1);});
}
