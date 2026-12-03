import 'package:flutter_test/flutter_test.dart';
import '../lib/csv_transfer.dart';
void main(){
 test('Italian CSV has localized header and retains values',(){
  final rows=<Map<String,Object?>>[{'book':'Duolingo Italienisch','unit':'Unit 1','en':'acqua','de':'Wasser','example':''}];
  final parsed=parseCsv(encodeCsv(rows,language:'it'),';');
  expect(parsed.first,['Buch','Unit','Italienisch','Deutsch','Beispielsatz']);
  expect(parsed[1],['Duolingo Italienisch','Unit 1','acqua','Wasser','']);
 });
}
