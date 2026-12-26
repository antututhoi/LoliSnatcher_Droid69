for u in "https://safebooru.donmai.us/posts.json?limit=1&tags=scenery" "https://konachan.net/post.json?limit=1&tags=scenic+rating:safe" "https://danbooru.donmai.us/posts.json?limit=1&tags=rating:g"; do echo "== $u"; curl -s -m 15 -o /tmp/w/o -w '%{http_code}\n' -A "Mozilla/5.0" "$u"; head -c 900 /tmp/w/o; echo; done
D=/data/data/$LS/LoliSnatcher/config
adb shell am force-stop $LS
adb shell cat $D/settings.json > /tmp/w/s.json
python3 - <<'P'
import json
s=json.load(open('/tmp/w/s.json')); s['hiddenTags']=['clouds','tree','grass','outdoors','kirby']; json.dump(s,open('/tmp/w/settings.json','w'))
P
echo '{"name":"Donmai","type":"Danbooru","faviconURL":"https://safebooru.donmai.us/favicon.ico","baseURL":"https://safebooru.donmai.us","defTags":"","apiKey":"","userID":""}' > /tmp/w/Donmai.json
adb push /tmp/w/settings.json $D/; adb push /tmp/w/Donmai.json $D/boorus/
U=$(adb shell stat -c %U /data/data/$LS | tr -d '\r'); adb shell chown -R $U:$U /data/data/$LS/LoliSnatcher; adb shell restorecon -R /data/data/$LS 2>/dev/null
adb shell monkey -p $LS -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1; sleep 15; p shot a; p ui
