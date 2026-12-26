. .test69/lib.sh
sudo apt-get install -y -qq ffmpeg >/dev/null 2>&1; which ffmpeg
mkdir -p /tmp/media /tmp/drive/enc; cd /tmp/media
for i in 1 2 3; do ffmpeg -v error -y -f lavfi -i "testsrc2=s=1280x720:r=30:d=$((i+3)),noise=alls=12:allf=t" -f lavfi -i "sine=f=$((i*200)):d=$((i+3))" -c:v libx264 -crf 20 -pix_fmt yuv420p -c:a aac -shortest vid$i.mp4
ffmpeg -v error -y -f lavfi -i "testsrc2=s=640x480:r=12:d=$((i+1))" gif$i.gif; ffmpeg -v error -y -f lavfi -i "mandelbrot=s=2600x1900,noise=alls=8" -frames:v 1 pic$i.png; done; ls -la; cd - >/dev/null
rclone serve webdav /tmp/drive --addr 127.0.0.1:8091 > /tmp/w/dav.log 2>&1 &
python3 .test69/slowproxy.py 8090 8091 0.35 1500 >/dev/null 2>&1 &
python3 .test69/mocksite.py > /tmp/w/mock.log 2>&1 &
P=$(rclone obscure test-only-password); umask 077
{ cat /tmp/key/g.conf; printf '\n[slow]\ntype = webdav\nurl = http://10.0.2.2:8090\nvendor = other\n\n[fake]\ntype = crypt\nremote = slow:enc\npassword = %s\n\n[gdrive]\ntype = crypt\nremote = gtest:69test\npassword = %s\n' "$P" "$P"; } > /tmp/key/phone.conf
{ cat /tmp/key/g.conf; printf '\n[fake]\ntype = crypt\nremote = /tmp/drive/enc\npassword = %s\n\n[gdrive]\ntype = crypt\nremote = gtest:69test\npassword = %s\n' "$P" "$P"; } > /tmp/key/pc.conf
rclone -q --config /tmp/key/pc.conf mkdir gdrive: 2>/dev/null; echo "made the Google folder: $?"
adb push /tmp/key/phone.conf /sdcard/Download/rclone.conf >/dev/null
adb shell dumpsys deviceidle whitelist +$RS >/dev/null
adb shell monkey -p $RS -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1; sleep 6; p tapt "Import configuration"; sleep 4; p tapt "rclone.conf"; sleep 6; p ui | grep -E "gdrive|fake|slow|gtest"; adb shell rm -f /sdcard/Download/rclone.conf
D=/data/data/$LS/LoliSnatcher/config; adb shell mkdir -p $D/boorus; echo '{}' > /tmp/w/x; adb push /tmp/w/x $D/settings.json >/dev/null
site Mock Danbooru http://10.0.2.2:8088 scenery
bash .test69/restart.sh '{"prefBooru":"Mock","defTags":"","limit":30,"mod69NameTemplate":"%date% %artist% %copyright% %md5%.%ext%","mod69UseHelper":false,"dbEnabled":true,"portraitColumns":2,"mod69TabFolders":true}' /tmp/w/Mock.json
p tapt "Close"; sleep 8; p shot a
pick gdrive Boorus; p shot b; rclone --config /tmp/key/pc.conf lsf gdrive: 2>/dev/null
