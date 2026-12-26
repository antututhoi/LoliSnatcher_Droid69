sudo apt-get install -y -qq sqlite3 >/dev/null 2>&1
ls /tmp/apk; for a in /tmp/apk/*.apk; do echo "$a"; adb install -r -g "$a"; done
adb shell dumpsys package com.gor69.mediahelper | grep -E "versionName|primaryCpuAbi"
G=$(grep -m1 -oP '^\[\K[^\]]+' /tmp/key/g.conf); echo "key sections: $(grep -c '^\[' /tmp/key/g.conf), type: $(grep -m1 '^type' /tmp/key/g.conf), scope: $(grep -m1 '^scope' /tmp/key/g.conf), has token: $(grep -c '^token' /tmp/key/g.conf)"
rclone --config /tmp/key/g.conf lsf "$G:" 2>&1 | head -5; echo "Google answers: ${PIPESTATUS[0]}"
echo "== sites"
UA="Mozilla/5.0 (Android 16; Mobile)"
t(){ echo "$1 $(curl -s -m 15 -A "$UA" -o /tmp/w/o -w '%{http_code} %{content_type}' "$2")  $(head -c 90 /tmp/w/o | tr '\n' ' ')"; }
t e926 "https://e926.net/posts.json?limit=1&tags=scenery"
t derpibooru "https://derpibooru.org/api/v1/json/search/images?q=safe,scenery&per_page=1"
t tbib "https://tbib.org/index.php?page=dapi&s=post&q=index&limit=1&tags=rating:safe+scenery"
t yandere "https://yande.re/post.json?limit=1&tags=rating:safe+landscape"
t gelbooru "https://gelbooru.com/index.php?page=dapi&s=post&q=index&limit=1&json=1&tags=rating:general+scenery"
t furbooru "https://furbooru.org/api/v1/json/search/images?q=safe,scenery&per_page=1"
t twibooru "https://twibooru.org/api/v3/search/posts?q=safe,scenery&per_page=1"
