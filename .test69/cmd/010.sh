sqlite3 -version >/dev/null 2>&1 || sudo apt-get install -y -qq sqlite3 >/dev/null 2>&1
adb pull /data/data/$LS/LoliSnatcher/config /tmp/w/cfg >/dev/null 2>&1; ls -la /tmp/w/cfg /tmp/w/cfg/*
sqlite3 /tmp/w/cfg/store.db ".tables"; head -c 1500 /tmp/w/cfg/tags.json
for m in 21659eb7a601087a81c864d424f621d9 508518ed8bfe20b7df1739d9b137196d 0a161af6171d8610cc00bcfd6859e6cd; do
 echo; echo "== $m"; t=$(curl -s "https://safebooru.org/index.php?page=dapi&s=post&q=index&json=1&tags=md5:$m" | python3 -c "import json,sys;print(json.load(sys.stdin)[0]['tags'])"); echo "$t" | cut -c1-500
 id=$(curl -s "https://safebooru.org/index.php?page=dapi&s=post&q=index&json=1&tags=md5:$m" | python3 -c "import json,sys;print(json.load(sys.stdin)[0]['id'])")
 curl -s "https://safebooru.org/index.php?page=post&s=view&id=$id" | grep -oE 'tag-type-(artist|copyright|character)[^>]*>|tags=[^"]*"' | grep -A1 tag-type | head -12
done
echo; echo "== tag list answers"; curl -s "https://safebooru.org/index.php?page=dapi&s=tag&q=index&limit=3&json=1" | head -c 500; echo; curl -s "https://safebooru.org/index.php?page=dapi&s=tag&q=index&limit=3" | head -c 600; echo; curl -s "https://safebooru.org/index.php?page=dapi&s=tag&q=index&names=kirby%20cloud" | head -c 500
