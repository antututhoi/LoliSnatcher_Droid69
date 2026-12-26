cmpf(){ rclone --config /tmp/w/pc.conf lsf --format stp d:Boorus/scenery > /tmp/w/after.txt; echo "files: $(wc -l < /tmp/w/after.txt)  copies with (1): $(grep -c '([0-9]*)\.' /tmp/w/after.txt)  zero size: $(grep -c '^0;' /tmp/w/after.txt)  rewritten: $(diff /tmp/w/before.txt /tmp/w/after.txt | grep -c '^>')  size changed: $(diff <(cut -d';' -f1,3 /tmp/w/before.txt|sort) <(cut -d';' -f1,3 /tmp/w/after.txt|sort) | grep -c '^>')"; }
for i in $(seq 40); do p notes | grep -q finished && break; sleep 4; done; sleep 8; p notes; echo "as original:"; cmpf; echo "full pictures sent by the site: $(grep -c ' */o/' /tmp/w/mock.log)"
cp /tmp/w/after.txt /tmp/w/before.txt
p shot a; p tap 350 1652; sleep 3; p shot b
adb shell "ls /data/data/$LS/LoliSnatcher/config" >/dev/null
p tap 238 1959; sleep 1; p shot c
