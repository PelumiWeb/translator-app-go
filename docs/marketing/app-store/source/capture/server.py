"""Answers the app as the server would, with Rosa's story. Only for taking the
App Store's pictures; everyone in it is made up. Runs on localhost:8099."""
import datetime as dt
import io
import json
import math
import struct
import threading
import time
import wave
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

ROSA = "11111111-0000-4000-8000-000000000001"
today = dt.datetime.now().astimezone().replace(hour=9, minute=0, second=0, microsecond=0)


def at(minutes, days=0):
    t = today - dt.timedelta(days=days) + dt.timedelta(minutes=minutes)
    return t.astimezone(dt.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def person(id, name, handle, lang):
    return {"id": id, "display_name": name, "handle": handle, "language": lang}


def message(id, room, who, lang, words, to, translated, when, kind="voice", ms=6500, status="ready"):
    voice = "own" if kind == "voice" and status == "ready" else "none"
    return {
        "id": id, "room_id": room, "sender_id": who, "mine": who == "mateo", "kind": kind, "lang": lang,
        "transcript": words, "duration_ms": ms if kind == "voice" else 0, "created_at": when,
        "renditions": [{"lang": to, "status": status, "text": translated, "voice": voice,
                        **({"audio_url": f"/v1/messages/{id}/audio?lang={to}"} if voice == "own" else {})}],
    }


rosa = person("rosa", "Abuela Rosa", "abuela.rosa", "es")
messages = [
    message("m1", ROSA, "mateo", "en", "How’s the garden this year?", "es", "¿Cómo está el jardín este año?", at(495, 1), kind="text"),
    message("m2", ROSA, "rosa", "es", "Ven en agosto, mijo. El jardín estará lleno y te voy a hacer tamales de elote.",
            "en", "Come in August, my boy. The garden will be full, and I’ll make you corn tamales.", at(32)),
]


def room(n, who, last, unread=0):
    id = f"11111111-0000-4000-8000-00000000000{n}"
    return {"id": id, "people": [who], "last_message": last, "unread": unread, "created_at": at(0, 30)}


def rooms():
    def other(n, name, handle, lang, words, english, when, kind="voice", unread=0):
        who = person(handle, name, handle, lang)
        id = f"11111111-0000-4000-8000-00000000000{n}"
        return room(n, who, message(f"r{n}", id, handle, lang, words, "en", english, when, kind), unread)
    return [
        room(1, rosa, messages[-1], 1 if not messages[-1]["mine"] else 0),
        other(2, "Amélie", "amelie", "fr", "On garde une place pour toi dimanche.", "We’re saving you a seat on Sunday.", at(5), unread=1),
        other(3, "Tunde", "tunde", "yo", "Mo ti dé ilé láyọ̀.", "I got home safely.", at(700, 1)),
        other(4, "João", "joao", "pt", "O jogo começa às oito. Traz a tua irmã!", "The game starts at eight. Bring your sister!", at(610, 1), "text"),
        other(5, "Minji", "minji", "ko", "사진 고마워요. 정말 예뻐요.", "Thank you for the photos. They’re beautiful.", at(540, 2)),
    ]


def wav(seconds):
    out = io.BytesIO()
    with wave.open(out, "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(16000)
        w.writeframes(b"".join(struct.pack("<h", int(4000 * math.sin(i / 14))) for i in range(int(seconds * 16000))))
    return out.getvalue()


listeners, lock = [], threading.Lock()


def tell(message_id):
    with lock:
        for wfile in list(listeners):
            try:
                wfile.write(f'event: room\ndata: {json.dumps({"room_id": ROSA, "message_id": message_id})}\n\n'.encode()); wfile.flush()
            except OSError:
                listeners.remove(wfile)


def deliver(sent):
    """The note's way to its listener, a little quicker than in life."""
    r = sent["renditions"][0]
    time.sleep(1.3); r["status"] = "speaking"; tell(sent["id"])
    time.sleep(1.6); r.update(status="ready", voice="own", audio_url=f'/v1/messages/{sent["id"]}/audio?lang=es'); tell(sent["id"])


class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, *args):
        pass

    def answer(self, body, status=200, kind="application/json"):
        data = body if isinstance(body, bytes) else json.dumps(body).encode()
        self.send_response(status); self.send_header("Content-Type", kind)
        self.send_header("Content-Length", str(len(data))); self.end_headers(); self.wfile.write(data)

    def do_GET(self):
        path = self.path.split("?")[0]
        me = {**person("mateo", "Mateo", "mateo", "en"), "services_consent": "2026-11-23"}
        if path == "/v1/me/events":
            self.send_response(200); self.send_header("Content-Type", "text/event-stream"); self.end_headers()
            self.wfile.write(b"event: ready\ndata: {}\n\n"); self.wfile.flush()
            with lock: listeners.append(self.wfile)
            while True:
                time.sleep(10)
                try: self.wfile.write(b": keep-alive\n\n"); self.wfile.flush()
                except OSError: return
        elif path == "/v1/me": self.answer(me)
        elif path == "/v1/me/subscription": self.answer({"required": False, "state": "none"})
        elif path == "/v1/me/voice": self.answer({"consent_version": "2026-10-31", "consented_at": at(0, 40)})
        elif path == "/v1/me/voice/audio": self.answer(wav(20), kind="audio/wav")
        elif path.startswith("/v1/users/"): self.answer(rosa)
        elif path == "/v1/rooms": self.answer({"rooms": rooms()})
        elif path.endswith("/messages"): self.answer({"messages": messages})
        elif path.startswith("/v1/rooms/"): self.answer(rooms()[0])
        elif path.endswith("/audio"): self.answer(wav(6.5), kind="audio/wav")
        elif path.startswith("/v1/messages/"): self.answer(next(m for m in messages if m["id"] == path.split("/")[3]))
        else: self.answer({"error": {"code": "not_found", "message": path}}, 404)

    def do_POST(self):
        self.rfile.read(int(self.headers.get("Content-Length") or 0))
        if self.path.endswith("/messages"):
            sent = message("m3", ROSA, "mateo", "en", "Abuela, I got the job! I start in September, so August is perfect.",
                           "es", "¡Abuela, conseguí el trabajo! Empiezo en septiembre, así que agosto es perfecto.",
                           at(41), ms=4500, status="translating")
            messages.append(sent)
            threading.Thread(target=deliver, args=(sent,), daemon=True).start()
            self.answer(sent, 201)
        else: self.answer({})

    do_PUT = do_PATCH = do_DELETE = do_POST


ThreadingHTTPServer(("127.0.0.1", 8099), Handler).serve_forever()
