W=/tmp/w; O=/tmp/w/obs
open_app(){ adb shell monkey -p $LS -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1; }
panel(){ p tap 73 212; sleep 1; }
pick(){ # pick REMOTE FOLDERNAME : save folder
 panel; p tap 704 224; sleep 4; p tapt "Show roots"; sleep 2; p tapt "$1"; sleep 6; p tapt "New folder"; sleep 2; p text "$2"; sleep 1; p tapt "OK"; sleep 8; p tapt "USE THIS FOLDER"; sleep 3; p tapt "Allow"; sleep 8; }
site(){ # site NAME TYPE URL TAGS
 echo "{\"name\":\"$1\",\"type\":\"$2\",\"faviconURL\":\"\",\"baseURL\":\"$3\",\"defTags\":\"$4\",\"apiKey\":\"\",\"userID\":\"\"}" > "$W/$1.json"; adb shell "rm -f /data/data/$LS/LoliSnatcher/config/boorus/*"; }
all(){ panel; p tap 238 1959; sleep 1; p tap 350 1333; }   # mark everything on the page and download
fin(){ for i in $(seq ${1:-60}); do sleep 5; n=$(p notes | grep loli | tail -1); echo "$(date +%T) $n"; echo "$n" | grep -q finished && return; done; }
