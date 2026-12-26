. .test69/lib.sh
R="rclone --config /tmp/key/pc.conf -q"
site Mock Danbooru http://10.0.2.2:8088 batch3; bash .test69/restart.sh '{}' /tmp/w/Mock.json; all; sleep 6; p key 3
adb shell am set-standby-bucket $LS restricted; adb shell cmd appops set $LS RUN_ANY_IN_BACKGROUND ignore; adb shell dumpsys battery unplug; adb shell cmd power set-mode 1 >/dev/null; adb shell input keyevent 223; adb shell dumpsys deviceidle force-idle | tail -1; sleep 150
echo "restricted, before opening: $($R lsf -R --files-only fake: | grep -c batch3/) of 10; notification: $(p notes | grep loli)"
adb shell dumpsys deviceidle unforce >/dev/null; adb shell input keyevent 224; adb shell wm dismiss-keyguard; adb shell cmd appops set $LS RUN_ANY_IN_BACKGROUND allow; adb shell am set-standby-bucket $LS active; adb shell cmd power set-mode 0 >/dev/null; adb shell dumpsys battery reset; open_app; sleep 3; p shot a; fin 40 | tail -2; echo "after opening: $($R lsf -R --files-only fake: | grep -c batch3/) of 10"
s(){ site "$1" "$2" "$3" "$4"; bash .test69/restart.sh '{"limit":10,"mod69SpeedLimit":0}' /tmp/w/$1.json; $R lsf -R --files-only fake: | sort > /tmp/w/a1; all; fin 45 | tail -1; sleep 6; $R lsf -R --files-only fake: | sort > /tmp/w/a2; echo "== $1: $(comm -13 /tmp/w/a1 /tmp/w/a2 | wc -l) new files, md5 in name: $(comm -13 /tmp/w/a1 /tmp/w/a2 | grep -cE '[0-9a-f]{32}'), anonymous: $(comm -13 /tmp/w/a1 /tmp/w/a2 | grep -c anonymous)"; comm -13 /tmp/w/a1 /tmp/w/a2 | sed 's/.*\///' | head -4; }
s E926 e621 https://e926.net "scenery zero_pictured"
s Derpi Philomena https://derpibooru.org "safe,scenery,no_pony"
s Yande Moebooru https://yande.re "landscape rating:safe"
s Tbib Gelbooru https://tbib.org "scenery no_humans rating:safe"
s Twi BooruOnRails https://twibooru.org "safe,scenery"
