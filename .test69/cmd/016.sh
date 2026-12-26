sleep 25; p notes; rclone --config /tmp/w/pc.conf lsf d:Boorus/scenery | wc -l; rclone --config /tmp/w/pc.conf lsf d:Boorus/scenery | grep "("
pkill -f mocksite.py; python3 .test69/mocksite.py > /tmp/w/mock.log 2>&1 & sleep 12
bash .test69/sql.sh "delete from TabRestore; select name from sqlite_master where type='table'; select * from BooruItem order by id desc limit 1; pragma table_info(BooruItem)"
bash .test69/restart.sh '{"prefBooru":"Mock","defTags":"batch1"}'
p shot a; p ui | sed -n 2,8p
p tap 73 212; sleep 1; p tap 238 1959; sleep 1; p shot b; p tap 350 1809; sleep 3
bash .test69/sql.sh "delete from TabRestore; delete from Tag; delete from ImageTag where 0; select count(*) from BooruItem where isFavourite=1"
bash .test69/restart.sh '{"prefBooru":"Favourites","defTags":"batch1"}'
p shot c; p ui | sed -n 2,8p
