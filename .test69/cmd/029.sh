p tap 400 1640; sleep 8; p notes | grep loli; p key 3; sleep 1
adb shell dumpsys battery unplug; adb shell input keyevent 223; adb shell dumpsys deviceidle force-idle | tail -1; date +%T
for i in $(seq 34); do sleep 15; n=$(p notes | grep loli | tail -1); echo "$(date +%T) $n | $(adb shell dumpsys deviceidle get deep | tr -d '\r')"; echo "$n" | grep -q finished && break; done
adb shell dumpsys deviceidle unforce >/dev/null; adb shell dumpsys battery reset; adb shell input keyevent 224; adb shell wm dismiss-keyguard; sleep 8
rclone --config /tmp/w/pc.conf lsf --format sp d:Boorus; echo "-- batch2:"; rclone --config /tmp/w/pc.conf lsf --format sp d:Boorus/batch2
p notes; adb logcat -d | grep -E "FATAL|ANR in" | head
