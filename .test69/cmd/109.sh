R="rclone --config /tmp/key/pc.conf -q"
UA="Mozilla/5.0 (Android 16; Mobile)"
python3 - <<'P'
import json,subprocess,re,urllib.parse as U,time
R=['rclone','--config','/tmp/key/pc.conf','-q']
fs=subprocess.run(R+['lsf','-R','--files-only','fake:'],capture_output=True,text=True).stdout.splitlines()
def get(u):
    time.sleep(.7); return subprocess.run(['curl','-s','-m','15','-A','Mozilla/5.0 (Android 16; Mobile)',u],capture_output=True,text=True).stdout
for name,key in(('yande','landscape rating'),('tbib','scenery no_humans rating')):
    n=a=c=0
    for f in [x for x in fs if key in x][:10]:
        m=re.search('[0-9a-f]{32}',f)[0]
        if name=='yande':
            d=json.loads(get(f'https://yande.re/post.json?api_version=2&include_tags=1&limit=1&tags=md5:{m}') or '{}'); T=d.get('tags',{}) if isinstance(d,dict) else {}; v=list(T.values()); ar='artist' in v; co='copyright' in v
        else:
            x=get(f'https://tbib.org/index.php?page=dapi&s=post&q=index&limit=1&tags=md5:{m}'); i=re.search(r' id="(\d+)"',x); h=get(f'https://tbib.org/index.php?page=post&s=view&id={i[1]}') if i else ''; ar='tag-type-artist' in h; co='tag-type-copyright' in h
        n+=1; a+=ar; c+=co
    print(name,'checked',n,'site knows the artist for',a,'and the parody for',c)
P
echo "Google before: $($R lsf -R --files-only gdrive: | wc -l) files"; $R purge gtest:69test --drive-use-trash=false; sleep 3; echo "left on the test account: $($R lsf -R gtest: | wc -l)"
