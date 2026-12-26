rclone serve webdav /tmp/drive --addr 127.0.0.1:8091 -v > /tmp/w/dav.log 2>&1 &
python3 .test69/slowproxy.py 8090 8091 0.35 1500 > /tmp/w/proxy.log 2>&1 &
sleep 2
P=$(rclone obscure test-only-password); mkdir -p /tmp/drive/enc
printf '[slow]\ntype = webdav\nurl = http://10.0.2.2:8090\nvendor = other\n\n[gtest]\ntype = crypt\nremote = slow:enc\npassword = %s\n' "$P" > /tmp/w/phone.conf
printf '[d]\ntype = crypt\nremote = /tmp/drive/enc\npassword = %s\n' "$P" > /tmp/w/pc.conf
adb push /tmp/w/phone.conf /sdcard/Download/rclone.conf
ls /tmp/apk
for a in /tmp/apk/*x86_64*.apk; do echo "$a"; adb install -r -g "$a"; done
adb shell pm list packages | grep -iE "loli|rsaf|documentsui"
adb shell getprop ro.build.version.release
adb shell monkey -p $(adb shell pm list packages | grep -i rsaf | cut -d: -f2 | tr -d '\r') -c android.intent.category.LAUNCHER 1 >/dev/null
sleep 6; p shot rsaf; p ui
curl -s "https://safebooru.org/index.php?page=dapi&s=post&q=index&limit=2&json=1&tags=landscape" | head -c 700
