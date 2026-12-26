L(){ rclone --config /tmp/w/pc.conf lsf -R --files-only d:Boorus | sort; }
L > /tmp/w/l1; echo "files now $(wc -l </tmp/w/l1)"
rclone --config /tmp/w/pc.conf purge d:Boorus/batch0; adb shell am force-stop $RS; sleep 2
p tap 73 212; sleep 1; p tap 238 1959; sleep 1; p shot a
p tap 350 1163; sleep 2; p shot b
for i in $(seq 40); do sleep 4; p notes | grep loli | tail -1; p notes | grep -q finished && break; done; sleep 8; p shot c
L > /tmp/w/l2; echo "files after $(wc -l </tmp/w/l2)"; echo "different:"; diff /tmp/w/l1 /tmp/w/l2 && echo none; grep -c '([0-9]*)\.' /tmp/w/l2
