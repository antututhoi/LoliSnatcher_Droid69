. .test69/lib.sh
R="rclone --config /tmp/w/pc.conf -q"
UA="Mozilla/5.0 (Android 16; Mobile)"
for u in "https://yande.re/post.xml?tags=landscape+rating:safe&limit=3&page=1" "https://yande.re/post.json?api_version=2&include_tags=1&limit=1&tags=id:1273228"; do curl -s -m 25 -A "$UA" -o /tmp/w/o -w '%{http_code} %{time_total}s\n' "$u"; head -c 300 /tmp/w/o; echo; done
site Yande Moebooru https://yande.re "landscape rating:safe"; adb logcat -c; bash .test69/restart.sh '{"limit":10,"mod69SpeedLimit":0}' /tmp/w/Yande.json >/dev/null; sleep 15; p ui | head -14
adb logcat -d | grep flutter | grep -iE "error|exception|timeout|yande" | cut -c1-220 | head -12
all; fin 50 | tail -1; sleep 5; $R lsf -R --files-only fake: | grep "landscape rating" | sed 's/.*\///'
