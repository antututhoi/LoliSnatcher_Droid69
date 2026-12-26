p tap 350 1333; for i in $(seq 25); do sleep 4; p notes | grep loli | tail -1; p notes | grep -q finished && break; done; sleep 6; p shot a
rclone --config /tmp/w/pc.conf lsf --format sp d:Boorus/batch0; grep -a "id:" /tmp/w/mock2.log | head -3; echo "asked the site: $(grep -ac 'id:' /tmp/w/mock2.log) times"
# from the history (Downloads): clear marks, download again
p tapt "Snatching history" || p tap 350 2260; sleep 4; p shot b; p ui | sed -n 1,8p
