. .test69/lib.sh
all; fin 40; adb shell "find /sdcard/Boorus -type f | wc -l; ls /sdcard/Boorus/scenery | head -3"; adb shell "ls /sdcard/Boorus/scenery" | grep -c '([0-9]*)\.'
adb push /tmp/key/phone.conf /sdcard/Download/rclone.conf >/dev/null; adb shell chmod 664 /sdcard/Download/rclone.conf
adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file:///sdcard/Download/rclone.conf >/dev/null; sleep 2
adb shell am force-stop com.google.android.documentsui; adb shell am force-stop $RS
adb shell monkey -p $RS -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1; sleep 6; p tapt "Import configuration"; sleep 5
p tapt "rclone.conf" || { p tapt "Show roots"; sleep 2; p tapt "Downloads"; sleep 3; p ui | head -30; p tapt "rclone.conf"; }
sleep 6; p ui | grep -E "gdrive|fake|slow|gtest"; adb shell rm -f /sdcard/Download/rclone.conf
