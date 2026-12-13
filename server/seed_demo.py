"""Loads demo users into the database from the Kaggle CSV (real rows, first N users).
Usage: python seed_demo.py path/to/everyday_life_dataset.csv [number_of_users]
"""
import sys
import pandas as pd
import re
from werkzeug.security import generate_password_hash
import db, logic

DEMO_PASSWORD = "demo1234"   # demo accounts only: log in as demo_u0001 / demo1234

csv = sys.argv[1]
n_users = int(sys.argv[2]) if len(sys.argv) > 2 else 2
db.init_db()
df = pd.read_csv(csv)
ids = list(df["user_id"].drop_duplicates())[:n_users]
for src_id in ids:
    u = df[df.user_id == src_id].sort_values("date")
    first = u.iloc[0]
    username = "demo_" + re.sub(r"[^a-z0-9]", "", str(src_id).lower())
    uid = db.ex("""INSERT INTO lifestyle_profiles (name, age, gender, occupation, chronotype, username, password_hash)
                   VALUES (?, ?, ?, ?, ?, ?, ?)""",
                ("Demo %s" % src_id, int(first.age), first.gender, first.occupation, first.chronotype,
                 username, generate_password_hash(DEMO_PASSWORD, method="pbkdf2:sha256")))
    logic.create_auto_habits(uid)
    for _, r in u.iterrows():
        # the dataset has some blanks; the app needs complete rows, so fill them with simple typical values
        row = {
            "log_date": r["date"], "bedtime": r["bedtime"] if isinstance(r["bedtime"], str) else "00:30",
            "sleep_hours": float(r["sleep_hours"]),
            "screen_time_hours": float(r["screen_time_hours"]) if pd.notna(r["screen_time_hours"]) else 7.5,
            "steps": int(r["steps"]) if pd.notna(r["steps"]) else 5500,
            "exercise_minutes": int(r["exercise_minutes"]) if pd.notna(r["exercise_minutes"]) else 10,
            "caffeine_mg": int(r["caffeine_mg"]) if pd.notna(r["caffeine_mg"]) else 150,
            "mood_score": float(r["mood_score"]) if pd.notna(r["mood_score"]) else 6.0,
            "productivity_rating": int(r["productivity_rating"]),
        }
        db.ex("INSERT OR REPLACE INTO sleep_logs (user_id, log_date, bedtime, sleep_hours) VALUES (?, ?, ?, ?)",
              (uid, row["log_date"], row["bedtime"], row["sleep_hours"]))
        db.ex("""INSERT OR REPLACE INTO daily_metrics (user_id, log_date, screen_time_hours, steps, exercise_minutes,
                 caffeine_mg, mood_score, productivity_rating) VALUES (?, ?, ?, ?, ?, ?, ?, ?)""",
              (uid, row["log_date"], row["screen_time_hours"], row["steps"], row["exercise_minutes"],
               row["caffeine_mg"], row["mood_score"], row["productivity_rating"]))
        logic.sync_auto_habit_logs(uid, row)
    # a couple of example tasks and a goal so every screen has something to show
    last = u.iloc[-1]["date"]
    t1 = db.ex("INSERT INTO tasks (user_id, title, due_date, priority) VALUES (?, ?, ?, 'high')", (uid, "Finish project report", last))
    db.ex("INSERT INTO task_logs (task_id, user_id, action) VALUES (?, ?, 'created')", (t1, uid))
    t2 = db.ex("INSERT INTO tasks (user_id, title, due_date, priority) VALUES (?, ?, ?, 'medium')", (uid, "Book dentist appointment", None))
    db.ex("INSERT INTO task_logs (task_id, user_id, action) VALUES (?, ?, 'created')", (t2, uid))
    from datetime import date, timedelta
    ld = date.fromisoformat(last)
    g = db.ex("""INSERT INTO personal_goals (user_id, title, target_value, unit, start_value, start_date, deadline)
              VALUES (?, 'Run 100 km', 100, 'km', 0, ?, ?)""", (uid, (ld - timedelta(days=20)).isoformat(), (ld + timedelta(days=20)).isoformat()))
    for i, v in enumerate([5, 12, 20, 31, 38]):
        db.ex("INSERT INTO goal_progress (goal_id, log_date, value) VALUES (?, ?, ?)", (g, (ld - timedelta(days=20 - i * 5)).isoformat(), v))
    print("seeded", src_id, "->", uid, "with", len(u), "days. Login:", username, "/", DEMO_PASSWORD)
