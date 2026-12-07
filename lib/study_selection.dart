import 'dart:math';
import 'learning_profiles.dart';

int pickStudyWord(List<Map<String,Object?>> words,List<int> recent,Map<int,int> retry,int answered,Random random,int now){
 final all=List.generate(words.length,(i)=>i);
 final missing=all.where((i)=>(words[i]['streak'] as int)<3).toList();
 final percent=(all.length-missing.length)*100/all.length;
 final chance=percent>=95?1.0:percent>=80 ? 0.95 : percent>=50 ? 0.9 : 0.8;
 final pool=missing.isNotEmpty&&(missing.length<=5||random.nextDouble()<chance)?missing:all.where((i)=>!missing.contains(i)).toList();
 final eligible=pool.isEmpty?all:pool;
 var candidates=eligible.where((i)=>!recent.contains(i)).toList();
 if(candidates.isEmpty)candidates=eligible.where((i)=>recent.isEmpty||i!=recent.last).toList();
 if(candidates.isEmpty)candidates=eligible;
 final ready=candidates.where((i)=>retry.containsKey(i)&&retry[i]!<=answered).toList()..sort((a,b)=>retry[a]!.compareTo(retry[b]!));
 if(ready.isNotEmpty)return ready.first;
 final weights=candidates.map((i)=>learningWeight(words[i],now)).toList();
 var draw=random.nextDouble()*weights.fold<double>(0,(a,b)=>a+b);
 for(var i=0;i<candidates.length;i++){draw-=weights[i];if(draw<0)return candidates[i];}
 return candidates.last;
}
