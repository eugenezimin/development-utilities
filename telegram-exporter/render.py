#!/usr/bin/env python3
"""Render exported chats (messages.jsonl) into readable Markdown and browsable HTML.

Works offline on the output of export.py and can be re-run at any time.
Times are shown in this computer's local timezone.
"""
import argparse
import datetime as dt
import html
import json
import re
import tomllib
from pathlib import Path
from urllib.parse import quote

ROOT = Path(__file__).resolve().parent
PAGE_SIZE = 5000


# ---------------------------------------------------------------- helpers

def local(ts):
    return dt.datetime.fromisoformat(ts).astimezone() if ts else None


def fmt_dt(ts):
    return local(ts).strftime("%Y-%m-%d %H:%M")


def fmt_dur(sec):
    sec = int(sec or 0)
    h, rem = divmod(sec, 3600)
    return f"{h}:{rem // 60:02}:{rem % 60:02}" if h else f"{rem // 60}:{rem % 60:02}"


def fmt_size(n):
    for unit in ("B", "KB", "MB", "GB"):
        if n < 1024 or unit == "GB":
            return f"{n:.0f} {unit}" if unit == "B" else f"{n:.1f} {unit}"
        n /= 1024


def url(path):
    return quote(path, safe="/")


def esc(s):
    return html.escape(str(s or ""))


def load_messages(path):
    by_id = {}
    if path.exists():
        for line in path.read_text(encoding="utf-8").splitlines():
            try:
                rec = json.loads(line)
            except json.JSONDecodeError:
                continue
            by_id[rec["id"]] = rec
    return [by_id[i] for i in sorted(by_id)]


def user_name(users, uid):
    u = users.get(str(uid))
    return u["name"] if u and u.get("name") else f"user {uid}"


def snippet(m, n=80):
    text = (m.get("text") or "").replace("\n", " ")
    if not text and m.get("media"):
        text = media_label(m["media"])
    return text[:n] + ("…" if len(text) > n else "")


def action_text(m, users):
    a = m["action"]
    kind = a.get("_", "").removeprefix("MessageAction")
    who = m.get("sender_name") or "Someone"
    title = a.get("title")
    match kind:
        case "ChatAddUser":
            ids = a.get("users", [])
            if ids == [m.get("sender_id")]:
                return f"{who} joined the group"
            return f"{who} added " + ", ".join(user_name(users, u) for u in ids)
        case "ChatJoinedByLink":
            return f"{who} joined via invite link"
        case "ChatJoinedByRequest":
            return f"{who} joined (request approved)"
        case "ChatDeleteUser":
            uid = a.get("user_id")
            return f"{who} left the group" if uid == m.get("sender_id") else f"{who} removed {user_name(users, uid)}"
        case "ChatCreate":
            return f"{who} created the group «{title}»"
        case "ChannelCreate":
            return f"Channel «{title}» created"
        case "ChatEditTitle":
            return f"{who} changed the title to «{title}»"
        case "ChatEditPhoto":
            return f"{who} changed the group photo"
        case "ChatDeletePhoto":
            return f"{who} removed the group photo"
        case "PinMessage":
            return f"{who} pinned message #{m.get('reply_to_msg_id')}"
        case "PhoneCall":
            call = "Video call" if a.get("video") else "Call"
            reason = (a.get("reason") or {}).get("_", "")
            if a.get("duration"):
                return f"📞 {call} from {who} ({fmt_dur(a['duration'])})"
            if "Missed" in reason:
                return f"📞 Missed {call.lower()} from {who}"
            if "Busy" in reason:
                return f"📞 Declined {call.lower()} from {who}"
            return f"📞 Cancelled {call.lower()} from {who}"
        case "GroupCall":
            if a.get("duration"):
                return f"Video chat ended ({fmt_dur(a['duration'])})"
            return f"{who} started a video chat"
        case "HistoryClear":
            return "History cleared"
        case "ScreenshotTaken":
            return f"{who} took a screenshot"
        case "ContactSignUp":
            return f"{who} joined Telegram"
        case "ChatMigrateTo":
            return "Group upgraded to a supergroup"
        case "ChannelMigrateFrom":
            return f"Upgraded from the basic group «{title}»"
        case "SetMessagesTTL":
            period = a.get("period")
            return f"{who} set auto-delete to {fmt_dur(period)}" if period else f"{who} turned off auto-delete"
        case "TopicCreate":
            return f"{who} created topic «{title}»"
        case "TopicEdit":
            return f"{who} edited the topic" + (f": «{title}»" if title else "")
        case _:
            return f"{who}: " + re.sub(r"(?<!^)(?=[A-Z])", " ", kind).lower()


def media_label(md):
    kind = md.get("type", "")
    dur = f" {fmt_dur(md['duration'])}" if md.get("duration") else ""
    size = f", {fmt_size(md['size'])}" if md.get("size") else ""
    match kind:
        case "photo":
            return "📷 Photo"
        case "video":
            return f"🎬 Video{dur}{size}"
        case "video_note":
            return f"⏺ Video message{dur}"
        case "voice":
            return f"🎤 Voice message{dur}"
        case "audio":
            name = " – ".join(x for x in (md.get("performer"), md.get("title")) if x) or md.get("name") or "Audio"
            return f"🎵 {name}{dur}{size}"
        case "gif":
            return "GIF"
        case "sticker":
            return f"Sticker {md.get('emoji') or ''}".strip()
        case "document":
            return f"📎 {md.get('name') or 'File'}{size}"
        case "location" | "live_location" | "venue":
            return "📍 " + (md.get("title") or "Location")
        case "contact":
            return f"👤 {' '.join(x for x in (md.get('first_name'), md.get('last_name')) if x)} {md.get('phone') or ''}".strip()
        case "poll":
            return f"📊 Poll: {md.get('question')}"
        case "webpage":
            return f"🔗 {md.get('title') or md.get('url') or 'Link'}"
        case "dice":
            return f"{md.get('emoticon')} {md.get('value')}"
        case _:
            return f"[{kind}]"


def not_downloaded(md):
    if md.get("skipped"):
        return f"not downloaded: {md['skipped']}"
    if md.get("error"):
        return f"download failed: {md['error']}"
    return "not downloaded"


def is_image(md):
    path = md.get("path", "").lower()
    return md["type"] == "photo" or (md["type"] == "sticker" and path.endswith((".webp", ".png", ".jpg")))


def is_video(md):
    path = md.get("path", "").lower()
    return md["type"] in ("video", "video_note", "gif") or (md["type"] == "sticker" and path.endswith(".webm"))


def maps_link(md):
    return f"https://maps.google.com/?q={md.get('lat')},{md.get('long')}"


# ---------------------------------------------------------------- markdown

def media_md(md):
    label = media_label(md)
    if md.get("path"):
        return f"![{label}]({url(md['path'])})" if is_image(md) else f"[{label}]({url(md['path'])})"
    kind = md.get("type")
    if kind in ("location", "live_location", "venue"):
        extra = f" — {md['address']}" if md.get("address") else ""
        return f"[{label}]({maps_link(md)}){extra}"
    if kind == "poll":
        total = f" ({md['total_voters']} votes)" if md.get("total_voters") is not None else ""
        answers = "\n".join(f"  - {a['text']}" + (f" — {a['voters']}" if a.get("voters") is not None else "")
                            for a in md.get("answers", []))
        return f"{label}{total}\n{answers}"
    if kind == "webpage":
        return f"[{label}]({md['url']})" if md.get("url") else label
    if kind in ("contact", "dice"):
        return label
    return f"{label} _({not_downloaded(md)})_"


def render_md(chat, msgs, users, by_id):
    lines = [f"# {chat['title']}", ""]
    info = [f"Type: {chat['type']}", f"Messages: {len(msgs)}"]
    if msgs:
        info.append(f"{fmt_dt(msgs[0]['date'])} — {fmt_dt(msgs[-1]['date'])}")
    if chat.get("username"):
        info.append(f"@{chat['username']}")
    lines.append(" · ".join(info))
    if chat.get("about"):
        lines += ["", chat["about"]]
    if chat.get("participants"):
        people = ", ".join(p["name"] + (f" (@{p['username']})" if p.get("username") else "")
                           for p in chat["participants"][:300])
        more = len(chat["participants"]) - 300
        lines += ["", f"**Participants ({len(chat['participants'])}):** {people}" + (f", … +{more}" if more > 0 else "")]
    lines += ["", "---", ""]
    topics = chat.get("topics") or {}

    for m in msgs:
        ts = fmt_dt(m["date"])
        if m.get("action"):
            lines += [f"_[{ts}] {action_text(m, users)}_", ""]
            continue
        name = m.get("sender_name") or "Unknown"
        if m.get("post_author"):
            name += f" ({m['post_author']})"
        body = []
        if str(m.get("topic_id")) in topics:
            body.append(f"_# {topics[str(m['topic_id'])]}_")
        if m.get("reply_to_msg_id"):
            target = by_id.get(m["reply_to_msg_id"])
            if target:
                body.append(f"_↪ reply to {target.get('sender_name') or 'Unknown'}: “{snippet(target, 60)}”_")
            else:
                body.append(f"_↪ reply to message #{m['reply_to_msg_id']}_")
        if m.get("forward"):
            fw = m["forward"]
            when = f" ({fmt_dt(fw['date'])})" if fw.get("date") else ""
            body.append(f"_⤷ forwarded from {fw.get('from_name') or 'unknown'}{when}_")
        text = m.get("text_md") or m.get("text")
        if text:
            body.append(text)
        if m.get("media"):
            body.append(media_md(m["media"]))
        footer = []
        if m.get("reactions"):
            footer.append(" ".join(f"{r['reaction']} {r['count']}" for r in m["reactions"]))
        if m.get("edit_date"):
            footer.append("edited")
        if footer:
            body.append(f"<sub>{' · '.join(footer)}</sub>")
        content = "\n".join(body).replace("\n", "  \n")
        lines += [f"**[{ts}] {name}:** {content}", ""]
    return "\n".join(lines)


# ---------------------------------------------------------------- html

CSS = """
:root { --bg:#e7ebf0; --in:#fff; --out:#e1f7d5; --text:#111; --muted:#707579; --link:#2678b6; }
@media (prefers-color-scheme: dark) {
  :root { --bg:#0e1621; --in:#182533; --out:#2b5278; --text:#e9edf0; --muted:#8a99a8; --link:#6ab3f3; }
}
* { box-sizing:border-box; }
body { margin:0; background:var(--bg); color:var(--text); font:15px/1.4 -apple-system, BlinkMacSystemFont, "Segoe UI", sans-serif; }
a { color:var(--link); }
header, nav, main { max-width:820px; margin:0 auto; padding:12px 16px; }
header h1 { margin:6px 0; font-size:22px; }
.meta, nav, .foot, .day, .service { color:var(--muted); font-size:13px; }
.about { white-space:pre-wrap; }
nav a { margin-right:6px; }
.day { text-align:center; margin:18px 0 8px; }
.day span, .service span { background:rgba(0,0,0,.18); color:#fff; padding:3px 10px; border-radius:12px; }
.service { text-align:center; margin:8px 0; }
.msg { display:flex; margin:4px 0; }
.msg.out { justify-content:flex-end; }
.bubble { background:var(--in); border-radius:12px; padding:6px 10px; max-width:75%; box-shadow:0 1px 1px rgba(0,0,0,.12); overflow-wrap:anywhere; }
.out .bubble { background:var(--out); }
.from { font-weight:600; font-size:14px; }
.fwd, .topic { color:var(--link); font-size:13px; }
.reply { display:block; border-left:3px solid var(--link); padding:1px 8px; margin:3px 0; font-size:13px; text-decoration:none; color:inherit; opacity:.85; }
.text { white-space:pre-wrap; }
.media img, .media video { max-width:100%; max-height:420px; border-radius:8px; display:block; margin:4px 0; }
.media img.sticker { max-width:160px; }
.media audio { width:280px; max-width:100%; }
.media .missing { color:var(--muted); font-style:italic; }
.foot { text-align:right; margin-top:2px; }
.foot .reactions { float:left; }
:target .bubble { outline:2px solid var(--link); }
table { border-collapse:collapse; width:100%; background:var(--in); }
td, th { padding:6px 10px; border-bottom:1px solid rgba(128,128,128,.25); text-align:left; }
"""


def color_for(uid):
    return f"hsl({(int(uid or 0) * 47) % 360},55%,45%)"


def media_html(md):
    label = esc(media_label(md))
    path = md.get("path")
    if path:
        src = esc(url(path))
        if is_image(md):
            cls = ' class="sticker"' if md["type"] == "sticker" else ""
            return f'<a href="{src}"><img{cls} loading="lazy" src="{src}" alt="{label}"></a>'
        if is_video(md):
            loop = " autoplay loop muted playsinline" if md["type"] in ("gif", "sticker") else ' controls preload="metadata"'
            return f'<video{loop} src="{src}"></video><a href="{src}">{label}</a>'
        if md["type"] in ("voice", "audio"):
            return f'<audio controls preload="none" src="{src}"></audio><div>{label}</div>'
        return f'<a href="{src}">{label}</a>'
    kind = md.get("type")
    if kind in ("location", "live_location", "venue"):
        addr = f" — {esc(md['address'])}" if md.get("address") else ""
        return f'<a href="{esc(maps_link(md))}">{label}</a>{addr}'
    if kind == "poll":
        total = f" ({md['total_voters']} votes)" if md.get("total_voters") is not None else ""
        items = "".join(f"<li>{esc(a['text'])}" + (f" — {a['voters']}" if a.get("voters") is not None else "") + "</li>"
                        for a in md.get("answers", []))
        return f"<b>{label}</b>{total}<ul>{items}</ul>"
    if kind == "webpage":
        desc = f"<div>{esc(md['description'])}</div>" if md.get("description") else ""
        link = f'<a href="{esc(md["url"])}">{label}</a>' if md.get("url") else label
        return f'<div class="reply">{link}{desc}</div>'
    if kind in ("contact", "dice"):
        return label
    return f'<span class="missing">{label} ({esc(not_downloaded(md))})</span>'


def message_html(m, chat, users, by_id, page_of, page_names):
    ts = local(m["date"])
    full_ts = esc(ts.strftime("%Y-%m-%d %H:%M:%S %Z"))
    if m.get("action"):
        return (f'<div class="service" id="msg-{m["id"]}" title="{full_ts}">'
                f'<span>{esc(action_text(m, users))}</span></div>')

    parts = []
    if not m.get("out") or chat["type"] in ("channel", "saved"):
        name = esc(m.get("sender_name") or "Unknown")
        if m.get("post_author"):
            name += f" <small>({esc(m['post_author'])})</small>"
        parts.append(f'<div class="from" style="color:{color_for(m.get("sender_id"))}">{name}</div>')
    topics = chat.get("topics") or {}
    if str(m.get("topic_id")) in topics:
        parts.append(f'<div class="topic"># {esc(topics[str(m["topic_id"])])}</div>')
    if m.get("forward"):
        fw = m["forward"]
        when = f" · {fmt_dt(fw['date'])}" if fw.get("date") else ""
        parts.append(f'<div class="fwd">Forwarded from <b>{esc(fw.get("from_name") or "unknown")}</b>{when}</div>')
    if m.get("reply_to_msg_id"):
        rid = m["reply_to_msg_id"]
        target = by_id.get(rid)
        if target:
            href = f"{page_names[page_of[rid]]}#msg-{rid}"
            quote_text = m.get("reply_quote") or snippet(target)
            parts.append(f'<a class="reply" href="{href}"><b>{esc(target.get("sender_name") or "Unknown")}</b><br>'
                         f'{esc(quote_text)}</a>')
        else:
            parts.append(f'<div class="reply">Reply to message #{rid}</div>')
    if m.get("media"):
        parts.append(f'<div class="media">{media_html(m["media"])}</div>')
    text = m.get("text_html") or esc(m.get("text"))
    if text:
        parts.append(f'<div class="text">{text}</div>')

    foot = []
    if m.get("reactions"):
        foot.append('<span class="reactions">' +
                    " ".join(f"{esc(r['reaction'])} {r['count']}" for r in m["reactions"]) + "</span>")
    if m.get("views") is not None:
        foot.append(f"👁 {m['views']}")
    if m.get("edit_date"):
        foot.append(f'<span title="edited {esc(fmt_dt(m["edit_date"]))}">edited</span>')
    foot.append(f'<a href="#msg-{m["id"]}" title="{full_ts}" style="color:inherit;text-decoration:none">'
                f'{ts.strftime("%H:%M")}</a>')
    parts.append(f'<div class="foot">{" ".join(foot)}</div>')
    side = "out" if m.get("out") and chat["type"] not in ("channel",) else "in"
    return f'<div class="msg {side}" id="msg-{m["id"]}"><div class="bubble">{"".join(parts)}</div></div>'


def render_html(chat, msgs, users, by_id, cdir):
    pages = [msgs[i:i + PAGE_SIZE] for i in range(0, len(msgs), PAGE_SIZE)] or [[]]
    page_names = ["chat.html"] + [f"chat_{n}.html" for n in range(2, len(pages) + 1)]
    page_of = {m["id"]: n for n, page in enumerate(pages) for m in page}

    info = [esc(chat["type"]), f"{len(msgs)} messages"]
    if msgs:
        info.append(f"{fmt_dt(msgs[0]['date'])} — {fmt_dt(msgs[-1]['date'])}")
    if chat.get("username"):
        info.append(f"@{esc(chat['username'])}")
    about = f'<div class="about">{esc(chat["about"])}</div>' if chat.get("about") else ""
    people = ""
    if chat.get("participants"):
        names = ", ".join(esc(p["name"]) for p in chat["participants"])
        people = f'<details class="meta"><summary>{len(chat["participants"])} participants</summary>{names}</details>'

    for n, page in enumerate(pages):
        nav = ""
        if len(pages) > 1:
            links = []
            for k, p in enumerate(pages):
                span = f"{local(p[0]['date']):%Y-%m-%d} – {local(p[-1]['date']):%Y-%m-%d}"
                links.append(f"<b>{k + 1}</b>" if k == n else f'<a href="{page_names[k]}" title="{span}">{k + 1}</a>')
            prev = f'<a href="{page_names[n - 1]}">« prev</a>' if n else ""
            nxt = f'<a href="{page_names[n + 1]}">next »</a>' if n + 1 < len(pages) else ""
            nav = f"<nav>{prev} Page: {' '.join(links)} {nxt}</nav>"

        body, last_day = [], None
        for m in page:
            day = local(m["date"]).date()
            if day != last_day:
                body.append(f'<div class="day"><span>{day:%A, %d %B %Y}</span></div>')
                last_day = day
            body.append(message_html(m, chat, users, by_id, page_of, page_names))

        doc = f"""<!doctype html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<title>{esc(chat['title'])}</title><style>{CSS}</style></head>
<body><header><a href="../../index.html">← All chats</a><h1>{esc(chat['title'])}</h1>
<div class="meta">{' · '.join(info)}</div>{about}{people}</header>
{nav}<main>
{chr(10).join(body)}
</main>{nav}</body></html>
"""
        (cdir / page_names[n]).write_text(doc, encoding="utf-8")
    for stale in cdir.glob("chat_*.html"):
        if stale.name not in page_names:
            stale.unlink()


# ---------------------------------------------------------------- index

def render_index(out, rows):
    rows.sort(key=lambda r: r["last"] or "", reverse=True)
    md = ["# Telegram export", "", f"{len(rows)} chats · rendered {dt.datetime.now():%Y-%m-%d %H:%M}", "",
          "| Chat | Type | Messages | First | Last |", "|---|---|---|---|---|"]
    trs = []
    for r in rows:
        first = fmt_dt(r["first"]) if r["first"] else ""
        last = fmt_dt(r["last"]) if r["last"] else ""
        d = url(r["dir"])
        title_md = r["title"].replace("|", "\\|")
        md.append(f"| [{title_md}](chats/{d}/chat.md) | {r['type']} | {r['count']} | {first} | {last} |")
        trs.append(f'<tr><td><a href="chats/{esc(d)}/chat.html">{esc(r["title"])}</a> '
                   f'<small>(<a href="chats/{esc(d)}/chat.md">md</a>)</small></td>'
                   f"<td>{esc(r['type'])}</td><td>{r['count']}</td><td>{first}</td><td>{last}</td></tr>")
    (out / "index.md").write_text("\n".join(md) + "\n", encoding="utf-8")
    me = json.loads((out / "me.json").read_text(encoding="utf-8")) if (out / "me.json").exists() else {}
    who = f" of {esc(me.get('name'))}" if me.get("name") else ""
    (out / "index.html").write_text(f"""<!doctype html>
<html lang="en"><head><meta charset="utf-8"><title>Telegram export</title><style>{CSS}</style></head>
<body><header><h1>Telegram export{who}</h1>
<div class="meta">{len(rows)} chats · rendered {dt.datetime.now():%Y-%m-%d %H:%M}</div></header>
<main><table><tr><th>Chat</th><th>Type</th><th>Messages</th><th>First</th><th>Last</th></tr>
{chr(10).join(trs)}
</table></main></body></html>
""", encoding="utf-8")


# ---------------------------------------------------------------- main

def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--config", type=Path, default=ROOT / "config.toml")
    p.add_argument("--output", type=Path, help="export directory (default: output_dir from config, else ./output)")
    args = p.parse_args()

    cfg = tomllib.loads(args.config.read_text(encoding="utf-8")) if args.config.exists() else {}
    out = args.output or Path(cfg.get("output_dir", "output"))
    out = out if out.is_absolute() else ROOT / out
    users = json.loads((out / "users.json").read_text(encoding="utf-8")) if (out / "users.json").exists() else {}

    rows = []
    for cdir in sorted((out / "chats").glob("*/")):
        if not (cdir / "chat.json").exists():
            continue
        chat = json.loads((cdir / "chat.json").read_text(encoding="utf-8"))
        msgs = load_messages(cdir / "messages.jsonl")
        by_id = {m["id"]: m for m in msgs}
        (cdir / "chat.md").write_text(render_md(chat, msgs, users, by_id), encoding="utf-8")
        render_html(chat, msgs, users, by_id, cdir)
        rows.append({"dir": cdir.name, "title": chat["title"], "type": chat["type"], "count": len(msgs),
                     "first": msgs[0]["date"] if msgs else None, "last": msgs[-1]["date"] if msgs else None})
        print(f"{chat['title']}: {len(msgs)} messages")
    render_index(out, rows)
    print(f"Rendered {len(rows)} chats -> {out / 'index.html'}")


if __name__ == "__main__":
    main()
