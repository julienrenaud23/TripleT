"""Stand-in for iCloud: copy upcoming timed events from the iPhone simulator's
calendar database into the watch simulator's calendar database.
On real devices the iPhone's Calendar syncs to the watch automatically; paired
simulators do not sync calendars, so the demo copies them.
Usage: python3 -I sync_calendar.py <iphone Calendar.sqlitedb> <watch Calendar.sqlitedb>
Shut the watch simulator down first."""
import sqlite3, sys, time, datetime, uuid
R = 978307200
src = sqlite3.connect(sys.argv[1])
now = time.time() - R
events = src.execute("""select i.summary, ifnull(i.description,''), ifnull(l.title,''), i.start_date, i.end_date
    from CalendarItem i left join Location l on l.ROWID = i.location_id
    where i.entity_type = 2 and i.all_day = 0 and i.end_date > ? order by i.start_date""", (now,)).fetchall()
dst = sqlite3.connect(sys.argv[2])
dst.execute("delete from OccurrenceCache"); dst.execute("delete from OccurrenceCacheDays")
rows = [r[0] for r in dst.execute("select ROWID from CalendarItem order by ROWID")]
for i, (title, notes, loc, s, e) in enumerate(events):
    if i < len(rows):
        rid = rows[i]
        dst.execute("update CalendarItem set summary=?,description=?,start_date=?,end_date=?,calendar_id=2,hidden=0 where ROWID=?",
                    (title, notes, s, e, rid))
    else:
        u = str(uuid.uuid4()).upper()
        rid = dst.execute("""insert into CalendarItem(summary,description,start_date,start_tz,end_date,end_tz,all_day,
            calendar_id,status,entity_type,unique_identifier,UUID,hidden,has_recurrences,creation_date,last_modified,
            orig_item_id,orig_date) values(?,?,?,?,?,?,0,2,0,2,?,?,0,0,?,?,0,0)""",
            (title, notes, s, "America/Toronto", e, "America/Toronto", u, u, now, now)).lastrowid
    loc_id = dst.execute("select location_id from CalendarItem where ROWID=?", (rid,)).fetchone()[0]
    if loc_id:
        dst.execute("update Location set title=? where ROWID=?", (loc, loc_id))
    else:
        loc_id = dst.execute("insert into Location(title,item_owner_id) values(?,?)", (loc, rid)).lastrowid
        dst.execute("update CalendarItem set location_id=? where ROWID=?", (loc_id, rid))
    d = datetime.datetime.fromtimestamp(s + R)
    day = datetime.datetime(d.year, d.month, d.day).timestamp() - R
    dst.execute("""insert into OccurrenceCache(day,event_id,calendar_id,store_id,occurrence_date,
        occurrence_start_date,occurrence_end_date) values(?,?,2,1,?,?,?)""", (day, rid, s, s, e))
dst.commit()
for t, n, l, s, e in events:
    print("synced:", t, "|", l, "|", datetime.datetime.fromtimestamp(s + R), "|", n.replace("\n", " / "))
