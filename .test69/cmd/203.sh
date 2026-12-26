. .test69/lib.sh
R="rclone --config /tmp/w/pc.conf -q"
s(){ site "$1" "$2" "$3" "$4"; bash .test69/restart.sh '{"limit":10,"mod69SpeedLimit":0}' /tmp/w/$1.json >/dev/null; $R lsf -R --files-only fake: | sort > /tmp/w/a1; all; fin 60 | tail -1; sleep 6; $R lsf -R --files-only fake: | sort > /tmp/w/a2; comm -13 /tmp/w/a1 /tmp/w/a2 > /tmp/w/new; echo "== $1: $(wc -l < /tmp/w/new) new, anonymous $(grep -c anonymous /tmp/w/new)"; sed 's/.*\///' /tmp/w/new; }
s Safe Gelbooru https://safebooru.org "scenery no_humans kirby_(series)"
s Yande Moebooru https://yande.re "landscape rating:safe"
s Tbib Gelbooru https://tbib.org "scenery no_humans rating:safe"
s Derpi Philomena https://derpibooru.org "safe,scenery,no_pony"
s Twi BooruOnRails https://twibooru.org "safe,scenery"
s E926 e621 https://e926.net "scenery zero_pictured"
adb logcat -d -b crash | tail -5; adb logcat -d | grep flutter | grep -iE "Mod69ItemInfo|Exception" | cut -c1-200 | head
