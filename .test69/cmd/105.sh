. .test69/lib.sh
R="rclone --config /tmp/key/pc.conf -q"
g(){ $R lsf -R --files-only --format sp gdrive: > /tmp/w/g1; echo "on Google Drive: $(wc -l < /tmp/w/g1), copies (1): $(grep -c '([0-9]*)\.' /tmp/w/g1), same name twice: $(cut -d';' -f2 /tmp/w/g1 | sort | uniq -d | wc -l), empty: $(grep -c '^0;' /tmp/w/g1)"; $R lsf --dirs-only gdrive:; }
g; $R hashsum md5 --download gdrive: | python3 -c "
import re,sys
L=[l.split('  ',1) for l in sys.stdin]; print('undamaged',sum(h in n for h,n in L),'of',len(L))"
adb logcat -d | grep -iE "GoLog|rclone|RcloneProvider|VfsCache|KeepAlive" | grep -v NotificationListener | cut -c1-190 | tail -15
echo "== again, screen on, as original (writes over the same files)"
bash .test69/sql.sh "update BooruItem set isSnatched=0"; bash .test69/restart.sh '{}'
adb logcat -c; date +%T; panel; p tap 238 1959; sleep 1; p shot a; p tap 350 1420; sleep 2; p shot b; fin 85
for i in $(seq 20); do sleep 4; p notes | grep -q uploading || break; done; g
adb logcat -d -v time | grep "Image written" | cut -c7-18 | tr '\n' ' '
