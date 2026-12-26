sed -i 's/"defTags":"batch0"/"defTags":"batch2"/' /tmp/w/Mock.json
bash .test69/restart.sh '{"mod69SpeedLimit":50}' /tmp/w/Mock.json; adb logcat -c
p shot a; p tap 73 212; sleep 1; p tap 238 1959; sleep 1; p tap 350 1333; sleep 25; p notes
p key 3; sleep 1; adb shell cmd statusbar expand-notifications; sleep 2; p shot b; p tapt "Stop" || p tap 215 1098; sleep 4; p shot c; p notes; adb shell cmd statusbar collapse; sleep 2
adb shell monkey -p $LS -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1; sleep 4; p shot d; p ui | grep -iE "retry|cancel|View \| .*item" | head
echo "saved so far:"; rclone --config /tmp/w/pc.conf lsf d:Boorus/batch2
