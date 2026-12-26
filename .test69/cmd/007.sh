p ui | tail -12
mkdir -p /tmp/w; p tapt "gtest"; sleep 4; p shot a; p tapt "New folder" || p tapt "CREATE NEW FOLDER"; sleep 2; p text "Boorus"; sleep 1; p shot b; p tapt "OK"; sleep 5; p shot c
p tapt "USE THIS FOLDER"; sleep 2; p shot d; p tapt "Allow"; sleep 6; p shot e; p ui
rclone --config /tmp/w/pc.conf lsf -R d:
