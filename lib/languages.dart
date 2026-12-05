import 'package:sqflite/sqflite.dart';

const sourceLanguage = 'de';
const defaultForeignLanguage = 'en';
const catalogFormatVersion = 3;

// Version 7: additive migration; book names and word IDs remain unchanged.
Future<void> addBookLanguage(DatabaseExecutor db) async {
  await db.execute('DROP TRIGGER IF EXISTS catalog_insert');
  await db.execute('DROP TRIGGER IF EXISTS catalog_update');
  await db.execute("ALTER TABLE books ADD COLUMN language TEXT NOT NULL DEFAULT 'en'");
  await db.execute('CREATE TRIGGER catalog_insert AFTER INSERT ON words BEGIN INSERT INTO books(name) SELECT NEW.book WHERE NOT EXISTS (SELECT 1 FROM books WHERE name=NEW.book); INSERT INTO units(book,name) SELECT NEW.book,NEW.unit WHERE NOT EXISTS (SELECT 1 FROM units WHERE book=NEW.book AND name=NEW.unit); END');
  await db.execute('CREATE TRIGGER catalog_update AFTER UPDATE OF book,unit ON words BEGIN INSERT INTO books(name) SELECT NEW.book WHERE NOT EXISTS (SELECT 1 FROM books WHERE name=NEW.book); INSERT INTO units(book,name) SELECT NEW.book,NEW.unit WHERE NOT EXISTS (SELECT 1 FROM units WHERE book=NEW.book AND name=NEW.unit); END');
}

bool validLanguageCode(Object? value) =>
    value is String && RegExp(r'^[a-z]{2,3}$').hasMatch(value) && value != sourceLanguage;

const languageNames = {'en':'Englisch','it':'Italienisch','fr':'Französisch','es':'Spanisch','ko':'Koreanisch','ja':'Japanisch','la':'Latein','pt':'Portugiesisch','tr':'Türkisch','zh':'Chinesisch'};
String languageName(String code) => languageNames[code] ?? code.toUpperCase();
Future<void> createLanguages(DatabaseExecutor db) async {
  await db.execute('CREATE TABLE IF NOT EXISTS languages(code TEXT PRIMARY KEY, name TEXT NOT NULL)');
  await db.insert('languages', {'code':'en','name':'Englisch'}, conflictAlgorithm:ConflictAlgorithm.ignore);
}
Future<List<Map<String,Object?>>> listLanguages(DatabaseExecutor db) async {
  final rows=(await db.query('languages')).toList();
  final known=rows.map((r)=>r['code']).toSet();
  for(final b in await db.query('books',distinct:true,columns:['language'])) {
    final code=b['language'] as String;
    if(known.add(code)) rows.add({'code':code,'name':languageName(code)});
  }
  return rows;
}
Future<void> ensureBookLanguage(DatabaseExecutor db,String book,String language) async {
  final old=await db.query('books',where:'name=?',whereArgs:[book]);
  if(old.isNotEmpty && old.first['language']!=language) throw FormatException('Buch $book gehört bereits zu einer anderen Sprache.');
  await db.insert('books',{'name':book,'language':language},conflictAlgorithm:ConflictAlgorithm.ignore);
}

Future<void> createLanguagePermissions(DatabaseExecutor db) async {
 await db.execute('CREATE TABLE IF NOT EXISTS child_languages(uid TEXT NOT NULL, code TEXT NOT NULL, PRIMARY KEY(uid,code))');
 await db.execute('CREATE TABLE IF NOT EXISTS language_permissions(uid TEXT PRIMARY KEY)');
}
Future<Set<String>> allowedLanguages(DatabaseExecutor db,String uid) async {
 if((await db.query('language_permissions',where:'uid=?',whereArgs:[uid])).isEmpty) return (await listLanguages(db)).map((r)=>r['code'] as String).toSet();
 return (await db.query('child_languages',where:'uid=?',whereArgs:[uid])).map((r)=>r['code'] as String).toSet();
}
Future<void> saveLanguagePermissions(DatabaseExecutor db,String uid,Iterable<String> codes) async {
 await db.insert('language_permissions',{'uid':uid},conflictAlgorithm:ConflictAlgorithm.ignore);
 await db.delete('child_languages',where:'uid=?',whereArgs:[uid]);
 for(final code in codes) {await db.insert('child_languages',{'uid':uid,'code':code});}
}
Future<void> migrateLanguagePermissions(DatabaseExecutor db) async {
 await createLanguagePermissions(db);
 final codes=(await listLanguages(db)).map((r)=>r['code'] as String).toList();
 for(final child in await db.query('children')) {await saveLanguagePermissions(db,child['uid'] as String,codes);}
}


// Version 10: make catalog triggers independent of
// the conflict strategy of the outer SQL statement.
Future<void> migrateCatalogTriggers(DatabaseExecutor db) async {
  await db.execute('DROP TRIGGER IF EXISTS catalog_insert');
  await db.execute('DROP TRIGGER IF EXISTS catalog_update');
  await db.execute('CREATE TRIGGER catalog_insert AFTER INSERT ON words BEGIN INSERT INTO books(name) SELECT NEW.book WHERE NOT EXISTS (SELECT 1 FROM books WHERE name=NEW.book); INSERT INTO units(book,name) SELECT NEW.book,NEW.unit WHERE NOT EXISTS (SELECT 1 FROM units WHERE book=NEW.book AND name=NEW.unit); END');
  await db.execute('CREATE TRIGGER catalog_update AFTER UPDATE OF book,unit ON words BEGIN INSERT INTO books(name) SELECT NEW.book WHERE NOT EXISTS (SELECT 1 FROM books WHERE name=NEW.book); INSERT INTO units(book,name) SELECT NEW.book,NEW.unit WHERE NOT EXISTS (SELECT 1 FROM units WHERE book=NEW.book AND name=NEW.unit); END');
}
