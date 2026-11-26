#!/bin/zsh
# Simulator stand-in for iCloud: every 2 s, copy the Mac's "TripleT" calendar into the
# running watch simulator and restart its calendar service so apps see the change live.
HERE=${0:A:h}; SIM=DECCFF19-9EE6-48E4-B3C2-DD32016ACA54
WDB=~/Library/Developer/CoreSimulator/Devices/$SIM/data/Library/Calendar/Calendar.sqlitedb
last=""
while true; do
  cur=$(osascript $HERE/mac_events.applescript 2>/dev/null)
  if [[ "$cur" != "$last" ]]; then
    last="$cur"
    python3 -I $HERE/mac_to_watch.py $WDB 2>&1 | sed "s/^/[$(date +%T)] /"
    [[ -z "$cur" ]] && sqlite3 $WDB "delete from OccurrenceCache; delete from OccurrenceCacheDays;" && echo "[$(date +%T)] cleared"
    pkill -9 -f "watchOS 27.0.simruntime.*calaccessd"
  fi
  sleep 2
done
