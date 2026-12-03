"""Piacere API: one Lambda behind a function URL, one DynamoDB table.

Items (single key `pk`):
  p#<id>            profile (contact is only returned to matches)
  s#<from>#<to>     swipe
  m#<idA>#<idB>     match (ids sorted), with the agreed slot
"""
import base64
import json
import os
import re
import time

import boto3

TABLE = boto3.resource("dynamodb").Table(os.environ.get("TABLE", "piacere"))
ID = re.compile(r"^[a-z0-9]{8,40}$")
PUBLIC = ("id", "side", "name", "title", "pitch", "skills", "photo")


def resp(code, body):
    return {"statusCode": code, "headers": {"content-type": "application/json"},
            "body": json.dumps(body, default=lambda o: int(o))}


def text(value, limit):
    return str(value or "").strip()[:limit]


def scan(prefix):
    items, kwargs = [], {}
    while True:
        page = TABLE.scan(**kwargs)
        items += [i for i in page.get("Items", []) if i["pk"].startswith(prefix)]
        if "LastEvaluatedKey" not in page or len(items) > 1000:
            return items
        kwargs["ExclusiveStartKey"] = page["LastEvaluatedKey"]


def get(pk):
    return TABLE.get_item(Key={"pk": pk}).get("Item")


def public(profile):
    return {k: profile[k] for k in PUBLIC if k in profile}


def match_key(a, b):
    return "m#" + "#".join(sorted([a, b]))


def handler(event, context):
    try:
        method = event.get("requestContext", {}).get("http", {}).get("method", "GET")
        if method == "GET":
            body = event.get("queryStringParameters") or {}
        else:
            raw = event.get("body") or "{}"
            if event.get("isBase64Encoded"):
                raw = base64.b64decode(raw).decode("utf-8")
            body = json.loads(raw)
        action = body.get("action")
        if action == "ping":
            return resp(200, {"ok": True})

        pid, tok = str(body.get("id", "")), str(body.get("tok", ""))
        if not ID.match(pid) or not ID.match(tok):
            return resp(400, {"error": "bad id"})
        me = get("p#" + pid)

        if action == "join":
            if me and me.get("tok") != tok:
                return resp(403, {"error": "forbidden"})
            side = body.get("side")
            skills = [int(s) for s in (body.get("skills") or [])][:5]
            name = text(body.get("name"), 40)
            if side not in ("seeker", "company") or not name or any(s < 0 or s > 13 for s in skills):
                return resp(400, {"error": "bad profile"})
            photo = body.get("photo") or ""
            if not (isinstance(photo, str) and photo.startswith("data:image/jpeg;base64,") and len(photo) < 90000):
                photo = ""
            TABLE.put_item(Item={
                "pk": "p#" + pid, "id": pid, "tok": tok, "side": side, "name": name,
                "title": text(body.get("title"), 60), "pitch": text(body.get("pitch"), 140),
                "contact": text(body.get("contact"), 80), "photo": photo, "skills": skills, "ts": int(time.time() * 1000)})
            return resp(200, {"ok": True})

        if not me or me.get("tok") != tok:
            return resp(403, {"error": "forbidden"})

        if action == "deck":
            seen = {s["pk"].split("#")[2] for s in scan("s#" + pid + "#")}
            everyone = scan("p#")
            others = [p for p in everyone if p["side"] != me["side"] and p["id"] not in seen]
            others.sort(key=lambda p: -int(p.get("ts", 0)))
            return resp(200, {"profiles": [public(p) for p in others[:100]], "count": len(everyone)})

        if action == "swipe":
            to = str(body.get("to", ""))
            other = get("p#" + to) if ID.match(to) else None
            if not other or other["side"] == me["side"]:
                return resp(404, {"error": "not found"})
            yes = bool(body.get("yes"))
            TABLE.put_item(Item={"pk": "s#%s#%s" % (pid, to), "yes": yes, "ts": int(time.time() * 1000)})
            back = get("s#%s#%s" % (to, pid)) if yes else None
            if back and back.get("yes"):
                key = match_key(pid, to)
                if not get(key):
                    TABLE.put_item(Item={"pk": key, "ts": int(time.time() * 1000)})
                return resp(200, {"match": dict(public(other), contact=other.get("contact", ""))})
            return resp(200, {"match": None})

        if action == "matches":
            out = []
            for m in scan("m#"):
                ids = m["pk"].split("#")[1:]
                if pid not in ids:
                    continue
                other = get("p#" + [i for i in ids if i != pid][0])
                if other:
                    out.append({"other": dict(public(other), contact=other.get("contact", "")),
                                "slot": m.get("slot"), "by": m.get("by")})
            return resp(200, {"matches": out})

        if action == "slot":
            key = match_key(pid, str(body.get("to", "")))
            m = get(key)
            if not m:
                return resp(404, {"error": "no match"})
            m["slot"] = int(body.get("slot"))
            m["by"] = pid
            TABLE.put_item(Item=m)
            return resp(200, {"ok": True})

        if action == "leave":
            for item in scan("s#") + scan("m#"):
                if pid in item["pk"].split("#")[1:]:
                    TABLE.delete_item(Key={"pk": item["pk"]})
            TABLE.delete_item(Key={"pk": "p#" + pid})
            return resp(200, {"ok": True})

        return resp(400, {"error": "unknown action"})
    except Exception as exc:  # keep the API answering with JSON
        print("error", repr(exc))
        return resp(500, {"error": "server error"})
