from http.server import ThreadingHTTPServer, SimpleHTTPRequestHandler
import sqlite3,json,datetime,os,uuid,threading
from pathlib import Path
os.chdir(Path(__file__).parent)
DB=os.environ.get('VSIS_DB','vsis.sqlite3'); lock=threading.Lock()
def db():
 c=sqlite3.connect(DB);c.row_factory=sqlite3.Row;return c
with db() as c:
 c.executescript('CREATE TABLE IF NOT EXISTS records(id TEXT PRIMARY KEY, level TEXT, operation TEXT, year INTEGER, cause TEXT, summary TEXT, created TEXT); CREATE TABLE IF NOT EXISTS posts(id TEXT PRIMARY KEY, note TEXT, emoji TEXT, created TEXT); CREATE TABLE IF NOT EXISTS votes(post TEXT, voter TEXT, value INTEGER, PRIMARY KEY(post,voter)); CREATE TABLE IF NOT EXISTS hidden(id TEXT PRIMARY KEY);')
CAUSES=['Combat-related death','Suicide','Other death','Cause unknown','Nonfatal incident']
EMOJI=['','👍','❤️','🕊️','🇨🇦','💬','⭐']
def prune(c):
 c.execute("DELETE FROM posts WHERE created <= datetime('now','-6 months')")
 c.execute('DELETE FROM posts WHERE id IN (SELECT id FROM posts ORDER BY created DESC,id DESC LIMIT -1 OFFSET 50000)')
 c.execute('DELETE FROM votes WHERE post NOT IN (SELECT id FROM posts)')
class Handler(SimpleHTTPRequestHandler):
 def translate_path(self,path):
  return str(Path(__file__).parent / 'public' / ('index.html' if path.split('?')[0]=='/' else Path(path.split('?')[0]).name))
 def reply(self,data,status=200):
  b=json.dumps(data).encode();self.send_response(status);self.send_header('Content-Type','application/json');self.send_header('Cache-Control','no-store');self.send_header('Content-Length',str(len(b)));self.end_headers();self.wfile.write(b)
 def do_GET(self):
  if self.path!='/api/state':return super().do_GET()
  with lock,db() as c:
   prune(c);r=[dict(x) for x in c.execute('SELECT * FROM records WHERE id NOT IN (SELECT id FROM hidden) ORDER BY created DESC')];p=[dict(x) for x in c.execute('SELECT p.*, (SELECT count(*) FROM votes WHERE post=p.id AND value=1) likes,(SELECT count(*) FROM votes WHERE post=p.id AND value=-1) dislikes FROM posts p WHERE id NOT IN (SELECT id FROM hidden) ORDER BY created DESC,id DESC LIMIT 200')]
   self.reply({'records':r,'posts':p,'postCount':c.execute('SELECT count(*) FROM posts').fetchone()[0]})
 def do_POST(self):
  try:
   n=int(self.headers.get('Content-Length','0'));assert 0<n<=16000
   d=json.loads(self.rfile.read(n));assert isinstance(d,dict)
   with lock,db() as c:
    prune(c);now=datetime.datetime.now(datetime.timezone.utc).strftime('%Y-%m-%d %H:%M:%S');id=uuid.uuid4().hex
    if self.path=='/api/record':
     assert d.get('consent') is True and d['level'] in ['Strategic','Operational','Tactical'] and d['cause'] in CAUSES
     assert 1900<=int(d['year'])<=2100 and 0<len(d['operation'])<=100 and 0<len(d['summary'])<=1500
     c.execute('INSERT INTO records VALUES(?,?,?,?,?,?,?)',(id,d['level'],d['operation'],int(d['year']),d['cause'],d['summary'],now))
    elif self.path=='/api/post':
     assert d.get('consent') is True and 0<len(d['note'].strip())<=200 and d['emoji'] in EMOJI
     assert all(ord(ch)<128 or ch.isalpha() for ch in d['note'])
     c.execute('INSERT INTO posts VALUES(?,?,?,?)',(id,d['note'],d['emoji'],now));prune(c)
    elif self.path=='/api/vote':
     assert d['value'] in [-1,1] and len(d['voter'])==36 and c.execute('SELECT 1 FROM posts WHERE id=?',(d['post'],)).fetchone()
     c.execute('INSERT OR REPLACE INTO votes VALUES(?,?,?)',(d['post'],d['voter'],d['value']))
    else:return self.reply({'error':'Unknown endpoint'},404)
   self.reply({'ok':True,'id':id})
  except (AssertionError,ValueError,KeyError,TypeError):self.reply({'error':'Invalid entry'},400)
if __name__=='__main__':ThreadingHTTPServer(('127.0.0.1',8000),Handler).serve_forever()
