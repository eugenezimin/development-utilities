#!/usr/bin/env python3
"""Export Telegram chats (messages, contacts, media) to disk via the Telegram API.

Output goes to <output_dir>/ (see README.md). Re-running resumes: only messages
newer than the last exported one are fetched, and existing media is skipped.
"""
import argparse
import asyncio
import datetime as dt
import html
import json
import logging
import os
import re
import sys
import tomllib
from pathlib import Path

from telethon import TelegramClient, errors, functions, types, utils
from telethon.extensions import html as tl_html
from telethon.extensions import markdown as tl_md
from telethon.tl.tlobject import TLObject

ROOT = Path(__file__).resolve().parent
log = logging.getLogger("export")

DOWNLOADABLE = {"photo", "video", "video_note", "voice", "audio", "gif", "sticker", "document"}
GROUP_TYPES = {"group", "supergroup", "forum"}


def _safe_href(link):
    """Escape a link for an href attribute; drop schemes like javascript: since messages come from other people."""
    if not re.match(r"(?i)(https?|tg|mailto|tel|ftp)://|(mailto|tel):", link):
        link = "https://" + link if re.match(r"[\w.-]+\.\w", link) else "#"
    return html.escape(link)


# Telethon's HTML formatter leaves some links unescaped and keeps any scheme; also keep <pre> free of extra whitespace.
tl_html.ENTITY_TO_FORMATTER.update({
    types.MessageEntityEmail: lambda _, t: (f'<a href="{_safe_href("mailto:" + t)}">', "</a>"),
    types.MessageEntityUrl: lambda _, t: (f'<a href="{_safe_href(t)}">', "</a>"),
    types.MessageEntityTextUrl: lambda e, _: (f'<a href="{_safe_href(e.url)}">', "</a>"),
    types.MessageEntityPre: lambda e, _: (f'<pre><code class="language-{html.escape(e.language or "")}">',
                                          "</code></pre>"),
})


# ---------------------------------------------------------------- helpers

def iso(d):
    return d.astimezone(dt.timezone.utc).isoformat() if d else None


def now_iso():
    return dt.datetime.now(dt.timezone.utc).isoformat(timespec="seconds")


def jsonable(obj):
    """Convert a TLObject (or nested dict/list from to_dict()) into JSON-safe data."""
    if isinstance(obj, TLObject):
        obj = obj.to_dict()
    if isinstance(obj, dict):
        return {k: jsonable(v) for k, v in obj.items() if not isinstance(v, bytes)}
    if isinstance(obj, (list, tuple)):
        return [jsonable(v) for v in obj if not isinstance(v, bytes)]
    if isinstance(obj, dt.datetime):
        return iso(obj)
    return obj


def drop_none(d):
    return {k: v for k, v in d.items() if v is not None}


def safe_name(name, limit=80):
    """Make a string safe to use as a file/directory name, keeping the extension."""
    name = re.sub(r'[\x00-\x1f/\\:*?"<>|]+', "_", name or "").strip(" .")
    if not name:
        return "untitled"
    if len(name) > limit:
        stem, ext = os.path.splitext(name)
        if len(ext) > 10:
            stem, ext = name, ""
        name = stem[: limit - len(ext)].rstrip(" .") + ext
    return name


def parse_size(text):
    if not text:
        return None
    m = re.fullmatch(r"\s*([\d.]+)\s*([kmgt]?)i?b?\s*", str(text).lower())
    if not m:
        raise argparse.ArgumentTypeError(f"bad size: {text!r} (use e.g. 500MB, 2GB)")
    return int(float(m[1]) * 1024 ** " kmgt".index(m[2] or " "))


def read_json(path, default):
    try:
        return json.loads(path.read_text(encoding="utf-8"))
    except FileNotFoundError:
        return default


def write_json(path, data):
    tmp = path.with_name(path.name + ".tmp")
    tmp.write_text(json.dumps(data, ensure_ascii=False, indent=2), encoding="utf-8")
    tmp.replace(path)


def read_jsonl(path):
    """Read messages.jsonl, truncating a partially written last line if a run was killed."""
    if not path.exists():
        return []
    data = path.read_bytes()
    if data and not data.endswith(b"\n"):
        data = data[: data.rfind(b"\n") + 1]
        path.write_bytes(data)
        log.warning("%s: removed a partially written last line", path)
    records = []
    for line in data.decode("utf-8").splitlines():
        if line.strip():
            try:
                records.append(json.loads(line))
            except json.JSONDecodeError:
                log.warning("%s: skipping unreadable line", path)
    return records


def user_info(u):
    return drop_none({
        "id": u.id,
        "name": display_name(u),
        "first_name": u.first_name,
        "last_name": u.last_name,
        "username": u.username,
        "phone": u.phone,
        "bot": bool(u.bot),
        "contact": bool(u.contact),
        "deleted": bool(u.deleted),
        "self": bool(u.is_self),
    })


def display_name(ent):
    """Name as shown in your Telegram app (for contacts, the name you saved them under)."""
    if ent is None:
        return None
    name = utils.get_display_name(ent)
    if not name and isinstance(ent, types.User):
        name = "Deleted Account" if ent.deleted else (f"@{ent.username}" if ent.username else str(ent.id))
    return name or None


def chat_type(ent):
    if isinstance(ent, types.User):
        return "saved" if ent.is_self else "bot" if ent.bot else "private"
    if isinstance(ent, (types.Chat, types.ChatForbidden)):
        return "group"
    if getattr(ent, "megagroup", False):
        return "forum" if getattr(ent, "forum", False) else "supergroup"
    return "channel"


def chat_title(ent):
    if isinstance(ent, types.User) and ent.is_self:
        return "Saved Messages"
    return display_name(ent) or str(ent.id)


def media_kind(msg):
    m = msg.media
    if isinstance(m, types.MessageMediaPhoto):
        return "photo" if m.photo else "photo_expired"
    if isinstance(m, types.MessageMediaDocument):
        if not m.document:
            return "document_expired"
        for kind in ("sticker", "voice", "video_note", "gif", "video", "audio"):
            if getattr(msg, kind):
                return kind
        return "document"
    return {
        types.MessageMediaGeo: "location",
        types.MessageMediaGeoLive: "live_location",
        types.MessageMediaVenue: "venue",
        types.MessageMediaContact: "contact",
        types.MessageMediaPoll: "poll",
        types.MessageMediaWebPage: "webpage",
        types.MessageMediaDice: "dice",
    }.get(type(m), type(m).__name__.removeprefix("MessageMedia").lower())


def reaction_str(r):
    if isinstance(r, types.ReactionEmoji):
        return r.emoticon
    if isinstance(r, types.ReactionCustomEmoji):
        return f"custom_emoji:{r.document_id}"
    if isinstance(r, types.ReactionPaid):
        return "⭐"
    return type(r).__name__


def text_of(t):
    """Poll questions/answers are TextWithEntities in newer layers, plain str in older ones."""
    return t.text if isinstance(t, types.TextWithEntities) else t


# ---------------------------------------------------------------- exporter

class Exporter:
    def __init__(self, client, args, out):
        self.client = client
        self.args = args
        self.out = out
        (out / "chats").mkdir(parents=True, exist_ok=True)
        self.users = read_json(out / "users.json", {})
        self.state = read_json(out / "state.json", {"chats": {}})
        self.done = set()

    def save(self):
        write_json(self.out / "users.json", self.users)
        write_json(self.out / "state.json", self.state)

    def remember(self, ent):
        if isinstance(ent, types.User):
            self.users[str(ent.id)] = user_info(ent)

    def chat_dir(self, peer_id, title):
        entry = self.state["chats"].get(str(peer_id))
        name = entry["dir"] if entry and entry.get("dir") else f"{safe_name(title, 60)}__{peer_id}"
        path = self.out / "chats" / name
        (path / "media").mkdir(parents=True, exist_ok=True)
        return path

    # -------------------------------------------------- top level

    async def run(self):
        me = await self.client.get_me()
        self.remember(me)
        write_json(self.out / "me.json", user_info(me))

        contacts = await self.client(functions.contacts.GetContactsRequest(hash=0))
        for u in contacts.users:
            self.remember(u)
        write_json(self.out / "contacts.json",
                   sorted((user_info(u) for u in contacts.users), key=lambda u: u.get("name") or ""))
        log.info("Saved %d contacts", len(contacts.users))

        dialogs = [d.entity async for d in self.client.iter_dialogs()]
        selected = [e for e in dialogs if self.wanted(e)]
        log.info("Found %d chats, exporting %d", len(dialogs), len(selected))

        for i, ent in enumerate(selected, 1):
            await self.export_chat_safe(ent, f"[{i}/{len(selected)}]")
        self.save()
        log.info("Done. Output: %s", self.out)

    def wanted(self, ent):
        ctype = chat_type(ent)
        if self.args.skip_channels and ctype == "channel":
            return False
        if not self.args.chat:
            return True
        pid, title = utils.get_peer_id(ent), chat_title(ent).lower()
        username = (getattr(ent, "username", None) or "").lower()
        for f in self.args.chat:
            if f.lstrip("-").isdigit() and int(f) in (pid, ent.id):
                return True
            if f.startswith("@") and username == f[1:].lower():
                return True
            if f.lower() in title:
                return True
        return False

    async def export_chat_safe(self, ent, label, title=None):
        try:
            await self.export_chat(ent, label, title)
        except Exception as e:
            log.error("%s %s: failed: %s: %s", label, title or chat_title(ent), type(e).__name__, e)
            self.save()

    # -------------------------------------------------- one chat

    async def export_chat(self, ent, label, title=None):
        pid = utils.get_peer_id(ent)
        if pid in self.done:
            return
        self.done.add(pid)
        title = title or chat_title(ent)
        ctype = chat_type(ent)
        log.info("%s %s (%s)", label, title, ctype)

        cdir = self.chat_dir(pid, title)
        meta = await self.chat_meta(ent, pid, title, ctype)
        write_json(cdir / "chat.json", meta)
        self.state["chats"][str(pid)] = {"dir": cdir.name, "title": title, "type": ctype}

        jsonl = cdir / "messages.jsonl"
        existing = read_jsonl(jsonl)
        if self.args.backfill_media and existing:
            await self.backfill_media(ent, cdir, existing)
        last_id = max((r["id"] for r in existing), default=0)

        kwargs = {"reverse": True, "min_id": last_id}
        if not last_id and self.args.since:
            kwargs["offset_date"] = self.args.since
        count = 0
        with jsonl.open("a", encoding="utf-8") as fh:
            async for msg in self.client.iter_messages(ent, **kwargs):
                if isinstance(msg, types.MessageEmpty):
                    continue
                rec = await self.serialize(msg, cdir)
                fh.write(json.dumps(rec, ensure_ascii=False) + "\n")
                fh.flush()
                count += 1
                if count % 500 == 0:
                    log.info("    ... %d new messages (up to %s)", count, rec["date"][:10])
                    self.save()

        self.state["chats"][str(pid)]["last_export"] = now_iso()
        self.save()
        log.info("    +%d new messages (%d total)", count, len(existing) + count)

        if meta.get("migrated_from_chat_id"):
            await self.export_migrated(meta["migrated_from_chat_id"], title, label)

    async def export_migrated(self, chat_id, title, label):
        """A supergroup upgraded from a basic group keeps the old history in the old chat."""
        try:
            old = await self.client.get_entity(types.PeerChat(chat_id))
        except Exception as e:
            log.warning("    could not open pre-upgrade history of %s: %s", title, e)
            return
        await self.export_chat_safe(old, label, f"{title} (before upgrade)")

    async def chat_meta(self, ent, pid, title, ctype):
        meta = drop_none({
            "id": pid,
            "title": title,
            "type": ctype,
            "username": getattr(ent, "username", None),
            "exported_at": now_iso(),
        })
        if isinstance(ent, types.User):
            self.remember(ent)
            meta["user"] = user_info(ent)
            return meta

        try:
            if isinstance(ent, types.Channel):
                full = (await self.client(functions.channels.GetFullChannelRequest(ent))).full_chat
                meta["participants_count"] = full.participants_count
                if full.migrated_from_chat_id:
                    meta["migrated_from_chat_id"] = full.migrated_from_chat_id
            elif isinstance(ent, types.Chat):
                full = (await self.client(functions.messages.GetFullChatRequest(ent.id))).full_chat
                meta["participants_count"] = getattr(ent, "participants_count", None)
            else:
                full = None
            if full and full.about:
                meta["about"] = full.about
        except errors.RPCError as e:
            log.debug("full info for %s unavailable: %s", title, e)

        if ctype in GROUP_TYPES and not self.args.no_participants:
            try:
                people = await self.client.get_participants(ent, limit=self.args.max_participants)
                for p in people:
                    self.remember(p)
                meta["participants"] = [drop_none({"id": p.id, "name": display_name(p), "username": p.username})
                                        for p in people]
            except (errors.RPCError, TypeError, ValueError) as e:
                meta["participants_error"] = f"{type(e).__name__}: {e}"

        if ctype == "forum":
            try:
                meta["topics"] = await self.forum_topics(ent)
            except errors.RPCError as e:
                log.warning("    could not list forum topics: %s", e)
        return meta

    async def forum_topics(self, ent):
        topics = {}
        off_date, off_id, off_topic = None, 0, 0
        while True:
            res = await self.client(functions.messages.GetForumTopicsRequest(
                peer=ent, offset_date=off_date, offset_id=off_id, offset_topic=off_topic, limit=100))
            got = [t for t in res.topics if isinstance(t, types.ForumTopic)]
            new = [t for t in got if str(t.id) not in topics]
            for t in got:
                topics[str(t.id)] = t.title
            if len(res.topics) < 100 or not new:
                topics.setdefault("1", "General")
                return topics
            last = got[-1]
            msgs = {m.id: m for m in res.messages}
            off_topic, off_id = last.id, last.top_message
            off_date = msgs[last.top_message].date if last.top_message in msgs else last.date

    # -------------------------------------------------- one message

    async def serialize(self, msg, cdir):
        sender = msg.sender
        self.remember(sender)
        sender_name = display_name(sender)
        if not sender_name and msg.sender_id:
            sender_name = self.users.get(str(msg.sender_id), {}).get("name")

        rec = {
            "id": msg.id,
            "date": iso(msg.date),
            "edit_date": iso(getattr(msg, "edit_date", None)),
            "out": bool(msg.out),
            "sender_id": msg.sender_id,
            "sender_name": sender_name,
            "sender_username": getattr(sender, "username", None),
            "post_author": getattr(msg, "post_author", None),
            "text": msg.message or "",
        }
        if msg.entities:
            rec["entities"] = [self.entity_dict(e) for e in msg.entities]
            rec["text_html"] = tl_html.unparse(msg.message, msg.entities)
            rec["text_md"] = tl_md.unparse(msg.message, msg.entities)

        r = msg.reply_to
        if isinstance(r, types.MessageReplyHeader):
            if r.forum_topic:
                rec["topic_id"] = r.reply_to_top_id or r.reply_to_msg_id
            # A top-level message inside a forum topic "replies" to the topic itself; that's not a real reply.
            if r.reply_to_msg_id and not (r.forum_topic and not r.reply_to_top_id):
                rec["reply_to_msg_id"] = r.reply_to_msg_id
            if r.reply_to_peer_id:
                rec["reply_to_peer_id"] = utils.get_peer_id(r.reply_to_peer_id)
            if r.quote_text:
                rec["reply_quote"] = r.quote_text
        elif isinstance(r, types.MessageReplyStoryHeader):
            rec["reply_to_story"] = jsonable(r)

        f = msg.forward
        if f:
            self.remember(f.sender)
            rec["forward"] = drop_none({
                "from_id": utils.get_peer_id(f.from_id) if f.from_id else None,
                "from_name": display_name(f.sender or f.chat) or f.from_name,
                "date": iso(f.date),
                "channel_post": f.channel_post,
                "post_author": f.post_author,
            })

        if getattr(msg, "via_bot_id", None):
            bot = msg.via_bot
            rec["via_bot"] = f"@{bot.username}" if bot and bot.username else msg.via_bot_id
        if getattr(msg, "grouped_id", None):
            rec["grouped_id"] = msg.grouped_id
        for flag in ("pinned", "silent", "noforwards"):
            if getattr(msg, flag, False):
                rec[flag] = True
        if getattr(msg, "views", None) is not None:
            rec["views"] = msg.views
            rec["forwards"] = msg.forwards
        if getattr(msg, "replies", None) and msg.replies.replies:
            rec["replies_count"] = msg.replies.replies
        if getattr(msg, "reactions", None) and msg.reactions.results:
            rec["reactions"] = [{"reaction": reaction_str(rc.reaction), "count": rc.count}
                                for rc in msg.reactions.results]

        if isinstance(msg, types.MessageService) or getattr(msg, "action", None):
            rec["action"] = jsonable(msg.action)
            for u in msg.action_entities or []:
                self.remember(u)
        if getattr(msg, "media", None):
            rec["media"] = await self.media(msg, cdir)
        return drop_none(rec)

    @staticmethod
    def entity_dict(e):
        d = jsonable(e)
        d["type"] = d.pop("_", "").removeprefix("MessageEntity")
        return d

    async def media(self, msg, cdir):
        m = msg.media
        kind = media_kind(msg)
        info = {"type": kind}

        if kind in DOWNLOADABLE:
            f = msg.file
            info.update(drop_none({
                "name": f.name, "mime": f.mime_type, "size": f.size, "duration": f.duration,
                "width": f.width, "height": f.height, "performer": f.performer, "title": f.title,
                "emoji": f.emoji if kind == "sticker" else None,
            }))
            if getattr(m, "spoiler", False):
                info["spoiler"] = True
            if getattr(m, "ttl_seconds", None):
                info["ttl_seconds"] = m.ttl_seconds
            if self.args.media:
                reason = self.skip_reason(kind, f.size)
                if reason:
                    info["skipped"] = reason
                else:
                    try:
                        info["path"] = await self.download(msg, cdir, kind)
                    except Exception as e:
                        info["error"] = f"{type(e).__name__}: {e}"
                        log.warning("    media of message %d not downloaded: %s", msg.id, info["error"])
        elif isinstance(m, (types.MessageMediaGeo, types.MessageMediaGeoLive, types.MessageMediaVenue)):
            if isinstance(m.geo, types.GeoPoint):
                info.update(lat=m.geo.lat, long=m.geo.long)
            if isinstance(m, types.MessageMediaVenue):
                info.update(title=m.title, address=m.address)
        elif isinstance(m, types.MessageMediaContact):
            info.update(drop_none({
                "first_name": m.first_name, "last_name": m.last_name,
                "phone": m.phone_number, "user_id": m.user_id or None, "vcard": m.vcard or None,
            }))
        elif isinstance(m, types.MessageMediaPoll):
            voters = {v.option: v.voters for v in (m.results.results or [])} if m.results else {}
            info.update(drop_none({
                "question": text_of(m.poll.question),
                "answers": [{"text": text_of(a.text), "voters": voters.get(a.option)} for a in m.poll.answers],
                "total_voters": m.results.total_voters if m.results else None,
                "quiz": bool(m.poll.quiz), "closed": bool(m.poll.closed),
            }))
        elif isinstance(m, types.MessageMediaWebPage):
            w = m.webpage
            info.update(drop_none({
                "url": getattr(w, "url", None), "site_name": getattr(w, "site_name", None),
                "title": getattr(w, "title", None), "description": getattr(w, "description", None),
            }))
        elif isinstance(m, types.MessageMediaDice):
            info.update(emoticon=m.emoticon, value=m.value)
        return info

    def skip_reason(self, kind, size):
        if self.args.media_types and kind not in self.args.media_types:
            return f"type {kind} not selected"
        if self.args.max_media_size and size and size > self.args.max_media_size:
            return f"larger than --max-media-size ({size} bytes)"
        return None

    async def download(self, msg, cdir, kind):
        f = msg.file
        ext = f.ext or ""
        if f.name:
            fname = f.name if Path(f.name).suffix or not ext else f.name + ext
        else:
            fname = kind + ext
        rel = Path("media") / safe_name(f"{msg.id}_{fname}", 150)
        target = cdir / rel
        # Files are renamed into place only once complete, so an existing file is a finished download.
        if not target.exists():
            part = target.with_name(target.name + ".part")
            try:
                with part.open("wb") as fh:
                    await self.client.download_media(msg, file=fh)
            except BaseException:
                part.unlink(missing_ok=True)
                raise
            part.replace(target)
        return rel.as_posix()

    async def backfill_media(self, ent, cdir, records):
        """Download media for already-exported messages that were saved without it."""
        todo = {r["id"]: r for r in records
                if r.get("media", {}).get("type") in DOWNLOADABLE and not r["media"].get("path")
                and not self.skip_reason(r["media"]["type"], r["media"].get("size"))}
        if not todo:
            return
        log.info("    backfilling media for %d messages", len(todo))
        ids = sorted(todo)
        for start in range(0, len(ids), 100):
            for msg in await self.client.get_messages(ent, ids=ids[start:start + 100]):
                if msg is None or not msg.media:
                    continue
                kind = media_kind(msg)
                if kind not in DOWNLOADABLE:
                    continue
                media = todo[msg.id]["media"]
                media.pop("skipped", None)
                media.pop("error", None)
                try:
                    media["path"] = await self.download(msg, cdir, kind)
                except Exception as e:
                    media["error"] = f"{type(e).__name__}: {e}"
                    log.warning("    media of message %d not downloaded: %s", msg.id, media["error"])
        jsonl = cdir / "messages.jsonl"
        tmp = jsonl.with_name(jsonl.name + ".tmp")
        tmp.write_text("".join(json.dumps(r, ensure_ascii=False) + "\n" for r in records), encoding="utf-8")
        tmp.replace(jsonl)


# ---------------------------------------------------------------- entry point

def load_config(path):
    cfg = {}
    if path.exists():
        cfg = tomllib.loads(path.read_text(encoding="utf-8"))
    cfg.setdefault("api_id", os.environ.get("TG_API_ID"))
    cfg.setdefault("api_hash", os.environ.get("TG_API_HASH"))
    if not cfg["api_id"] or not cfg["api_hash"]:
        sys.exit(f"Set api_id and api_hash in {path} (get them at https://my.telegram.org -> API development tools)")
    return cfg


def parse_args():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--config", type=Path, default=ROOT / "config.toml")
    p.add_argument("--output", type=Path, help="output directory (default: output_dir from config, else ./output)")
    p.add_argument("--login-only", action="store_true", help="log in, save the session, and exit")
    p.add_argument("--chat", action="append", metavar="ID|@USERNAME|TITLE",
                   help="only export matching chats (title substring match); repeatable")
    p.add_argument("--skip-channels", action="store_true", help="skip broadcast channels")
    p.add_argument("--since", type=lambda s: dt.datetime.fromisoformat(s).astimezone(),
                   help="for chats not exported yet, start at this date (YYYY-MM-DD)")
    p.add_argument("--no-media", dest="media", action="store_false", help="don't download media files")
    p.add_argument("--max-media-size", type=parse_size, help="skip files larger than this, e.g. 500MB")
    p.add_argument("--media-types", type=lambda s: set(s.split(",")),
                   help=f"only download these kinds (comma-separated): {','.join(sorted(DOWNLOADABLE))}")
    p.add_argument("--backfill-media", action="store_true",
                   help="also download media for messages exported earlier without it")
    p.add_argument("--no-participants", action="store_true", help="don't save group member lists")
    p.add_argument("--max-participants", type=int, default=10000)
    p.add_argument("--takeout", action="store_true",
                   help="use a Telegram data-export (takeout) session; must be approved in the app")
    return p.parse_args()


def setup_logging(out):
    fmt = logging.Formatter("%(asctime)s %(levelname)s %(message)s", "%H:%M:%S")
    console = logging.StreamHandler()
    console.setFormatter(fmt)
    logfile = logging.FileHandler(out / "export.log", encoding="utf-8")
    logfile.setFormatter(fmt)
    logging.basicConfig(level=logging.WARNING, handlers=[console, logfile])
    log.setLevel(logging.INFO)
    logging.getLogger("telethon.client.users").setLevel(logging.INFO)  # reports flood-wait sleeps


async def amain(args, cfg, out):
    session = ROOT / cfg.get("session", "tg_export")
    client = TelegramClient(str(session), int(cfg["api_id"]), cfg["api_hash"],
                            flood_sleep_threshold=int(cfg.get("flood_sleep_threshold", 600)))
    await client.start()
    os.chmod(f"{session}.session", 0o600)
    try:
        if args.login_only:
            me = await client.get_me()
            print(f"Logged in as {display_name(me)} (@{me.username}, id {me.id}). Session saved to {session}.session")
            return
        if args.takeout:
            try:
                async with client.takeout(contacts=True, users=True, chats=True, megagroups=True, channels=True,
                                          files=args.media,
                                          max_file_size=args.max_media_size or 4 * 1024 ** 3) as takeout:
                    await Exporter(takeout, args, out).run()
                return
            except errors.TakeoutInitDelayError as e:
                log.warning("Telegram delayed the takeout session by %d s; continuing without it", e.seconds)
        await Exporter(client, args, out).run()
    finally:
        await client.disconnect()


def main():
    args = parse_args()
    cfg = load_config(args.config)
    out = args.output or Path(cfg.get("output_dir", "output"))
    out = out if out.is_absolute() else ROOT / out
    out.mkdir(parents=True, exist_ok=True)
    setup_logging(out)
    try:
        asyncio.run(amain(args, cfg, out))
    except KeyboardInterrupt:
        log.warning("Interrupted. Re-run the same command to continue where it stopped.")


if __name__ == "__main__":
    main()
