import sqlite3,re
from pathlib import Path
root=Path(__file__).resolve().parents[1]
db=sqlite3.connect(':memory:');db.execute('PRAGMA foreign_keys=ON')
for file in ['main.dart','learning_profiles.dart','children.dart','languages.dart']:
 s=(root/'lib'/file).read_text()
 for a,b in re.findall(r'''db\.execute\('([^']*)'\)|db\.execute\("([^"]*)"\)''',s):
  sql=a or b
  if sql.startswith(('CREATE TABLE','CREATE TRIGGER','ALTER TABLE','DROP TRIGGER')): db.execute(sql)
db.execute("INSERT INTO children VALUES('a','A')")
db.execute("INSERT INTO children VALUES('b','B')")
for uid,codes in [('a',['en','it']),('b',['en'])]:
 db.execute('INSERT INTO language_permissions VALUES(?)',(uid,));db.executemany('INSERT INTO child_languages VALUES(?,?)',[(uid,c) for c in codes])
db.execute("INSERT INTO books VALUES('Italian','it')")
db.execute("INSERT INTO words VALUES(1,'Italian','Unit 1','acqua','Wasser','')")
db.execute("INSERT INTO words VALUES(2,'English','Unit 1','water','Wasser','')")
db.execute("INSERT INTO progress VALUES(1,'a','DE → EN','Schriftlich',1,0,1,1,2)")
db.execute("INSERT INTO learning_profiles VALUES(1,'P','a')")
db.execute("INSERT INTO learning_units VALUES(1,'Italian','Unit 1',1)")
assert db.execute("SELECT code FROM child_languages WHERE uid='b'").fetchall()==[('en',)]
query=re.search(r"rawQuery\('(SELECT w\.\*, COALESCE.*?)',",(root/'lib/progress_view.dart').read_text()).group(1)
assert len(db.execute(query,('a','DE → EN','Schriftlich','it')).fetchall())==1
assert len(db.execute(query,('a','DE → EN','Schriftlich','en')).fetchall())==1
for table,where in [('progress','word IN (SELECT id FROM words WHERE book=?)'),('learning_units','book=?'),('words','book=?'),('units','book=?'),('books','name=?')]: db.execute(f'DELETE FROM {table} WHERE {where}',('Italian',))
assert db.execute('SELECT id FROM words').fetchall()==[(2,)]
assert not db.execute('SELECT * FROM progress').fetchall()
assert not db.execute('SELECT * FROM learning_units').fetchall()
assert not db.execute('PRAGMA foreign_key_check').fetchall()
print('SQLite permission schema, feedback filtering and book deletion passed')
