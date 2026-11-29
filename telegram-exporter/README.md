# Telegram Exporter

This tool saves your whole Telegram history to your computer, so that every chat, contact name, timestamp and media file ends up in ordinary files you can read, search and keep long after you stop using Telegram. It connects to Telegram's official API as you, which means it gets the full history stored on Telegram's servers rather than only what a desktop or phone app happened to keep locally.

The folder has two scripts. `export.py` logs in to your account and downloads messages, contacts and media into an `output` folder, and `render.py` works offline on that folder and turns the raw data into web pages and plain Markdown transcripts.

## Requirements

The scripts need Python 3.11 or newer, because they read their settings with the standard `tomllib` module, along with the [Telethon](https://github.com/LonamiWebs/Telethon) library listed in `requirements.txt`. The optional `cryptg` package in the same file makes media downloads noticeably faster, and pip installs both in one step.

You also need your own API key from Telegram. Go to https://my.telegram.org, sign in with your phone number, open "API development tools" and create an app with any title and short name you like, choosing Desktop as the platform. Telegram then shows you an api_id and an api_hash, which identify your copy of the tool and belong in the config file described below.

## Setting up

Clone the repository, change into this folder and install the dependencies into a virtual environment that lives next to the scripts.

```sh
git clone git@github.com:eugenezimin/development-utilities.git
cd development-utilities/telegram-exporter
python3 -m venv .venv
.venv/bin/pip install -r requirements.txt
```

Copy the example config and fill in the two values from Telegram. The other settings in the file, which control the output folder, the session file name and how long to wait out rate limits, can stay as they are.

```sh
cp config.toml.example config.toml
open -e config.toml
```

If you would rather keep the key out of a file, leave `api_id` and `api_hash` out of `config.toml` and export them as the `TG_API_ID` and `TG_API_HASH` environment variables instead, since the script falls back to those whenever the config doesn't set them.

Now log in once from your own Terminal window. The script asks for your phone number, the code Telegram sends to your app, and your two-step verification password if you have one.

```sh
.venv/bin/python export.py --login-only
```

Logging in creates a file called `tg_export.session`. Treat it like a password, because anyone who has it can read and send messages as you, and when you no longer need it, delete the file or end the session in Telegram under Settings → Devices.

## Keeping your data out of Git

Everything the tool produces is personal, and the `.gitignore` in this folder is there to keep it out of the repository. It ignores `config.toml` with your API key, the `.session` file, the whole `output` folder with your chats and contacts, and the virtual environment. Don't remove those entries, and don't force-add any of those files with `git add -f`. If you want to keep an export somewhere safe, set `output_dir` in `config.toml` to a folder outside the repository, or pass `--output` to both scripts.

## Exporting

Start with something small to see what the result looks like, such as your own Saved Messages.

```sh
.venv/bin/python export.py --chat "Saved Messages"
.venv/bin/python render.py
open output/index.html
```

When you're happy with it, export everything and render again.

```sh
.venv/bin/python export.py
.venv/bin/python render.py
```

A full export with all media can take hours and a lot of disk space, especially if you follow busy channels. You can stop it at any time with Ctrl-C and run the same command later, because it continues after the last saved message and skips files it has already downloaded. Running the same two commands again later is also how you add new messages to an existing export.

## Choosing what to export

These options go after `export.py` and can be combined.

| Option | What it does |
|---|---|
| `--chat NAME` | Export only chats whose title contains NAME. A @username or a numeric chat id works too, and you can repeat the option. |
| `--skip-channels` | Leave out broadcast channels. |
| `--no-media` | Save messages without downloading any files. |
| `--max-media-size 200MB` | Skip files larger than this. |
| `--media-types photo,voice` | Download only these kinds of files. The kinds are photo, video, video_note, voice, audio, gif, sticker and document. |
| `--backfill-media` | Download the files for messages you exported earlier with `--no-media` or a size limit. |
| `--since 2023-01-01` | Start chats you haven't exported yet from this date. |
| `--no-participants` | Don't save the member lists of groups. |
| `--max-participants 10000` | Save at most this many members per group, 10,000 by default. |
| `--takeout` | Use Telegram's own data export mode, which is allowed to go faster. You have to approve it in the Telegram app. |
| `--config PATH` | Read settings from another file instead of `config.toml` in this folder. |
| `--output PATH` | Write the export to another folder instead of the one set in the config. |

`render.py` understands `--config` and `--output` as well, so point it at the same folder you exported to.

## What you get

Everything goes into the output folder. Each chat gets its own folder named after the chat, with the chat's numeric id at the end so that a renamed chat keeps its folder.

```
output/
  index.html          list of all chats, most recently active first
  index.md            the same list as Markdown
  me.json             your own account
  contacts.json       your address book
  users.json          everyone who appears in any chat
  export.log          progress, warnings and rate-limit waits
  state.json          where each chat's export left off
  chats/
    Alice Smith__12345/
      chat.html       the chat as a web page
      chat.md         the chat as a plain transcript
      chat.json       title, type, description, members and topics
      messages.jsonl  every message as raw data
      media/          photos, videos, voice messages and files
```

The `chat.html` page looks much like a Telegram chat, with photos, videos and voice messages playing right in the page, and long chats are split into pages of 5,000 messages with links between them. The `chat.md` file is a plain transcript that's easy to search or read in any editor.

The `messages.jsonl` file is the complete record, with one JSON object per message, for when you want to work with your history in other tools. Each message keeps its sender, time, text and formatting, when it was edited, which message it replied to, where it was forwarded from, its reactions and views, and the details of any attached file along with where that file was saved. Service events such as people joining, pinned messages and calls are kept too. Dates in this file are in UTC, while the web pages and transcripts show the local time of the computer that ran `render.py`.

## Good to know

Secret chats can't be exported, because Telegram keeps them only on the device where they were started.

Running the export again only adds newer messages, so if someone edits or deletes an older message after you exported it, your export keeps the version you saved. To refresh a chat completely, delete its `messages.jsonl` and run the export again.

Self-destructing photos and paid media usually can't be downloaded. The message itself is still saved, with a note explaining why the file is missing.

If Telegram asks the script to slow down, it waits and carries on by itself, and the reason shows up both in the console and in `output/export.log`.
