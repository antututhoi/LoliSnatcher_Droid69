. .test69/lib.sh
R="rclone --config /tmp/w/pc.conf -q"; UA="Mozilla/5.0 (Android 16; Mobile)"
curl -s -m 25 -A "$UA" -o /dev/null -w 'yande.re answers: %{http_code} %{time_total}s\n' "https://yande.re/post.xml?tags=landscape+rating:safe&limit=3"
s(){ site "$1" "$2" "$3" "$4"; bash .test69/restart.sh '{"limit":10,"mod69SpeedLimit":0}' /tmp/w/$1.json >/dev/null; sleep 5; $R lsf -R --files-only fake: | sort > /tmp/w/a1; all; fin 40 | tail -1; sleep 6; $R lsf -R --files-only fake: | sort > /tmp/w/a2; echo "== $1"; comm -13 /tmp/w/a1 /tmp/w/a2 | sed 's/.*\///'; }
s MockMoe Moebooru http://10.0.2.2:8088 batch3
s Yande Moebooru https://yande.re "landscape rating:safe"
adb logcat -d -b crash | tail -3
