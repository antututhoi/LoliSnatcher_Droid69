sed -i 's/"defTags":"batch1"/"defTags":"batch0"/' /tmp/w/Mock.json
bash .test69/restart.sh '{}' /tmp/w/Mock.json
p tap 73 212; sleep 1; p tap 238 1959; sleep 1; p tap 350 1809; sleep 3; p shot a
bash .test69/sql.sh "pragma table_info(Tag); select * from Tag where name like '%aoki%'; update Tag set tagType=null, updatedAt=null; select * from Tag where name like '%aoki%'; select count(*) from BooruItem where isFavourite=1" 
pkill -f mocksite.py; sleep 1
bash .test69/restart.sh '{}'
p tap 996 212; sleep 3; p tap 353 445; sleep 4; p tapt "Favourites"; sleep 4; p tap 100 1200; sleep 3; p shot b; p ui | sed -n 1,8p
python3 .test69/mocksite.py > /tmp/w/mock2.log 2>&1 & sleep 12
p tap 73 212; sleep 1; p tap 238 1959; sleep 1; p shot c
