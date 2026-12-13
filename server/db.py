"""Database layer (SQLite).

Creates the 10 tables required by the project (section G of the brief)
plus one extra table, `daily_metrics`, that stores the inputs the two
ML models need (steps, exercise, caffeine, screen time, mood, productivity).
"""
import os
import sqlite3

BASE_DIR = os.path.dirname(os.path.abspath(__file__))
DB_PATH = os.environ.get("LH_DB", os.path.join(BASE_DIR, "lifestyle.db"))

SCHEMA = """
CREATE TABLE IF NOT EXISTS lifestyle_profiles (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    name TEXT NOT NULL,
    age INTEGER,
    gender TEXT,
    occupation TEXT,
    chronotype TEXT,
    username TEXT,                 -- login name (lower case, unique)
    password_hash TEXT,            -- never the password itself
    created_at TEXT DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS sleep_logs (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    user_id INTEGER NOT NULL REFERENCES lifestyle_profiles(id) ON DELETE CASCADE,
    log_date TEXT NOT NULL,
    bedtime TEXT,
    sleep_hours REAL NOT NULL,
    UNIQUE(user_id, log_date)
);

CREATE TABLE IF NOT EXISTS daily_metrics (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    user_id INTEGER NOT NULL REFERENCES lifestyle_profiles(id) ON DELETE CASCADE,
    log_date TEXT NOT NULL,
    screen_time_hours REAL NOT NULL,
    steps INTEGER NOT NULL,
    exercise_minutes INTEGER NOT NULL,
    caffeine_mg INTEGER NOT NULL,
    mood_score REAL NOT NULL,
    productivity_rating INTEGER NOT NULL,
    UNIQUE(user_id, log_date)
);

CREATE TABLE IF NOT EXISTS habits (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    user_id INTEGER NOT NULL REFERENCES lifestyle_profiles(id) ON DELETE CASCADE,
    name TEXT NOT NULL,
    kind TEXT NOT NULL DEFAULT 'manual',   -- 'auto' (computed from daily log) or 'manual'
    auto_key TEXT,                          -- sleep / early / exercise / steps / caffeine
    active INTEGER NOT NULL DEFAULT 1,
    created_at TEXT DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS habit_logs (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    habit_id INTEGER NOT NULL REFERENCES habits(id) ON DELETE CASCADE,
    user_id INTEGER NOT NULL,
    log_date TEXT NOT NULL,
    completed INTEGER NOT NULL,
    UNIQUE(habit_id, log_date)
);

CREATE TABLE IF NOT EXISTS tasks (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    user_id INTEGER NOT NULL REFERENCES lifestyle_profiles(id) ON DELETE CASCADE,
    title TEXT NOT NULL,
    due_date TEXT,
    priority TEXT NOT NULL DEFAULT 'medium',
    status TEXT NOT NULL DEFAULT 'pending',  -- pending / done
    created_at TEXT DEFAULT CURRENT_TIMESTAMP,
    completed_at TEXT
);

CREATE TABLE IF NOT EXISTS task_logs (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    task_id INTEGER NOT NULL REFERENCES tasks(id) ON DELETE CASCADE,
    user_id INTEGER NOT NULL,
    action TEXT NOT NULL,                    -- created / completed / postponed
    note TEXT,
    created_at TEXT DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS personal_goals (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    user_id INTEGER NOT NULL REFERENCES lifestyle_profiles(id) ON DELETE CASCADE,
    title TEXT NOT NULL,
    target_value REAL NOT NULL,
    unit TEXT,
    start_value REAL NOT NULL DEFAULT 0,
    start_date TEXT NOT NULL,
    deadline TEXT NOT NULL,
    created_at TEXT DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS goal_progress (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    goal_id INTEGER NOT NULL REFERENCES personal_goals(id) ON DELETE CASCADE,
    log_date TEXT NOT NULL,
    value REAL NOT NULL,                     -- current total value on that date
    UNIQUE(goal_id, log_date)
);

CREATE TABLE IF NOT EXISTS lifestyle_predictions (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    user_id INTEGER NOT NULL REFERENCES lifestyle_profiles(id) ON DELETE CASCADE,
    kind TEXT NOT NULL,                      -- habit_adherence / productivity
    input_json TEXT,
    output_json TEXT,
    created_at TEXT DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS productivity_reports (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    user_id INTEGER NOT NULL REFERENCES lifestyle_profiles(id) ON DELETE CASCADE,
    week_start TEXT NOT NULL,
    report_json TEXT NOT NULL,
    created_at TEXT DEFAULT CURRENT_TIMESTAMP,
    UNIQUE(user_id, week_start)
);
"""


def get_conn():
    conn = sqlite3.connect(DB_PATH)
    conn.row_factory = sqlite3.Row
    conn.execute("PRAGMA foreign_keys = ON")
    return conn


def init_db():
    conn = get_conn()
    try:
        conn.executescript(SCHEMA)
        # older database files were made before login existed: add the two columns if missing
        cols = [r["name"] for r in conn.execute("PRAGMA table_info(lifestyle_profiles)").fetchall()]
        for col in ("username", "password_hash"):
            if col not in cols:
                conn.execute("ALTER TABLE lifestyle_profiles ADD COLUMN %s TEXT" % col)
        conn.execute("CREATE UNIQUE INDEX IF NOT EXISTS ux_profiles_username "
                     "ON lifestyle_profiles(username) WHERE username IS NOT NULL")
        conn.commit()
    finally:
        conn.close()


def q(sql, args=(), one=False):
    """Run a SELECT and return a list of dicts (or one dict / None)."""
    conn = get_conn()
    try:
        rows = [dict(r) for r in conn.execute(sql, args).fetchall()]
    finally:
        conn.close()
    if one:
        return rows[0] if rows else None
    return rows


def ex(sql, args=()):
    """Run an INSERT/UPDATE/DELETE and return the last row id."""
    conn = get_conn()
    try:
        cur = conn.execute(sql, args)
        conn.commit()
        return cur.lastrowid
    finally:
        conn.close()
