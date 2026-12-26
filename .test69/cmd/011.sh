sqlite3 /tmp/w/cfg/store.db "select * from Tag limit 8; select count(*) from Tag; select tagType,count(*) from Tag group by 1;" 2>&1 | head -20
for n in yk_funa sakuto_101 bisbiswas "kirby_(series)" kirby cloudy_sky; do curl -s -G "https://safebooru.org/index.php?page=dapi&s=tag&q=index" --data-urlencode "name=$n" | grep '<tag ' ; done
adb logcat -d -v brief | grep flutter | grep -v "Image written\|filename is" | cut -c1-250 | tail -40
