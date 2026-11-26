-- Prints timed events in the next 24 hours from all Mac calendars, one per record.
set out to ""
set t0 to (current date) - 10 * minutes
set t1 to t0 + 1 * days
tell application "Calendar"
	repeat with c in (calendars whose name is "TripleT")
		try
			set evs to (every event of c whose start date ≥ t0 and start date ≤ t1 and allday event is false)
			repeat with e in evs
				set loc to ""
				try
					set loc to location of e
				end try
				if loc is missing value then set loc to ""
				set n to ""
				try
					set n to description of e
				end try
				if n is missing value then set n to ""
				set s to start date of e
				set out to out & "<<EV>>" & (summary of e) & "<<F>>" & loc & "<<F>>" & n & "<<F>>" & ((s - (date "Monday, January 1, 2001 at 0:00:00")) as text) & "<<F>>" & (((end date of e) - (date "Monday, January 1, 2001 at 0:00:00")) as text)
			end repeat
		end try
	end repeat
end tell
return out
