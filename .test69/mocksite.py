"""A made-up picture site (same answers as a Danbooru type site) with plain coloured pictures."""
import hashlib, io, json, os, random, re, sys
from http.server import ThreadingHTTPServer, BaseHTTPRequestHandler
from urllib.parse import urlparse, parse_qs
from PIL import Image, ImageDraw
A=['aoki_studio','mizu_pen','lin_hua','ren_paints']; C=['starlight_garden','iron_harbor','sky_library']; H=['hana_(starlight)','captain_ayame','rei']
B='http://10.0.2.2:8088'; F={}; P=[]
for i in range(1,61):
    r=random.Random(i); im=Image.new('RGB',(1000,1300),tuple(r.randint(40,200) for _ in 'rgb')); d=ImageDraw.Draw(im)
    for _ in range(25): x,y,q=r.randint(0,1000),r.randint(0,1300),r.randint(20,160); d.ellipse([x-q,y-q,x+q,y+q],fill=tuple(r.randint(40,240) for _ in 'rgb'))
    d.text((60,60),str(i),fill='white',font_size=260)
    b=io.BytesIO(); im.save(b,'JPEG',quality=88); full=b.getvalue()+r.randbytes(r.randint(600_000,2_500_000)); m=hashlib.md5(full).hexdigest()
    im.thumbnail((300,390)); t=io.BytesIO(); im.save(t,'JPEG'); F[f'/o/{m}.jpg']=full; F[f'/t/{m}.jpg']=t.getvalue()
    a,c,h=A[i%4],C[i%3],H[i%3]; g=f'scenery batch{(i-1)//10}'
    P.append(dict(id=9000+i,file_url=f'{B}/o/{m}.jpg',large_file_url=f'{B}/o/{m}.jpg',preview_file_url=f'{B}/t/{m}.jpg',tag_string=f'{a} {c} {h} {g}',tag_string_general=g,tag_string_artist=a,tag_string_copyright=c,tag_string_character=h,tag_string_meta='',file_size=len(full),image_height=1300,image_width=1000,rating='g',score=1,source='',md5=m,uploader_id=1,created_at=f'2026-11-{i%28+1:02d}T10:{i%60:02d}:00.000-00:00',last_noted_at=None,last_commented_at=None))
for k,f in enumerate(sorted(os.listdir('/tmp/media')) if os.path.isdir('/tmp/media') else []):
    full=open('/tmp/media/'+f,'rb').read(); m=hashlib.md5(full).hexdigest(); e=f.rsplit('.',1)[1]; F[f'/o/{m}.{e}']=full
    im=Image.new('RGB',(300,300),(40+k*20,90,160)); ImageDraw.Draw(im).text((20,20),f,fill='white',font_size=36); t=io.BytesIO(); im.save(t,'JPEG'); F[f'/t/{m}.jpg']=t.getvalue()
    a,c=A[k%4],C[k%3]
    P.append(dict(P[0],id=9500+k,file_url=f'{B}/o/{m}.{e}',large_file_url=f'{B}/o/{m}.{e}',preview_file_url=f'{B}/t/{m}.jpg',tag_string=f'{a} {c} media',tag_string_general='media',tag_string_artist=a,tag_string_copyright=c,tag_string_character='',md5=m,file_size=len(full)))
P.reverse()
class S(BaseHTTPRequestHandler):
    def do_GET(s):
        u=urlparse(s.path); q=parse_qs(u.query); print(s.path[:150],flush=True)
        if u.path=='/posts.json':
            t=(q.get('tags') or [''])[0].split(); L=[p for p in P if all(str(p['id'])==x[3:] if x.startswith('id:') else ':' in x or x in p['tag_string'].split() for x in t)]
            n=int((q.get('limit')or['20'])[0]); g=max(1,int((q.get('page')or['1'])[0])); b=json.dumps(L[(g-1)*n:g*n]).encode(); ct='application/json'
        elif u.path=='/post.xml':
            # yande.re's format: no tag types here
            b=('<?xml version="1.0"?><posts count="5" offset="0">'+''.join(f'<post id="{p["id"]}" tags="{p["tag_string"]}" created_at="1790000000" score="1" md5="{p["md5"]}" file_url="{p["file_url"]}" sample_url="{p["file_url"]}" preview_url="{p["preview_file_url"]}" width="1000" height="1300" rating="s" source=""/>' for p in P if 'batch3' in p['tag_string'])+'</posts>').encode(); ct='application/xml'
        elif u.path=='/post.json':
            i=(q.get('tags')or[''])[0][3:]; L=[p for p in P if str(p['id'])==i]; T={}
            for p in L:
                T={p['tag_string_artist']:'artist',p['tag_string_copyright']:'copyright',p['tag_string_character']:'character',**{g:'general' for g in p['tag_string_general'].split()}}
            b=json.dumps({'posts':[{'id':int(i or 0)}],'tags':T}).encode(); ct='application/json'
        elif u.path in F: b=F[u.path]; ct={'mp4':'video/mp4','gif':'image/gif','png':'image/png','webm':'video/webm'}.get(u.path.rsplit('.',1)[1],'image/jpeg')
        elif u.path.endswith('.json'): b=b'[]'; ct='application/json'
        else: s.send_error(404); return
        s.send_response(200); s.send_header('Content-Type',ct); s.send_header('Content-Length',str(len(b))); s.end_headers(); s.wfile.write(b)
    def log_message(s,*a): pass
ThreadingHTTPServer(('0.0.0.0',8088),S).serve_forever()
