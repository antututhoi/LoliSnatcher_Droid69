. .test69/lib.sh
R="rclone --config /tmp/w/pc.conf -q"
site Mock Danbooru http://10.0.2.2:8088 batch2; bash .test69/restart.sh '{"mod69SpeedLimit":100}' /tmp/w/Mock.json >/dev/null; all; sleep 12
adb shell am startservice -n $LS/com.noaisu.loliSnatcher.Mod69DownloadService -a com.noaisu.loliSnatcher.mod69.STOP_DOWNLOADS; sleep 6; p shot a; p notes | grep loli
echo "before retry:"; $R lsf -R --files-only fake: | grep -c batch2/
p tap 400 1640; sleep 5; p shot b; fin 60 | tail -1; sleep 4
echo "folders:"; $R lsf -R --files-only fake: | sed 's/[^/]*$//' | sort | uniq -c
adb logcat -d -b crash | tail -5
