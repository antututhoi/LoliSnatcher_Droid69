p tap 350 1809; sleep 3; p shot a
bash .test69/restart.sh '{"prefBooru":"Favourites","defTags":""}'
p shot b; p ui | sed -n 2,8p
p tap 73 212; sleep 1; p tap 238 1959; sleep 1; p shot c; p tap 350 1331; sleep 1
for i in 1 2 3 4 5 6; do sleep 5; p notes; done
p shot d
rclone --config /tmp/w/pc.conf lsf -R --format sp d:Boorus | grep -v "no_humans"
grep -c "" /tmp/w/mock.log; grep id: /tmp/w/mock.log
