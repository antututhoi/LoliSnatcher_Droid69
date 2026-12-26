p tapt "Import configuration"; sleep 4; p ui; p shot a
p tapt "rclone.conf" || { p tapt "Show roots"; p tapt "Downloads"; sleep 2; p tapt "rclone.conf"; }
sleep 5; p shot b; p ui | head -40
adb shell dumpsys deviceidle whitelist +$RS
# LoliSnatcher settings
D=/data/data/$LS/LoliSnatcher/config
cat > /tmp/w/settings.json <<'J'
{"prefBooru":"Safebooru","defTags":"no_humans scenery","limit":30,"hiddenTags":["cloud"],"mod69NameTemplate":"%date% %artist% %copyright% %md5%.%ext%","mod69UseHelper":false,"dbEnabled":true,"snatchCooldown":250,"portraitColumns":2,"mod69TabFolders":true,"downloadNotifications":true}
J
echo '{"name":"Safebooru","type":"Gelbooru","faviconURL":"https://safebooru.org/favicon.ico","baseURL":"https://safebooru.org","defTags":"no_humans scenery","apiKey":"","userID":""}' > /tmp/w/Safebooru.json
adb shell mkdir -p $D/boorus; adb push /tmp/w/settings.json $D/; adb push /tmp/w/Safebooru.json $D/boorus/
U=$(adb shell stat -c %U /data/data/$LS | tr -d '\r'); adb shell chown -R $U:$U /data/data/$LS/LoliSnatcher; adb shell restorecon -R /data/data/$LS
adb logcat -G 16M
adb shell monkey -p $LS -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1; sleep 25; p shot c; p ui
