"""Copy the next 24 h of timed events from the Mac's Calendar app into the watch
simulator (stand-in for iCloud sync). Usage: python3 -I mac_to_watch.py <watch Calendar.sqlitedb> [title filter]"""
import subprocess, sys, os, sqlite3, tempfile, time
here = os.path.dirname(os.path.abspath(__file__))
raw = subprocess.run(["osascript", os.path.join(here, "mac_events.applescript")], capture_output=True, text=True, check=True).stdout
flt = sys.argv[2].lower() if len(sys.argv) > 2 else ""
evs = []
for chunk in raw.split("<<EV>>")[1:]:
    t, l, n, s, e = chunk.strip("\n").split("<<F>>")
    # AppleScript date arithmetic is local time; convert to absolute reference seconds.
    off = -time.localtime().tm_gmtoff
    if flt and flt not in t.lower(): continue
    evs.append((t, n.replace("\r", "\n"), l, float(s.replace(",", ".")) + off, float(e.replace(",", ".")) + off))
if not evs: sys.exit(0)
tmp = tempfile.mktemp(suffix=".sqlitedb")
db = sqlite3.connect(tmp)
db.executescript("create table CalendarItem(ROWID integer primary key, summary, description, location_id, start_date, end_date, entity_type, all_day);"
                 "create table Location(ROWID integer primary key, title);")
for i, (t, n, l, s, e) in enumerate(evs, 1):
    db.execute("insert into Location values(?,?)", (i, l))
    db.execute("insert into CalendarItem values(?,?,?,?,?,?,2,0)", (i, t, n, i, s, e))
db.commit(); db.close()
subprocess.run([sys.executable, "-I", os.path.join(here, "sync_calendar.py"), tmp, sys.argv[1]], check=True)
