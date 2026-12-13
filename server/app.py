"""Lifestyle & Habits: Flask API + dashboard.

Run:   python app.py        then open http://127.0.0.1:5000
"""
import json
import os
import re
import secrets
import time
from datetime import date, timedelta

from flask import Flask, jsonify, request, send_from_directory, session
from werkzeug.security import check_password_hash, generate_password_hash

import db
import logic
import ml

BASE_DIR = os.path.dirname(os.path.abspath(__file__))
app = Flask(__name__, static_folder=os.path.join(BASE_DIR, "static"), static_url_path="/static")


def load_secret_key():
    """Key that signs the login cookie. Taken from LH_SECRET, or created once and kept in .secret_key."""
    env = os.environ.get("LH_SECRET")
    if env:
        return env
    path = os.path.join(BASE_DIR, ".secret_key")
    try:
        with open(path) as f:
            key = f.read().strip()
        if key:
            return key
    except OSError:
        pass
    key = secrets.token_hex(32)
    try:
        with open(path, "w") as f:
            f.write(key)
    except OSError:
        pass  # read-only folder: the key lives only for this run (everyone is logged out on restart)
    return key


app.secret_key = load_secret_key()
app.config.update(SESSION_COOKIE_HTTPONLY=True, SESSION_COOKIE_SAMESITE="Lax",
                  PERMANENT_SESSION_LIFETIME=timedelta(days=7))

db.init_db()
ml.load_models()


class ApiError(Exception):
    def __init__(self, message, status=400):
        super().__init__(message)
        self.message = message
        self.status = status


@app.errorhandler(ApiError)
def handle_api_error(e):
    return jsonify({"error": e.message}), e.status


@app.errorhandler(ml.ModelUnavailable)
def handle_model_error(e):
    return jsonify({"error": str(e), "code": "model_unavailable"}), 503


@app.errorhandler(404)
def handle_404(e):
    return jsonify({"error": "Not found"}), 404


@app.errorhandler(Exception)
def handle_unexpected(e):
    app.logger.exception(e)
    return jsonify({"error": "Server error: %s" % e}), 500


# ------------------------------------------------------------------ helpers
def body():
    data = request.get_json(silent=True)
    if not isinstance(data, dict):
        raise ApiError("Send a JSON body.")
    return data


def current_uid():
    """Id of the logged-in user (401 if nobody is logged in)."""
    uid = session.get("uid")
    if uid is None or not db.q("SELECT id FROM lifestyle_profiles WHERE id = ?", (uid,), one=True):
        session.clear()
        raise ApiError("Please log in.", 401)
    return uid


def user_id_arg(data=None):
    """The user's id always comes from the login. A user_id sent by the page must match it."""
    uid = current_uid()
    raw = (data or {}).get("user_id") if data is not None else request.args.get("user_id")
    if raw not in (None, ""):
        try:
            given = int(raw)
        except (TypeError, ValueError):
            raise ApiError("user_id must be a number.")
        if given != uid:
            raise ApiError("You can only open your own data.", 403)
    return uid


OPEN_PATHS = {"/api/health", "/api/auth/login", "/api/auth/register", "/api/auth/logout", "/api/auth/me"}


@app.before_request
def require_login():
    if request.path.startswith("/api/") and request.path not in OPEN_PATHS:
        current_uid()


def public_profile(row):
    return {k: v for k, v in row.items() if k != "password_hash"}


def need_fields(data, fields):
    missing = [f for f in fields if data.get(f) in (None, "")]
    if missing:
        raise ApiError("Missing fields: " + ", ".join(missing))


def num(data, field, lo=None, hi=None, integer=False):
    try:
        v = float(data[field])
    except (TypeError, ValueError, KeyError):
        raise ApiError("%s must be a number." % field)
    if (lo is not None and v < lo) or (hi is not None and v > hi):
        raise ApiError("%s must be between %s and %s." % (field, lo, hi))
    return int(round(v)) if integer else v


def iso_date(value, field="date"):
    try:
        return date.fromisoformat(str(value)[:10]).isoformat()
    except ValueError:
        raise ApiError("%s must look like 2025-05-20." % field)


# ------------------------------------------------------------------ pages / health
@app.route("/")
def index():
    return send_from_directory(app.static_folder, "index.html")


@app.route("/api/health")
def health():
    return jsonify({"ok": True, "models": ml.status()})


# ------------------------------------------------------------------ login / accounts
FAILED_LOGINS = {}  # "username|ip" -> times of recent wrong passwords
DUMMY_HASH = generate_password_hash("not-a-real-password", method="pbkdf2:sha256")


def clean_username(raw):
    u = str(raw or "").strip().lower()
    if not re.fullmatch(r"[a-z0-9_.-]{3,30}", u):
        raise ApiError("Username: 3 to 30 characters, only letters, numbers, _ . -")
    return u


def clean_password(raw):
    p = str(raw or "")
    if len(p) < 6:
        raise ApiError("Password must be at least 6 characters.")
    if len(p) > 200:
        raise ApiError("Password is too long.")
    return p


def start_session(uid):
    session.clear()
    session["uid"] = uid
    session.permanent = True


@app.route("/api/auth/register", methods=["POST"])
def register():
    d = body()
    need_fields(d, ["name", "username", "password"])
    username = clean_username(d["username"])
    password = clean_password(d["password"])
    if db.q("SELECT id FROM lifestyle_profiles WHERE username = ?", (username,), one=True):
        raise ApiError("That username is already taken.", 409)
    uid = db.ex(
        """INSERT INTO lifestyle_profiles (name, age, gender, occupation, chronotype, username, password_hash)
           VALUES (?, ?, ?, ?, ?, ?, ?)""",
        (str(d["name"]).strip()[:60], d.get("age"), d.get("gender"), d.get("occupation"), d.get("chronotype"),
         username, generate_password_hash(password, method="pbkdf2:sha256")),
    )
    logic.create_auto_habits(uid)
    start_session(uid)
    row = db.q("SELECT * FROM lifestyle_profiles WHERE id = ?", (uid,), one=True)
    return jsonify({"user": public_profile(row)}), 201


@app.route("/api/auth/login", methods=["POST"])
def login():
    d = body()
    username = str(d.get("username") or "").strip().lower()
    password = str(d.get("password") or "")
    key = "%s|%s" % (username, request.remote_addr)
    now = time.time()
    recent = [t for t in FAILED_LOGINS.get(key, []) if now - t < 300]
    FAILED_LOGINS[key] = recent
    if len(recent) >= 5:
        raise ApiError("Too many wrong attempts. Wait 5 minutes and try again.", 429)
    row = db.q("SELECT * FROM lifestyle_profiles WHERE username = ?", (username,), one=True)
    stored = row["password_hash"] if row and row.get("password_hash") else DUMMY_HASH
    ok = check_password_hash(stored, password) and bool(row and row.get("password_hash"))
    if not ok:
        recent.append(now)
        raise ApiError("Wrong username or password.", 401)
    FAILED_LOGINS.pop(key, None)
    start_session(row["id"])
    return jsonify({"user": public_profile(row)})


@app.route("/api/auth/logout", methods=["POST"])
def logout():
    session.clear()
    return jsonify({"ok": True})


@app.route("/api/auth/me")
def me():
    uid = session.get("uid")
    row = db.q("SELECT * FROM lifestyle_profiles WHERE id = ?", (uid,), one=True) if uid is not None else None
    return jsonify({"user": public_profile(row) if row else None})


# ------------------------------------------------------------------ daily check-in (Sleep Tracker)
@app.route("/api/daily-log", methods=["POST"])
def add_daily_log():
    d = body()
    uid = user_id_arg(d)
    need_fields(d, ["log_date", "bedtime", "sleep_hours", "screen_time_hours", "steps",
                    "exercise_minutes", "caffeine_mg", "mood_score", "productivity_rating"])
    log_date = iso_date(d["log_date"], "log_date")
    if not re.fullmatch(r"([01]?\d|2[0-3]):[0-5]\d", str(d["bedtime"])):
        raise ApiError("bedtime must look like 23:30.")
    row = {
        "log_date": log_date,
        "bedtime": str(d["bedtime"]),
        "sleep_hours": num(d, "sleep_hours", 0, 24),
        "screen_time_hours": num(d, "screen_time_hours", 0, 24),
        "steps": num(d, "steps", 0, 100000, integer=True),
        "exercise_minutes": num(d, "exercise_minutes", 0, 600, integer=True),
        "caffeine_mg": num(d, "caffeine_mg", 0, 2000, integer=True),
        "mood_score": num(d, "mood_score", 1, 10),
        "productivity_rating": num(d, "productivity_rating", 1, 10, integer=True),
    }
    db.ex(
        """INSERT INTO sleep_logs (user_id, log_date, bedtime, sleep_hours) VALUES (?, ?, ?, ?)
           ON CONFLICT(user_id, log_date) DO UPDATE SET bedtime = excluded.bedtime,
           sleep_hours = excluded.sleep_hours""",
        (uid, log_date, row["bedtime"], row["sleep_hours"]),
    )
    db.ex(
        """INSERT INTO daily_metrics (user_id, log_date, screen_time_hours, steps, exercise_minutes,
               caffeine_mg, mood_score, productivity_rating) VALUES (?, ?, ?, ?, ?, ?, ?, ?)
           ON CONFLICT(user_id, log_date) DO UPDATE SET screen_time_hours = excluded.screen_time_hours,
           steps = excluded.steps, exercise_minutes = excluded.exercise_minutes,
           caffeine_mg = excluded.caffeine_mg, mood_score = excluded.mood_score,
           productivity_rating = excluded.productivity_rating""",
        (uid, log_date, row["screen_time_hours"], row["steps"], row["exercise_minutes"],
         row["caffeine_mg"], row["mood_score"], row["productivity_rating"]),
    )
    logic.sync_auto_habit_logs(uid, row)
    saved = logic.enrich(row)
    return jsonify({"saved": True, "habits_done": saved["habits_done"],
                    "habit_flags": saved["flags"],
                    "productivity_class": saved["productivity_class"]}), 201


@app.route("/api/daily-log", methods=["GET"])
def list_daily_logs():
    uid = user_id_arg()
    limit = min(int(request.args.get("limit", 30)), 365)
    rows = logic.daily_rows(uid)[-limit:]
    for r in rows:
        r.pop("flags", None)
    return jsonify({"user_id": uid, "logs": rows})


# ------------------------------------------------------------------ habits
@app.route("/api/habits", methods=["GET"])
def get_habits():
    return jsonify(logic.habit_overview(user_id_arg()))


@app.route("/api/habits", methods=["POST"])
def add_habit():
    d = body()
    uid = user_id_arg(d)
    need_fields(d, ["name"])
    hid = db.ex("INSERT INTO habits (user_id, name, kind) VALUES (?, ?, 'manual')", (uid, d["name"]))
    return jsonify({"id": hid, "name": d["name"], "kind": "manual"}), 201


@app.route("/api/habits/<int:hid>/log", methods=["POST"])
def log_habit(hid):
    d = body()
    h = db.q("SELECT * FROM habits WHERE id = ?", (hid,), one=True)
    if not h or h["user_id"] != current_uid():
        raise ApiError("Habit not found.", 404)
    if h["kind"] == "auto":
        raise ApiError("This habit is computed automatically from your daily check-in.")
    log_date = iso_date(d.get("log_date") or logic.ref_date_for(h["user_id"]).isoformat(), "log_date")
    done = 1 if d.get("completed", True) else 0
    db.ex(
        """INSERT INTO habit_logs (habit_id, user_id, log_date, completed) VALUES (?, ?, ?, ?)
           ON CONFLICT(habit_id, log_date) DO UPDATE SET completed = excluded.completed""",
        (hid, h["user_id"], log_date, done),
    )
    return jsonify({"saved": True, "log_date": log_date, "completed": done}), 201


# ------------------------------------------------------------------ tasks
@app.route("/api/tasks", methods=["GET"])
def get_tasks():
    return jsonify(logic.tasks_overview(user_id_arg(), request.args.get("status")))


@app.route("/api/tasks", methods=["POST"])
def add_task():
    d = body()
    uid = user_id_arg(d)
    need_fields(d, ["title"])
    due = iso_date(d["due_date"], "due_date") if d.get("due_date") else None
    priority = d.get("priority", "medium")
    if priority not in ("low", "medium", "high"):
        raise ApiError("priority must be low, medium or high.")
    tid = db.ex("INSERT INTO tasks (user_id, title, due_date, priority) VALUES (?, ?, ?, ?)",
                (uid, d["title"], due, priority))
    db.ex("INSERT INTO task_logs (task_id, user_id, action) VALUES (?, ?, 'created')", (tid, uid))
    return jsonify({"id": tid}), 201


def get_task(tid):
    t = db.q("SELECT * FROM tasks WHERE id = ?", (tid,), one=True)
    if not t or t["user_id"] != current_uid():
        raise ApiError("Task not found.", 404)
    return t


@app.route("/api/tasks/<int:tid>/complete", methods=["POST"])
def complete_task(tid):
    t = get_task(tid)
    when = logic.ref_date_for(t["user_id"]).isoformat()
    db.ex("UPDATE tasks SET status = 'done', completed_at = ? WHERE id = ?", (when, tid))
    db.ex("INSERT INTO task_logs (task_id, user_id, action, created_at) VALUES (?, ?, 'completed', ?)",
          (tid, t["user_id"], when))
    return jsonify({"id": tid, "status": "done"})


@app.route("/api/tasks/<int:tid>/postpone", methods=["POST"])
def postpone_task(tid):
    d = body()
    t = get_task(tid)
    need_fields(d, ["new_due_date"])
    new_due = iso_date(d["new_due_date"], "new_due_date")
    when = logic.ref_date_for(t["user_id"]).isoformat()
    db.ex("UPDATE tasks SET due_date = ? WHERE id = ?", (new_due, tid))
    db.ex("INSERT INTO task_logs (task_id, user_id, action, note, created_at) VALUES (?, ?, 'postponed', ?, ?)",
          (tid, t["user_id"], "%s -> %s" % (t["due_date"], new_due), when))
    return jsonify({"id": tid, "due_date": new_due})


@app.route("/api/tasks/<int:tid>", methods=["DELETE"])
def delete_task(tid):
    get_task(tid)
    db.ex("DELETE FROM tasks WHERE id = ?", (tid,))
    return jsonify({"deleted": tid})


# ------------------------------------------------------------------ goals
@app.route("/api/goals", methods=["GET"])
def get_goals():
    return jsonify({"goals": logic.goals_overview(user_id_arg())})


@app.route("/api/goals", methods=["POST"])
def add_goal():
    d = body()
    uid = user_id_arg(d)
    need_fields(d, ["title", "target_value", "deadline"])
    start_date = iso_date(d.get("start_date") or logic.ref_date_for(uid).isoformat(), "start_date")
    deadline = iso_date(d["deadline"], "deadline")
    if deadline <= start_date:
        raise ApiError("deadline must be after the start date.")
    gid = db.ex(
        """INSERT INTO personal_goals (user_id, title, target_value, unit, start_value, start_date, deadline)
           VALUES (?, ?, ?, ?, ?, ?, ?)""",
        (uid, d["title"], num(d, "target_value"), d.get("unit"),
         float(d.get("start_value", 0)), start_date, deadline),
    )
    return jsonify({"id": gid}), 201


@app.route("/api/goals/<int:gid>/progress", methods=["POST"])
def add_goal_progress(gid):
    d = body()
    g = db.q("SELECT * FROM personal_goals WHERE id = ?", (gid,), one=True)
    if not g or g["user_id"] != current_uid():
        raise ApiError("Goal not found.", 404)
    need_fields(d, ["value"])
    log_date = iso_date(d.get("log_date") or logic.ref_date_for(g["user_id"]).isoformat(), "log_date")
    db.ex(
        """INSERT INTO goal_progress (goal_id, log_date, value) VALUES (?, ?, ?)
           ON CONFLICT(goal_id, log_date) DO UPDATE SET value = excluded.value""",
        (gid, log_date, num(d, "value")),
    )
    return jsonify(logic.goal_projection(db.q("SELECT * FROM personal_goals WHERE id = ?", (gid,), one=True))), 201


# ------------------------------------------------------------------ analytics / predictions / reports
@app.route("/api/analytics/productivity")
def get_analytics():
    return jsonify(logic.analytics(user_id_arg()))


@app.route("/api/predict/habit-adherence")
def predict_habit():
    return jsonify(logic.predict_next_week(user_id_arg()))


@app.route("/api/predict/productivity", methods=["POST"])
def predict_prod():
    d = body()
    uid = user_id_arg(d)
    feats = d.get("features")
    if feats is not None:
        need_fields(feats, ["sleep_hours", "screen_time_hours", "steps", "exercise_minutes", "caffeine_mg"])
        if feats.get("bedtime_num") in (None, "") and not feats.get("bedtime"):
            raise ApiError("Send bedtime (like 23:30) or bedtime_num.")
        for k in ("sleep_hours", "screen_time_hours", "steps", "exercise_minutes", "caffeine_mg"):
            feats[k] = num(feats, k, 0)
        if feats.get("bedtime_num") not in (None, ""):
            feats["bedtime_num"] = num(feats, "bedtime_num", 0, 24)
        else:
            feats["bedtime_num"] = None
    return jsonify(logic.predict_productivity_for(uid, feats))


@app.route("/api/reports/weekly", methods=["GET", "POST"])
def weekly_report():
    uid = user_id_arg(body() if request.method == "POST" else None)
    ws = request.args.get("week_start")
    return jsonify(logic.build_weekly_report(uid, ws))


@app.route("/api/reports")
def list_reports():
    uid = user_id_arg()
    rows = db.q("SELECT week_start, created_at FROM productivity_reports WHERE user_id = ? ORDER BY week_start DESC", (uid,))
    return jsonify({"reports": rows})


@app.route("/api/dashboard")
def get_dashboard():
    return jsonify(logic.dashboard(user_id_arg()))


def lan_ip():
    """The PC's address on the Wi-Fi network (what the phone must type)."""
    import socket
    try:
        sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        sock.connect(("10.255.255.255", 1))
        ip = sock.getsockname()[0]
        sock.close()
        return ip
    except OSError:
        return "YOUR-PC-IP"


if __name__ == "__main__":
    import sys
    port = int(os.environ.get("PORT", 5000))
    phone = "--phone" in sys.argv or os.environ.get("LH_HOST") == "0.0.0.0"
    host = "0.0.0.0" if phone else "127.0.0.1"
    print("\nLifestyle & Habits is running: http://127.0.0.1:%d" % port)
    if phone:
        print("Phone mode ON. In the phone app, type this server address:  %s:%d" % (lan_ip(), port))
        print("(phone and PC must be on the same Wi-Fi)\n")
    else:
        print("Tip: run  python app.py --phone  to let the Mind Garden phone app connect.\n")
    app.run(host=host, port=port, debug=False)
