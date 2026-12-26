p tapt "Favourites"; sleep 5; p shot a; p key 4; sleep 2; p key 3; sleep 4
bash .test69/sql.sh "delete from Tag; select * from TabRestore"
: > /tmp/w/mock.log; bash .test69/restart.sh '{}'
p shot b; p ui | sed -n 1,6p
p tap 73 212; sleep 1; p tap 238 1959; sleep 1; p shot c
p tapt "Snatch selected" || p tap 350 1333; for i in $(seq 25); do sleep 4; p notes | grep loli | tail -1; p notes | grep -q finished && break; done; sleep 6; p shot d
rclone --config /tmp/w/pc.conf lsf -R --format sp d:Boorus | grep -v "no_humans\|;scenery"
grep -c "id:" /tmp/w/mock.log; grep "posts.json" /tmp/w/mock.log | head -4
