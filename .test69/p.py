#!/usr/bin/env python3
"""Small phone helper: p ui | p tapt TEXT [n] | p tap X Y | p hold X Y [ms] | p swipe X Y X2 Y2 [ms] | p text T | p key K | p shot NAME | p wait TEXT [s] | p notes"""
import subprocess as S, sys, re, io, os, time, html
A=lambda *a:S.run(['adb','shell',*a],capture_output=True,text=True).stdout
def nodes():
    for _ in range(4):
        A('uiautomator','dump','/data/local/tmp/u.xml'); x=A('cat','/data/local/tmp/u.xml')
        if '<node' in x: break
        time.sleep(1)
    out=[]
    for m in re.finditer(r'<node ([^>]*)>',x):
        a=dict(re.findall(r'([\w-]+)="([^"]*)"',m[1])); t=html.unescape(a.get('text')or a.get('content-desc')or a.get('hint')or'')
        b=list(map(int,re.findall(r'\d+',a.get('bounds','0 0 0 0'))))[:4]
        out.append((t.replace('\n',' / '),b,a.get('clickable')=='true',a.get('checked')=='true',a.get('class','').split('.')[-1]))
    return out
def find(t,n=0):
    N=nodes(); L=[x for x in N if x[0].lower()==t.lower()] or [x for x in N if t.lower() in x[0].lower()]
    return L[n] if len(L)>n else None
c=sys.argv[1]; v=sys.argv[2:]
if c=='ui':
    for t,b,k,ch,cl in nodes():
        if t or k or cl in('EditText','Switch'): print(b,'*'if k else' ','[x]'if ch else'   ',cl,'|',t[:160])
elif c=='tapt':
    x=find(v[0],int(v[1]) if len(v)>1 else 0)
    if not x: print('NOT FOUND',v[0]); sys.exit(1)
    b=x[1]; print('tap',x[0][:60],b); A('input','tap',str((b[0]+b[2])//2),str((b[1]+b[3])//2)); time.sleep(1)
elif c=='tap': A('input','tap',*v); time.sleep(1)
elif c=='hold': A('input','swipe',v[0],v[1],v[0],v[1],v[2] if len(v)>2 else '900'); time.sleep(1)
elif c=='swipe': A('input','swipe',*v); time.sleep(1)
elif c=='text': A('input','text',"'"+v[0].replace(' ','%s')+"'")
elif c=='key': A('input','keyevent',*v); time.sleep(.7)
elif c=='wait':
    e=time.time()+(int(v[1]) if len(v)>1 else 30)
    while time.time()<e:
        if find(v[0]): print('seen',v[0]); break
        time.sleep(1)
    else: print('NOT SEEN',v[0]); sys.exit(1)
elif c=='shot':
    from PIL import Image
    d=S.run(['adb','exec-out','screencap','-p'],capture_output=True).stdout
    i=Image.open(io.BytesIO(d)).convert('RGB'); i.thumbnail((560,1300)); i.save(os.path.join(os.environ.get('OUT','.'),v[0]+'.jpg'),quality=72)
elif c=='notes':
    d=A('dumpsys','notification','--noredact')
    for r in re.split(r'NotificationRecord\(',d)[1:]:
        pk=re.search(r'pkg=(\S+)',r); 
        if pk and re.search('loli|rsaf',pk[1],re.I):
            g=lambda k:(re.search(r'android\.'+k+r'=(?:\w+ )?\(?(.*?)\)?\n',r) or [0,''])[1]
            print(pk[1],'|',g('title'),'|',g('text'),'|',g('subText'),'| bar',g('progress'),'/',g('progressMax'))
