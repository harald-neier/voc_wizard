import 'dart:math';
import 'learning_profiles.dart';

bool shouldResetMasteredWords(List<Map<String,Object?>> words,{required bool resume}) =>
    !resume && words.isNotEmpty && words.every((w)=>(w['streak'] as int)>=3);

int pickStudyWord(List<Map<String,Object?>> words,List<int> recent,Map<int,int> retry,int answered,Random random,int now){
 final all=List.generate(words.length,(i)=>i);
 final gap=min(3,all.length-1);
 final blocked=recent.reversed.take(gap).toSet();
 final eligible=all.where((i)=>!blocked.contains(i)).toList();
 final missing=all.where((i)=>(words[i]['streak'] as int)<3).toList();
 final eligibleMissing=eligible.where((i)=>missing.contains(i)).toList();
 final eligibleGreen=eligible.where((i)=>!missing.contains(i)).toList();
 final greenGap=min(20,all.length-1);
 final greenBlocked=recent.reversed.take(greenGap).toSet();
 final spacedGreen=eligibleGreen.where((i)=>!greenBlocked.contains(i)).toList();
 final percent=(all.length-missing.length)*100/all.length;
 final chance=percent>=95?1.0:percent>=80 ? 0.95 : percent>=25 ? 0.9 : percent>=10 ? 0.95 : 0.98;
 final candidates=eligibleMissing.isNotEmpty &&
     (spacedGreen.isEmpty || missing.length<=5 || random.nextDouble()<chance)
     ? eligibleMissing : (spacedGreen.isNotEmpty ? spacedGreen : eligibleGreen);
 final ready=candidates.where((i)=>retry.containsKey(i)&&retry[i]!<=answered).toList()..sort((a,b)=>retry[a]!.compareTo(retry[b]!));
 if(ready.isNotEmpty)return ready.first;
 final weights=candidates.map((i)=>learningWeight(words[i],now)).toList();
 var draw=random.nextDouble()*weights.fold<double>(0,(a,b)=>a+b);
 for(var i=0;i<candidates.length;i++){draw-=weights[i];if(draw<0)return candidates[i];}
 return candidates.last;
}
