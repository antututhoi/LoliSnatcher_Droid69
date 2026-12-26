rclone --config /tmp/w/pc.conf hashsum md5 --download d:Boorus > /tmp/w/h.txt 2>/dev/null; python3 - <<'P'
import re
ok=bad=0
for l in open('/tmp/w/h.txt'):
    h,n=l.rstrip('\n').split('  ',1); m=re.search(r'([0-9a-f]{32})\.\w+$',n)
    if m and m[1]==h: ok+=1
    else: bad+=1; print('DIFF',h,n)
print('good',ok,'bad',bad)
P
p notes; adb logcat -d -b crash | tail -5
