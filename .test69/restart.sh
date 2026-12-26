# restart.sh '{"setting": value}' : close the app, change settings, open it again
D=/data/data/$LS/LoliSnatcher/config; adb shell am force-stop $LS; adb shell cat $D/settings.json > /tmp/w/s.json
python3 -c "import json,sys; s=json.load(open('/tmp/w/s.json')); s.update(json.loads(sys.argv[1])); json.dump(s,open('/tmp/w/settings.json','w'))" "$1"
adb push /tmp/w/settings.json $D/ >/dev/null; [ -n "$2" ] && adb push "$2" $D/boorus/ >/dev/null
adb shell "sqlite3 $D/store.db 'delete from TabRestore'" 2>/dev/null
U=$(adb shell stat -c %U /data/data/$LS | tr -d '\r'); adb shell chown -R $U:$U /data/data/$LS/LoliSnatcher; adb shell restorecon -R /data/data/$LS 2>/dev/null
adb shell monkey -p $LS -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1; sleep 15
