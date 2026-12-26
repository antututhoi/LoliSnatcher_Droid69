. .test69/lib.sh
R="rclone --config /tmp/key/pc.conf"
mkdir -p /tmp/w/sp; for i in $(seq 30); do head -c 1500000 /dev/urandom > /tmp/w/sp/$i.bin; done
s=$(date +%s); $R copy /tmp/w/sp gdrive:speed --transfers 1 --checkers 1 -vv 2> /tmp/w/sp.log; echo "rclone alone on the PC side: 30 files in $(( $(date +%s)-s )) s"
echo "limit answers: $(grep -ciE 'rateLimitExceeded|userRateLimit|quota' /tmp/w/sp.log)"; grep -iE "pacer|rate|quota" /tmp/w/sp.log | sed -E 's/https?:\S+//g' | cut -c1-230 | sort | uniq -c | sort -rn | head -6
$R purge gdrive:speed -q
echo "== converting"
site Mock Danbooru http://10.0.2.2:8088 media
bash .test69/restart.sh '{"mod69UseHelper":true}' /tmp/w/Mock.json; pick fake Boorus; bash .test69/restart.sh '{}'; adb logcat -c
p shot a; all; sleep 3; p shot b; fin 90; sleep 10; p shot c
mkdir -p /tmp/w/conv; $R copy fake: /tmp/w/conv -q --include "*/media/**" --include "media/**"; find /tmp/w/conv -type f | while read f; do echo "$(stat -c %s "$f") $(ffprobe -v error -show_entries stream=codec_type,codec_name,width,height -of csv=p=0 "$f" | tr '\n' ' ') $(basename "$f")"; done
curl -s "http://127.0.0.1:8088/posts.json?tags=media" | python3 -c "
import json,sys
for p in json.load(sys.stdin): print('original',p['file_size'],p['md5'],p['file_url'][-4:])"
adb logcat -d | grep -E "Mod69Helper|FATAL" | cut -c1-200 | tail
