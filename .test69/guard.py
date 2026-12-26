"""Before anything is sent back: remove every text that holds a piece of the Google key."""
import os, re, sys
bad=[r'ya29\.[\w.-]+', r'1//0[\w-]+', r'"?(access|refresh)_token"?\s*[:=]\s*\S+', r'client_secret\s*=\s*\S+', r'[\w.+-]+@gmail\.com']
try: bad+=[re.escape(x) for x in re.findall(r'[\w./-]{20,}',open('/tmp/key/g.conf').read()) if 'googleapis' not in x]
except OSError: pass
for d,_,fs in os.walk(sys.argv[1]):
    for f in fs:
        if f.endswith('.jpg'): continue
        p=os.path.join(d,f); t=open(p,errors='replace').read(); n=t
        for b in bad: n=re.sub(b,'[HIDDEN]',n)
        if n!=t: open(p,'w').write(n)
