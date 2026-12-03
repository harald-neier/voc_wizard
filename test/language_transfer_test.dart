import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import '../lib/data_transfer.dart';

void main() {
  String packet(int version, Map<String,Object?> book) => jsonEncode({
    'format':'voc-wizard','version':version,'kind':'learning',
    'tables':{for(final table in catalogTables)table:table=='books'?[book]:[]}
  });
  test('legacy catalog defaults to English', () async {
    final data=await readTransfer(packet(1,{'name':'MORE! 4'}),false);
    expect(data['books']!.single['language'],'en');
  });
  test('version 2 requires language and preserves English', () async {
    final data=await readTransfer(packet(2,{'name':'MORE! 4','language':'en'}),false);
    expect(data['books']!.single['language'],'en');
    await expectLater(readTransfer(packet(2,{'name':'MORE! 4'}),false),throwsFormatException);
    expect((await readTransfer(packet(2,{'name':'Italiano','language':'it'}),false))['books']!.single['language'],'it');
  });
  test('backup v3 preserves language names and explicit empty permissions', () async {
    final tables={for(final table in backupTables)table:<Map<String,Object?>>[]};
    tables['languages']!.add({'code':'it','name':'Italiano'});
    tables['children']!.add({'uid':'kid','name':'Kind'});
    tables['language_permissions']!.add({'uid':'kid'});
    final data=await readTransfer(jsonEncode({'format':'voc-wizard','version':3,'kind':'backup','tables':tables}),true);
    expect(data['languages']!.single['name'],'Italiano');
    expect(data['language_permissions']!.single['uid'],'kid');
    expect(data['child_languages'],isEmpty);
    tables['child_languages']!.add({'uid':'unknown','code':'it'});
    await expectLater(readTransfer(jsonEncode({'format':'voc-wizard','version':3,'kind':'backup','tables':tables}),true),throwsFormatException);
  });
  test('old backup without permissions remains readable', () async {
    final tables={for(final table in backupTables.where((t)=>!['languages','language_permissions','child_languages'].contains(t)))table:[]};
    final data=await readTransfer(jsonEncode({'format':'voc-wizard','version':2,'kind':'backup','tables':tables}),true);
    expect(data['language_permissions'],isEmpty);
  });
}
