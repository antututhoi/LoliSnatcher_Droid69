adb logcat -c
p tap 350 1331; sleep 1; p shot start
st(){ echo "$(date +%T) server=$(find /tmp/drive/enc -type f | wc -l) cache=$(adb shell ls /data/data/$LS/cache/mod69_dl 2>/dev/null | wc -l)"; p notes; }
for i in 1 2 3; do st; sleep 2; done
adb shell cmd statusbar expand-notifications; sleep 2; p shot bar; adb shell cmd statusbar collapse
echo HOME; p key 3; adb shell am start -a android.settings.SETTINGS >/dev/null; for i in 1 2 3; do st; sleep 4; done; p shot other
echo SCREEN OFF; adb shell dumpsys battery unplug; adb shell input keyevent 223; adb shell dumpsys deviceidle force-idle
for i in $(seq 1 20); do st; sleep 8; done
adb shell dumpsys deviceidle unforce; adb shell dumpsys battery reset; adb shell input keyevent 224; adb shell wm dismiss-keyguard; sleep 2
adb shell cmd statusbar expand-notifications; sleep 2; p shot bar2; adb shell cmd statusbar collapse
adb shell monkey -p $LS -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1; sleep 3; p shot back
rclone --config /tmp/w/pc.conf lsf -R --format sp d:
adb logcat -d -v time | grep -iE "$LS|flutter|rsaf|AndroidRuntime" | grep -iE "error|exception|fail|FATAL|Written" | cut -c1-220 | tail -60
