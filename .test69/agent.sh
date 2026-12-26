#!/usr/bin/env bash
# Starts the fake cloud, installs the apps, then runs every new .test69/cmd/*.sh and sends back what it printed and its pictures.
cd "$GITHUB_WORKSPACE"; git config user.name antututhoi; git config user.email antututhoi@users.noreply.github.com
git config core.fileMode false; sudo ln -sf "$PWD/.test69/p.py" /usr/local/bin/p
export LS=com.noaisu.loliSnatcher.mod69 RS=com.chiller3.rsaf.mod69
mkdir -p /tmp/drive /tmp/w; adb root; sleep 3; adb wait-for-device
send(){ for i in 1 2 3 4 5; do git add -A .test69/out; git commit -qm "result $1" || return; git pull -q --rebase --autostash origin test69 && git push -q origin HEAD:test69 && return; sleep 3; done; }
run(){ n=$(basename "$1" .sh); export OUT="$PWD/.test69/out/$n"; mkdir -p "$OUT"; timeout 1500 bash "$1" > "$OUT/log.txt" 2>&1; echo "exit $?" >> "$OUT/log.txt"; python3 .test69/guard.py "$OUT"; touch "/tmp/w/$n"; send "$n"; }
rm -rf .test69/out/*
idle=$(date +%s)
while [ $(( $(date +%s) - idle )) -lt 2400 ]; do
  git pull -q --rebase --autostash origin test69
  for f in $(ls .test69/cmd/*.sh 2>/dev/null); do n=$(basename "$f" .sh); [ -e "/tmp/w/$n" ] && continue; run "$f"; idle=$(date +%s); done
  [ -e .test69/stop ] && break
  sleep 4
done
true
