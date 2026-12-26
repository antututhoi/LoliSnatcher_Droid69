. .test69/lib.sh
sudo apt-get install -y -qq sqlite3 >/dev/null 2>&1; ls /tmp/apk
for a in /tmp/apk/*LoliSnatcher*.apk /tmp/apk/*RSAF*.apk; do adb install -r -g "$a" | tail -1; done
mkdir -p /tmp/drive/enc /tmp/key; rclone serve webdav /tmp/drive --addr 127.0.0.1:8091 > /tmp/w/dav.log 2>&1 &
python3 .test69/slowproxy.py 8090 8091 0.35 1500 >/dev/null 2>&1 &
python3 .test69/mocksite.py > /tmp/w/mock.log 2>&1 &
P=$(rclone obscure test-only-password)
printf '[slow]\ntype = webdav\nurl = http://10.0.2.2:8090\nvendor = other\n\n[fake]\ntype = crypt\nremote = slow:enc\npassword = %s\n' "$P" > /tmp/w/phone.conf
printf '[fake]\ntype = crypt\nremote = /tmp/drive/enc\npassword = %s\n' "$P" > /tmp/w/pc.conf
adb push /tmp/w/phone.conf /sdcard/Download/rclone.conf >/dev/null; adb shell chmod 664 /sdcard/Download/rclone.conf; adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file:///sdcard/Download/rclone.conf >/dev/null; sleep 2
adb shell dumpsys deviceidle whitelist +$RS >/dev/null
adb shell monkey -p $RS -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1; sleep 6; p tapt "Import configuration"; sleep 5
p tapt "rclone.conf" || { p tapt "Show roots"; sleep 2; p tapt "Downloads"; sleep 3; p tapt "rclone.conf"; }; sleep 6; p ui | grep -E "fake"
D=/data/data/$LS/LoliSnatcher/config; adb shell mkdir -p $D/boorus; echo '{}' > /tmp/w/x; adb push /tmp/w/x $D/settings.json >/dev/null
site Mock Danbooru http://10.0.2.2:8088 batch0
bash .test69/restart.sh '{"prefBooru":"Mock","defTags":"","limit":30,"mod69NameTemplate":"%date% %artist% %copyright% %md5%.%ext%","mod69UseHelper":false,"dbEnabled":true,"portraitColumns":2,"mod69TabFolders":true,"mod69SpeedLimit":300}' /tmp/w/Mock.json
p tapt "Close"; sleep 8; pick fake Boorus; p shot a
