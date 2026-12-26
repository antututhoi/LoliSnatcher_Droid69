# sql.sh "statement" : change the app's own list while it is closed
D=/data/data/$LS/LoliSnatcher/config; adb shell am force-stop $LS; rm -rf /tmp/w/db; mkdir /tmp/w/db
for f in store.db store.db-wal store.db-shm; do adb pull $D/$f /tmp/w/db/ >/dev/null 2>&1; done
sqlite3 /tmp/w/db/store.db "$1; pragma wal_checkpoint(truncate); pragma journal_mode;"
adb shell rm -f $D/store.db-wal $D/store.db-shm; adb push /tmp/w/db/store.db $D/ >/dev/null
