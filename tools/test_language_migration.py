# Execute actual migration SQL extracted from Dart against SQLite.
import re, sqlite3
from pathlib import Path
root=Path(__file__).resolve().parents[1]
main=(root/'lib/main.dart').read_text()
migration=(root/'lib/languages.dart').read_text()
def statements(source):
    return [m[1] or m[2] for m in re.finditer(r'''db\.execute\('([^']*)'\)|db\.execute\("([^"]*)"\)''',source)]
for existing in (False,True):
    db=sqlite3.connect(':memory:')
    db.execute('PRAGMA foreign_keys=ON')
    for sql in statements(main):
        if sql.startswith(('CREATE TABLE words','CREATE TABLE progress','CREATE TABLE IF NOT EXISTS books','CREATE TABLE IF NOT EXISTS units','INSERT OR IGNORE INTO books','INSERT OR IGNORE INTO units','CREATE TRIGGER')):
            db.execute(sql)
    if existing:
        db.execute("INSERT INTO books(name) VALUES('Empty')")
        db.execute("INSERT INTO words VALUES(42,'MORE! 4','Unit 1','house','Haus','')")
        db.execute("INSERT INTO progress VALUES(42,'child','EN → DE','Karteikarten',3,100,4,3)")
    before=db.execute('SELECT * FROM progress').fetchall()
    for sql in statements(migration): db.execute(sql)
    assert db.execute('SELECT * FROM progress').fetchall()==before
    assert all(r[0]=='en' for r in db.execute('SELECT language FROM books'))
    if existing: assert db.execute('SELECT id FROM words').fetchone()==(42,)
    db.execute("INSERT INTO words VALUES(43,'New','Unit 1','cat','Katze','')")
    db.execute("UPDATE words SET book='Moved' WHERE id=43")
    assert db.execute("SELECT language FROM books WHERE name='Moved'").fetchone()==('en',)
    assert db.execute('PRAGMA integrity_check').fetchone()==('ok',)
    assert not db.execute('PRAGMA foreign_key_check').fetchall()
print('SQLite migration: fresh and existing catalog passed')
