. .test69/lib.sh
R="rclone --config /tmp/w/pc.conf -q"
echo "== 1 retry"; bash .test69/restart.sh '{}'; all; sleep 14; p key 3; sleep 1; adb shell cmd statusbar expand-notifications; sleep 2; p tapt "Stop"; sleep 5; adb shell cmd statusbar collapse; open_app; sleep 4; p shot a; p ui | grep -iE "retry" ; p tap 400 1640; fin 40 | tail -1; sleep 4
echo "folders:"; $R lsf -R --files-only fake: | sed 's/[^/]*$//' | sort | uniq -c
echo "== 4 list after closing"; panel >/dev/null; p shot b; bash .test69/restart.sh '{}'; panel; p tapt "Downloaded" || p tap 607 650; sleep 3; p shot c; p ui | grep -iE "Downloaded|files" ; adb shell ls -la /data/data/$LS/app_flutter/ | grep list
echo "== 3 restricted"; adb shell cmd appops set $LS RUN_ANY_IN_BACKGROUND ignore; site Mock Danbooru http://10.0.2.2:8088 batch1; bash .test69/restart.sh '{}' /tmp/w/Mock.json; all; sleep 2; p shot d; p tapt "Open settings"; sleep 3; p shot e; adb shell cmd appops set $LS RUN_ANY_IN_BACKGROUND allow; open_app; fin 40 | tail -1
adb logcat -d -b crash | tail -5
