cmpf(){ rclone --config /tmp/w/pc.conf lsf --format stp d:Boorus/scenery > /tmp/w/after.txt; echo "files: $(wc -l < /tmp/w/after.txt)  copies with (1): $(grep -c '([0-9]*)\.' /tmp/w/after.txt)  rewritten: $(diff /tmp/w/before.txt /tmp/w/after.txt | grep -c '^>')"; }
p tap 350 1333; for i in 1 2 3 4 5 6; do sleep 4; p notes | grep loli; done; echo "after Clear snatched + download again:"; cmpf; p shot a
# favourites test
sed -i 's/"defTags":"scenery"/"defTags":"batch1"/' /tmp/w/Mock.json
bash .test69/sql.sh "delete from TabRestore"; bash .test69/restart.sh '{}' /tmp/w/Mock.json
p ui | sed -n 5p; p tap 73 212; sleep 1; p tap 238 1959; sleep 1; p shot b; p tap 350 1809; sleep 3
bash .test69/sql.sh "delete from TabRestore; delete from Tag; delete from ImageTag where 0; select count(*) from BooruItem where isFavourite=1; select count(*) from Tag"
bash .test69/restart.sh '{}'
p tap 238 230; sleep 2; p shot c; p ui | head -40
