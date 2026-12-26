. .test69/lib.sh
bash .test69/restart.sh '{}' ; all; p shot n; fin 40; adb shell "ls /sdcard/Boorus/scenery" > /tmp/w/n; echo "normal folder: $(wc -l < /tmp/w/n), copies $(grep -c '([0-9]*)\.' /tmp/w/n)"; head -2 /tmp/w/n
adb shell "sqlite3 -version" 2>/dev/null
bash .test69/sql.sh "update BooruItem set isSnatched=0"; adb shell rm -f /data/data/$LS/app_flutter/mod69_saved_folders.json
bash .test69/restart.sh '{}'; pick gdrive Boorus; p shot b; rclone --config /tmp/key/pc.conf lsf gdrive: 2>/dev/null
bash .test69/restart.sh '{}'; adb logcat -c; all; sleep 6; p notes; p key 3; sleep 1
adb shell dumpsys battery unplug; adb shell input keyevent 223; adb shell dumpsys deviceidle force-idle | tail -1
fin 80
adb shell dumpsys deviceidle unforce >/dev/null; adb shell dumpsys battery reset; adb shell input keyevent 224; adb shell wm dismiss-keyguard
for i in $(seq 12); do sleep 5; p notes | grep -q uploading || break; done; p notes
rclone --config /tmp/key/pc.conf lsf -R --files-only --format sp gdrive:Boorus 2>/dev/null > /tmp/w/g1; echo "on Google Drive: $(wc -l < /tmp/w/g1), copies $(grep -c '([0-9]*)\.' /tmp/w/g1), same name twice: $(cut -d';' -f2 /tmp/w/g1 | sort | uniq -d | wc -l)"; head -3 /tmp/w/g1
adb logcat -d | grep -iE "rsaf" | grep -iE "error|rate|fail|40[0-9]" | cut -c1-200 | tail
