python3 .test69/mocksite.py > /tmp/w/mock.log 2>&1 &
sleep 12; curl -s "http://127.0.0.1:8088/posts.json?limit=1" | head -c 300; echo
adb shell rm -f /data/data/$LS/LoliSnatcher/config/boorus/Donmai.json
echo '{"name":"Mock","type":"Danbooru","faviconURL":"","baseURL":"http://10.0.2.2:8088","defTags":"scenery","apiKey":"","userID":""}' > /tmp/w/Mock.json
bash .test69/restart.sh '{"prefBooru":"Mock","defTags":"scenery","hiddenTags":[]}' /tmp/w/Mock.json
p shot a; p ui | head -20
p hold 280 1100 900; p shot b
p tap 800 1100; p tap 280 1600; p tap 800 1600; p shot c
p tap 73 212; sleep 1; p shot d
