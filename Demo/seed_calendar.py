"""Replace all events in a watch simulator's calendar with demo events.
Usage: python3 -I seed_calendar.py <Calendar.sqlitedb>   (simulator must be shut down)
Events go into the visible "Calendar" calendar (ROWID 2), times relative to now."""
import sqlite3, sys, time, datetime, uuid
R = 978307200
EVENTS = [  # minutes from now, title, location, notes
    (20, "🧪 Science Lab", "Room 112", "Put on goggles\nGet your lab sheet\nFind your partner\nimage: goggles"),
    (90, "Math", "Room 204", "- Open math textbook to page 130\n- Do questions 1 to 5"),
    (180, "🍎 Lunch", "Cafeteria", ""),
]
c = sqlite3.connect(sys.argv[1])
c.execute("delete from OccurrenceCache"); c.execute("delete from OccurrenceCacheDays")
existing = [r[0] for r in c.execute("select ROWID from CalendarItem order by ROWID")]
now = int(time.time()) - R
for i, (mins, title, loc, notes) in enumerate(EVENTS):
    s = now + mins * 60; e = s + 2700
    if i < len(existing):
        rid = existing[i]
        c.execute("update CalendarItem set summary=?,description=?,start_date=?,end_date=?,calendar_id=2,hidden=0 where ROWID=?",
                  (title, notes, s, e, rid))
    else:
        u = str(uuid.uuid4()).upper()
        rid = c.execute("""insert into CalendarItem(summary,description,start_date,start_tz,end_date,end_tz,all_day,
            calendar_id,status,entity_type,unique_identifier,UUID,hidden,has_recurrences,creation_date,last_modified,
            orig_item_id,orig_date) values(?,?,?,?,?,?,0,2,0,2,?,?,0,0,?,?,0,0)""",
            (title, notes, s, "America/Toronto", e, "America/Toronto", u, u, now, now)).lastrowid
    loc_id = c.execute("select location_id from CalendarItem where ROWID=?", (rid,)).fetchone()[0]
    if loc_id:
        c.execute("update Location set title=? where ROWID=?", (loc, loc_id))
    else:
        loc_id = c.execute("insert into Location(title,item_owner_id) values(?,?)", (loc, rid)).lastrowid
        c.execute("update CalendarItem set location_id=? where ROWID=?", (loc_id, rid))
    d = datetime.datetime.fromtimestamp(s + R)
    day = datetime.datetime(d.year, d.month, d.day).timestamp() - R
    c.execute("""insert into OccurrenceCache(day,event_id,calendar_id,store_id,occurrence_date,
        occurrence_start_date,occurrence_end_date) values(?,?,2,1,?,?,?)""", (day, rid, s, s, e))
c.commit()
print("seeded", len(EVENTS), "events")
