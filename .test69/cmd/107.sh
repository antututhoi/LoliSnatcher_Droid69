. .test69/lib.sh
R="rclone --config /tmp/key/pc.conf -q"
bash .test69/restart.sh '{}'; panel; p tap 238 1959; sleep 1; p shot a; p tapt x 2>/dev/null; p tap 350 1163; sleep 1; p shot b; fin 8; echo "converted files, second download:"; $R lsf -R --files-only fake: | grep -c media/; $R lsf -R --files-only fake: | grep -c '([0-9]*)\.'
bat(){ echo "== $1"; adb logcat -c; all; sleep 6; p key 3; sleep 1; eval "$2"; adb shell input keyevent 223; adb shell dumpsys deviceidle force-idle | tail -1; adb shell "settings get global low_power; am get-standby-bucket $LS; cmd appops get $LS RUN_ANY_IN_BACKGROUND" | tr '\n' ' '; echo; fin 60 | awk 'NR%4==1||/finished/'; adb shell dumpsys deviceidle unforce >/dev/null; adb shell input keyevent 224; adb shell wm dismiss-keyguard; sleep 6; echo "files: $($R lsf -R --files-only fake: | grep -c "$3/")"; adb logcat -d | grep -iE "$LS" | grep -iE "Force stopping|has died|kill|freez|timeout" | cut -c1-170 | head -5; }
site Mock Danbooru http://10.0.2.2:8088 batch0; bash .test69/restart.sh '{"mod69UseHelper":false,"mod69SpeedLimit":200}' /tmp/w/Mock.json
bat "battery saver on, 8% battery, screen off" 'adb shell dumpsys battery unplug; adb shell dumpsys battery set level 8; adb shell cmd power set-mode 1 >/dev/null; adb shell settings put global low_power 1' batch0
site Mock Danbooru http://10.0.2.2:8088 batch1; bash .test69/restart.sh '{}' /tmp/w/Mock.json
bat "battery saver + app set to Restricted" 'adb shell am set-standby-bucket $LS restricted; adb shell cmd appops set $LS RUN_ANY_IN_BACKGROUND ignore' batch1
adb shell cmd appops set $LS RUN_ANY_IN_BACKGROUND allow
adb shell am set-standby-bucket $LS active; adb shell cmd appops set $RS RUN_ANY_IN_BACKGROUND ignore; adb shell dumpsys deviceidle whitelist -$RS >/dev/null
site Mock Danbooru http://10.0.2.2:8088 batch2; bash .test69/restart.sh '{}' /tmp/w/Mock.json
bat "RSAF without the battery permission and Restricted" 'adb shell am set-standby-bucket $RS restricted' batch2
adb shell cmd appops set $RS RUN_ANY_IN_BACKGROUND allow; adb shell dumpsys deviceidle whitelist +$RS >/dev/null; adb shell cmd power set-mode 0 >/dev/null; adb shell settings put global low_power 0; adb shell dumpsys battery reset
