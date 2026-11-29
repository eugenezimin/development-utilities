# Mail Reminder

`flagged_mail_reminders.scpt` is an AppleScript that counts the flagged messages in Apple Mail by flag color and turns the counts into reminders in the Reminders app, so that a pile of flagged mail shows up every morning next to the rest of the day's tasks. `install.sh` copies the script into place and schedules it with `launchd` to run daily at 08:00.

## Requirements

The script needs macOS with Mail and Reminders, and the user running it must allow it to control both apps under System Settings, Privacy & Security, Automation. The installer is a zsh script and uses only tools that ship with macOS.

## Installation

The installer looks for `flagged_mail_reminders.scpt` in the current directory, so either run it from inside the `mail-reminder` folder or pass the path to the script as its first argument.

```bash
cd mail-reminder
./install.sh
# or, from anywhere:
/path/to/mail-reminder/install.sh /path/to/mail-reminder/flagged_mail_reminders.scpt
```

When the script cannot be found, the installer stops, and its error message refers to the script by an older file name, `install_flagged_mail_reminders.sh`.

All paths are built from `$HOME`. The installer copies the script to `~/.scripts/flagged_mail_reminders.scpt` and writes the LaunchAgent `~/Library/LaunchAgents/com.org.flaggedmailreminders.plist`, which runs `/usr/bin/osascript` on that copy every day at 08:00 and sends its output to `~/.scripts/flagged_mail.log` and its errors to `~/.scripts/flagged_mail.err`. It then unloads any agent already loaded from that plist, loads the new one with `launchctl bootstrap gui/$UID`, and falls back to `launchctl load` if that fails. Last, it runs the script once so that macOS shows the Automation prompts for Mail and Reminders, which have to be approved for scheduled runs to work. If that first run fails because the prompts were not yet approved, approve them and run `osascript ~/.scripts/flagged_mail_reminders.scpt` again.

Running the installer again is safe, since it overwrites the script copy and the plist and reloads the agent.

The repository copy of the script is plain-text AppleScript, which `osascript` runs as is, so there is no need to compile it in Script Editor first.

## Uninstall

These are the commands the installer prints at the end.

```bash
launchctl bootout gui/$(id -u) ~/Library/LaunchAgents/com.org.flaggedmailreminders.plist
rm ~/Library/LaunchAgents/com.org.flaggedmailreminders.plist ~/.scripts/flagged_mail_reminders.scpt
```

The log files in `~/.scripts/` and the reminders already created are left in place.

## Usage

Once installed, the agent runs on its own. Because it uses `StartCalendarInterval`, a run missed while the Mac was asleep at 08:00 happens as soon as it wakes, and no wake-up is forced. The script can also be run by hand at any time.

```bash
osascript ~/.scripts/flagged_mail_reminders.scpt
```

Each flag color in Mail has an index from 0 to 6, and the script maps each index to a category name through the list in `flagCategoryName`.

| Flag index | Mail flag color | Default category |
|---|---|---|
| 0 | Red | Finance |
| 1 | Orange | Attention |
| 2 | Yellow | So-So |
| 3 | Green | College |
| 4 | Blue | Blue |
| 5 | Purple | Innodata |
| 6 | Gray | Other |

To match your own use of flag colors, rename the entries in that list but keep exactly seven of them, one for each of Mail's flag colors, because the counting code assumes seven.

## How it works

The script goes through every mailbox of every account in Mail, collects the messages whose flagged status is true, and counts them by flag index. A mailbox that cannot be read is skipped without any message.

It then works with a Reminders list literally named "Reminders", which it creates if it does not exist. For each of the seven categories, it first deletes every reminder in that list whose name starts with the category name followed by a colon, such as `Finance:`, and then, if the category has at least one flagged message, creates a new reminder named `<Category>: <count> Messages` (for example `Finance: 3 Messages`, or `Finance: 1 Messages` for a single message). The body of the reminder is `As of ` followed by the current date and time, and both its due date and its alert are set to 09:00 on the day of the run.

## Notes

The cleanup step matches by name alone, so a reminder you created yourself in the "Reminders" list is deleted on the next run if its name starts with a category name and a colon.

After a category is renamed, reminders created under the old name no longer match and are not cleaned up, so they have to be deleted by hand once.

When a run happens after 09:00, for instance because the Mac woke late, the new reminders are already overdue when they are created.

## License

MIT, see the repository [LICENSE](../LICENSE).
