# ICS Calendar Event Filter

`calendar-cleaner.py` copies an ICS calendar file while dropping every event that starts before a chosen date, so that only recent and upcoming events are imported somewhere else. It was written because iCloud refuses to hold more than 50,000 events in one calendar, and a calendar past that limit stops syncing and stops accepting new events, which makes it easier to import a trimmed copy than the whole history.

## Requirements

The script needs Python 3.6 or later and uses only the standard library.

## Usage

The script takes no command-line arguments and asks for everything interactively.

```bash
python3 calendar-cleaner.py
```

It first asks for the input file. Surrounding quotes are removed, so a path pasted with quotes around it works, `~` is expanded, and a relative path is resolved against the current directory.

It then prints three suggested output names based on the input name (`<name>_filtered.ics`, `<name>_cleaned.ics` and `<name>_new.ics`) and asks for the output path. Pressing Enter accepts `<name>_filtered.ics`, while anything typed is taken as a file name, so typing `2` produces a file called `2` rather than selecting the second suggestion. The output is always placed relative to the input file's folder, which means a relative name lands next to the input file and only an absolute path puts it elsewhere. A `~` in the output path is not expanded. An existing file at that path is overwritten without asking.

Finally it asks for the cutoff date and tries the formats below in order, keeping the first one that parses.

| Order | Format | Example | Meaning of the example |
|---|---|---|---|
| 1 | `YYYY-MM-DD` | `2025-11-01` | 1 November 2025 |
| 2 | `YYYY/MM/DD` | `2025/11/01` | 1 November 2025 |
| 3 | `DD-MM-YYYY` | `01-11-2025` | 1 November 2025 |
| 4 | `DD/MM/YYYY` | `01/11/2025` | 1 November 2025 |
| 5 | `MM-DD-YYYY` | `11-25-2025` | 25 November 2025 |
| 6 | `MM/DD/YYYY` | `11/25/2025` | 25 November 2025 |

Because the day-first formats are tried before the month-first ones, an ambiguous date is always read as day first, so `11-01-2025` means 11 January 2025. The month-first formats apply only when the first number is above 12. The cutoff is midnight at the start of that day.

A typical session looks like this.

```
============================================================
ICS Calendar Event Filter
============================================================

Enter input calendar file path: ~/Desktop/green.ics

Suggested output filenames:
  1. green_filtered.ics
  2. green_cleaned.ics
  3. green_new.ics
  4. custom (you'll specify)

Enter output calendar file path (or press Enter for option 1): 
Using: green_filtered.ics

Enter cutoff date (events before this date will be removed)
Format examples:
  - 2025-11-01
  - 2025/11/01
  - 01-11-2025

Cutoff date: 2025-11-01

============================================================
Filtering calendar events...
Cutoff date: November 01, 2025
Input file: /Users/username/Desktop/green.ics
Output file: /Users/username/Desktop/green_filtered.ics
============================================================
Filtering complete!
Events kept: 29
Events removed: 455
Output written to: /Users/username/Desktop/green_filtered.ics
```

The script exits with status 1 when the input path is empty, when the date cannot be parsed, or when the input file does not exist. The last check happens only after all three questions have been answered.

## How it works

The script reads the file line by line and collects everything between a `BEGIN:VEVENT` line and the matching `END:VEVENT` line as one event. For each event it reads the first `DTSTART` property, parses its value as `20250826T150000`, `20250826T150000Z` or `20250826`, and keeps the event when that start is on or after the cutoff. All lines outside events, such as the calendar header, `VTIMEZONE` blocks and `VTODO` entries, are copied unchanged, and the counts of kept and removed events are printed at the end.

## Notes

The script decides by start date alone and ignores time zones. Any `TZID` parameter is discarded and a trailing `Z` is not treated as UTC, so every start time is compared as if it were local wall-clock time, and an event within a few hours of the cutoff in another zone can land on the wrong side of it.

Recurrence rules are not expanded. A recurring event whose first occurrence is before the cutoff is removed together with all of its future occurrences, even when the series is still running, while modified single occurrences of that series that fall after the cutoff are kept on their own.

An event is kept when its `DTSTART` is missing or cannot be parsed, so nothing is dropped by accident because of an unexpected format.

The `BEGIN:VEVENT` and `END:VEVENT` lines must match exactly. An event that is never closed is dropped together with every line up to the next `BEGIN:VEVENT`, and when it is the last event in the file this swallows the rest of the file, including the closing `END:VCALENDAR`.

Every line is written back with LF line endings, even when the input used CRLF.

## License

MIT, see the repository [LICENSE](../LICENSE).
