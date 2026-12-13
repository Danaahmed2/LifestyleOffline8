"""Business logic: habits, weekly stats, analytics, goals, reports, dashboard."""
import json
from datetime import date, timedelta

import db
import ml

DAYS = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]

# The 5 habits defined in the notebook (section 4). key, name, metric, operator, threshold
AUTO_HABITS = [
    ("sleep", "Healthy sleep (7 h or more)", "sleep_hours", ">=", 7),
    ("early", "Early bedtime (before 12 AM)", "bedtime_num", "<=", 6),
    ("exercise", "Exercise (30 min or more)", "exercise_minutes", ">=", 30),
    ("steps", "Walking (7,500 steps or more)", "steps", ">=", 7500),
    ("caffeine", "Moderate caffeine (200 mg or less)", "caffeine_mg", "<=", 200),
]

# Findings from the whole Kaggle dataset (used until a user has >= 14 logged days).
GLOBAL_BY_DAY = [
    {"day": "Monday", "avg_productivity": 5.69, "high_share": 0.295, "avg_sleep": 7.16},
    {"day": "Tuesday", "avg_productivity": 5.98, "high_share": 0.392, "avg_sleep": 6.87},
    {"day": "Wednesday", "avg_productivity": 5.96, "high_share": 0.396, "avg_sleep": 6.77},
    {"day": "Thursday", "avg_productivity": 5.84, "high_share": 0.372, "avg_sleep": 6.74},
    {"day": "Friday", "avg_productivity": 5.70, "high_share": 0.332, "avg_sleep": 6.71},
    {"day": "Saturday", "avg_productivity": 5.72, "high_share": 0.299, "avg_sleep": 7.28},
    {"day": "Sunday", "avg_productivity": 5.81, "high_share": 0.308, "avg_sleep": 7.62},
]
GLOBAL_BY_HABITS = [
    {"habits_done": 0, "avg_productivity": 4.25, "days": 4656},
    {"habits_done": 1, "avg_productivity": 5.27, "days": 5449},
    {"habits_done": 2, "avg_productivity": 5.86, "days": 5957},
    {"habits_done": 3, "avg_productivity": 6.10, "days": 7539},
    {"habits_done": 4, "avg_productivity": 6.83, "days": 4183},
    {"habits_done": 5, "avg_productivity": 7.24, "days": 2428},
]


# ------------------------------------------------------------------ helpers
def parse_date(s):
    return date.fromisoformat(str(s)[:10])


def week_start(d):
    return d - timedelta(days=d.weekday())


def classify(rating):
    r = float(rating)
    return "Low" if r <= 4 else ("Moderate" if r <= 6 else "High")


def enrich(row):
    r = dict(row)
    r["bedtime_num"] = ml.bedtime_to_num(r.get("bedtime"))
    flags = {}
    for key, _name, metric, op, thr in AUTO_HABITS:
        v = r.get(metric)
        if v is None:
            flags[key] = 0
        else:
            flags[key] = int(v >= thr) if op == ">=" else int(v <= thr)
    r["flags"] = flags
    r["habits_done"] = sum(flags.values())
    r["habit_rate"] = r["habits_done"] / float(len(AUTO_HABITS))
    r["productivity_class"] = classify(r["productivity_rating"])
    return r


def daily_rows(user_id):
    rows = db.q(
        """SELECT s.log_date, s.bedtime, s.sleep_hours, m.screen_time_hours, m.steps,
                  m.exercise_minutes, m.caffeine_mg, m.mood_score, m.productivity_rating
           FROM sleep_logs s
           JOIN daily_metrics m ON m.user_id = s.user_id AND m.log_date = s.log_date
           WHERE s.user_id = ? ORDER BY s.log_date""",
        (user_id,),
    )
    return [enrich(r) for r in rows]


def ref_date_for(user_id):
    row = db.q("SELECT MAX(log_date) AS d FROM sleep_logs WHERE user_id = ?", (user_id,), one=True)
    if row and row["d"]:
        return parse_date(row["d"])
    return date.today()


def create_auto_habits(user_id):
    for key, name, _m, _o, _t in AUTO_HABITS:
        db.ex(
            "INSERT INTO habits (user_id, name, kind, auto_key) VALUES (?, ?, 'auto', ?)",
            (user_id, name, key),
        )


def sync_auto_habit_logs(user_id, row):
    """After a daily log is saved, write today's completion for each auto habit."""
    r = enrich(row)
    habits = db.q("SELECT id, auto_key FROM habits WHERE user_id = ? AND kind = 'auto'", (user_id,))
    for h in habits:
        done = r["flags"].get(h["auto_key"], 0)
        db.ex(
            """INSERT INTO habit_logs (habit_id, user_id, log_date, completed)
               VALUES (?, ?, ?, ?)
               ON CONFLICT(habit_id, log_date) DO UPDATE SET completed = excluded.completed""",
            (h["id"], user_id, r["log_date"], done),
        )


def streaks(completed_dates, ref):
    days = sorted(set(parse_date(d) for d in completed_dates))
    best = run = 0
    prev = None
    for d in days:
        run = run + 1 if prev and (d - prev).days == 1 else 1
        best = max(best, run)
        prev = d
    current = 0
    s = set(days)
    d = ref
    while d in s:
        current += 1
        d -= timedelta(days=1)
    return current, best


def habit_overview(user_id):
    ref = ref_date_for(user_id)
    habits = db.q("SELECT * FROM habits WHERE user_id = ? AND active = 1 ORDER BY id", (user_id,))
    out = []
    for h in habits:
        logs = db.q(
            "SELECT log_date, completed FROM habit_logs WHERE habit_id = ? ORDER BY log_date",
            (h["id"],),
        )
        done_dates = [l["log_date"] for l in logs if l["completed"]]
        cur, best = streaks(done_dates, ref)
        by_date = {l["log_date"]: l["completed"] for l in logs}
        window = [(ref - timedelta(days=i)).isoformat() for i in range(29, -1, -1)]
        logged = [d for d in window if d in by_date]
        rate = (sum(by_date[d] for d in logged) / len(logged)) if logged else None
        last7 = [by_date.get((ref - timedelta(days=i)).isoformat()) for i in range(6, -1, -1)]
        out.append({
            "id": h["id"], "name": h["name"], "kind": h["kind"], "auto_key": h["auto_key"],
            "current_streak": cur, "best_streak": best,
            "adherence_30d": None if rate is None else round(rate, 3),
            "total_completions": len(done_dates),
            "last7": last7,
        })
    return {"ref_date": ref.isoformat(), "habits": out}


# ------------------------------------------------------------------ weekly
def weekly_stats(rows):
    weeks = {}
    for r in rows:
        weeks.setdefault(week_start(parse_date(r["log_date"])), []).append(r)
    out = []
    for ws in sorted(weeks):
        rs = weeks[ws]
        n = len(rs)

        def avg(k):
            return sum(x[k] for x in rs) / n

        out.append({
            "week_start": ws.isoformat(), "days": n, "complete": n == 7,
            "habit_rate": avg("habit_rate"), "avg_sleep": avg("sleep_hours"),
            "avg_steps": avg("steps"), "avg_exercise": avg("exercise_minutes"),
            "avg_caffeine": avg("caffeine_mg"), "avg_mood": avg("mood_score"),
            "avg_productivity": avg("productivity_rating"),
        })
    return out


def predict_next_week(user_id, save=True):
    """Model 1: expected habit completion rate for the week after the last complete week."""
    ml._need("habit_adherence")
    weeks = [w for w in weekly_stats(daily_rows(user_id)) if w["complete"]]
    if not weeks:
        return {"available": False,
                "reason": "Log at least one full week (7 days, Monday to Sunday) first."}
    last = weeks[-1]
    rates = [w["habit_rate"] for w in weeks]
    feat = {
        "prev_week_rate": last["habit_rate"],
        "prev_avg_sleep": last["avg_sleep"],
        "prev_avg_steps": last["avg_steps"],
        "prev_avg_exercise": last["avg_exercise"],
        "prev_avg_caffeine": last["avg_caffeine"],
        "prev_avg_mood": last["avg_mood"],
        "prev_avg_productivity": last["avg_productivity"],
        "prev_rate_mean3": sum(rates[-3:]) / len(rates[-3:]),
        "prev_rate_mean_all": sum(rates) / len(rates),
    }
    pred = ml.predict_habit_adherence(feat)
    diff = pred - last["habit_rate"]
    result = {
        "available": True,
        "target_week_start": (parse_date(last["week_start"]) + timedelta(days=7)).isoformat(),
        "predicted_habit_rate": round(pred, 3),
        "last_week_rate": round(last["habit_rate"], 3),
        "trend": "up" if diff > 0.02 else ("down" if diff < -0.02 else "stable"),
        "weeks_used": len(weeks),
        "features": {k: round(v, 3) for k, v in feat.items()},
    }
    if save:
        db.ex(
            "INSERT INTO lifestyle_predictions (user_id, kind, input_json, output_json) VALUES (?, ?, ?, ?)",
            (user_id, "habit_adherence", json.dumps(result["features"]),
             json.dumps({k: v for k, v in result.items() if k != "features"})),
        )
    return result


def latest_features(user_id):
    rows = daily_rows(user_id)
    if not rows:
        return None
    r = rows[-1]
    return {
        "sleep_hours": r["sleep_hours"], "screen_time_hours": r["screen_time_hours"],
        "steps": r["steps"], "exercise_minutes": r["exercise_minutes"],
        "caffeine_mg": r["caffeine_mg"],
        "bedtime_num": r["bedtime_num"] if r["bedtime_num"] is not None else 6.0,
    }


def predict_productivity_for(user_id, features=None, save=True):
    source = "manual"
    if features is None:
        features = latest_features(user_id)
        source = "latest_log"
        if features is None:
            return {"available": False, "reason": "No daily log yet. Add a check-in first."}
    features = dict(features)
    if features.get("bedtime_num") is None and features.get("bedtime"):
        features["bedtime_num"] = ml.bedtime_to_num(features["bedtime"])
    pred = ml.predict_productivity(features)
    tips = [t for t in ml.what_if(features) if t["delta"] > 0.005][:3]
    result = {"available": True, "source": source, "label": pred["label"],
              "probabilities": {k: round(v, 3) for k, v in pred["probabilities"].items()},
              "features_used": {k: round(v, 2) for k, v in pred["features_used"].items()},
              "suggestions": tips}
    if save:
        db.ex(
            "INSERT INTO lifestyle_predictions (user_id, kind, input_json, output_json) VALUES (?, ?, ?, ?)",
            (user_id, "productivity", json.dumps(result["features_used"]),
             json.dumps({"label": result["label"], "probabilities": result["probabilities"]})),
        )
    return result


# ------------------------------------------------------------------ analytics
def analytics(user_id):
    rows = daily_rows(user_id)
    out = {"days_logged": len(rows)}
    if len(rows) < 14:
        out["source"] = "dataset"
        out["note"] = ("You have fewer than 14 logged days, so these are the findings "
                       "from the full dataset (30,212 days, 500 people).")
        out["by_day"] = GLOBAL_BY_DAY
        out["by_habits_done"] = GLOBAL_BY_HABITS
    else:
        out["source"] = "user"
        out["note"] = "Based on your own logged days."
        by_day = []
        for i, name in enumerate(DAYS):
            rs = [r for r in rows if parse_date(r["log_date"]).weekday() == i]
            if rs:
                by_day.append({
                    "day": name,
                    "avg_productivity": round(sum(r["productivity_rating"] for r in rs) / len(rs), 2),
                    "high_share": round(sum(1 for r in rs if r["productivity_class"] == "High") / len(rs), 3),
                    "avg_sleep": round(sum(r["sleep_hours"] for r in rs) / len(rs), 2),
                })
        out["by_day"] = by_day
        by_h = []
        for k in range(6):
            rs = [r for r in rows if r["habits_done"] == k]
            if rs:
                by_h.append({"habits_done": k,
                             "avg_productivity": round(sum(r["productivity_rating"] for r in rs) / len(rs), 2),
                             "days": len(rs)})
        out["by_habits_done"] = by_h
    if out["by_day"]:
        best = max(out["by_day"], key=lambda d: d["avg_productivity"])
        worst = min(out["by_day"], key=lambda d: d["avg_productivity"])
        out["best_day"] = best["day"]
        out["weakest_day"] = worst["day"]
    out["class_counts"] = {c: sum(1 for r in rows if r["productivity_class"] == c)
                           for c in ("Low", "Moderate", "High")}
    return out


# ------------------------------------------------------------------ goals
def goal_projection(goal):
    prog = db.q("SELECT log_date, value FROM goal_progress WHERE goal_id = ? ORDER BY log_date", (goal["id"],))
    start_v, target = float(goal["start_value"]), float(goal["target_value"])
    start_d, deadline = parse_date(goal["start_date"]), parse_date(goal["deadline"])
    direction = 1 if target >= start_v else -1
    current = float(prog[-1]["value"]) if prog else start_v
    last_d = parse_date(prog[-1]["log_date"]) if prog else start_d
    span = target - start_v
    pct = 0.0 if span == 0 else max(0.0, min(1.0, (current - start_v) / span))
    elapsed = max(1, (last_d - start_d).days)
    rate = (current - start_v) / elapsed if prog else 0.0
    days_left = (deadline - last_d).days
    projected = current + rate * max(0, days_left)
    achieved = (current - target) * direction >= 0
    if achieved:
        status = "achieved"
    elif days_left < 0:
        status = "missed"
    elif (projected - target) * direction >= 0:
        status = "on_track"
    else:
        status = "at_risk"
    need = None
    if not achieved and days_left > 0:
        need = (target - current) / days_left
    msg = {
        "achieved": "Goal reached. Well done!",
        "missed": "The deadline has passed before the target was reached.",
        "on_track": "At your current pace you will reach the target before the deadline.",
        "at_risk": "At your current pace you will fall short. Raise your daily pace or extend the deadline.",
    }[status]
    return {
        "id": goal["id"], "title": goal["title"], "unit": goal["unit"],
        "start_value": start_v, "target_value": target, "current_value": current,
        "progress_pct": round(pct, 3), "start_date": goal["start_date"], "deadline": goal["deadline"],
        "days_left": days_left, "pace_per_day": round(rate, 3),
        "projected_at_deadline": round(projected, 2),
        "needed_per_day": None if need is None else round(need, 3),
        "status": status, "message": msg,
        "history": [{"date": p["log_date"], "value": p["value"]} for p in prog],
    }


def goals_overview(user_id):
    goals = db.q("SELECT * FROM personal_goals WHERE user_id = ? ORDER BY id", (user_id,))
    return [goal_projection(g) for g in goals]


# ------------------------------------------------------------------ tasks
def tasks_overview(user_id, status=None):
    ref = ref_date_for(user_id)
    sql = "SELECT * FROM tasks WHERE user_id = ?"
    args = [user_id]
    if status:
        sql += " AND status = ?"
        args.append(status)
    sql += " ORDER BY status DESC, due_date IS NULL, due_date, id"
    tasks = db.q(sql, tuple(args))
    for t in tasks:
        t["overdue"] = bool(t["status"] == "pending" and t["due_date"] and parse_date(t["due_date"]) < ref)
        t["postponed_times"] = db.q(
            "SELECT COUNT(*) AS n FROM task_logs WHERE task_id = ? AND action = 'postponed'",
            (t["id"],), one=True)["n"]
    return {"ref_date": ref.isoformat(), "tasks": tasks}


# ------------------------------------------------------------------ report
def build_weekly_report(user_id, week_start_str=None, save=True):
    rows = daily_rows(user_id)
    if not rows:
        return {"available": False, "reason": "No daily logs yet."}
    weeks = weekly_stats(rows)
    if week_start_str:
        ws = week_start(parse_date(week_start_str))
    else:
        complete = [w for w in weeks if w["complete"]]
        ws = parse_date((complete or weeks)[-1]["week_start"])
    wk = next((w for w in weeks if w["week_start"] == ws.isoformat()), None)
    if wk is None:
        return {"available": False, "reason": "No logs in that week."}
    rs = [r for r in rows if week_start(parse_date(r["log_date"])) == ws]
    prev = next((w for w in weeks if w["week_start"] == (ws - timedelta(days=7)).isoformat()), None)

    per_habit = []
    for key, name, *_ in AUTO_HABITS:
        per_habit.append({"habit": name, "rate": round(sum(r["flags"][key] for r in rs) / len(rs), 3)})
    best_day = max(rs, key=lambda r: r["productivity_rating"])
    worst_day = min(rs, key=lambda r: r["productivity_rating"])

    we = ws + timedelta(days=6)
    done_n = db.q(
        "SELECT COUNT(*) AS n FROM tasks WHERE user_id = ? AND status = 'done' AND substr(completed_at,1,10) BETWEEN ? AND ?",
        (user_id, ws.isoformat(), we.isoformat()), one=True)["n"]
    late_n = db.q(
        "SELECT COUNT(*) AS n FROM tasks WHERE user_id = ? AND status = 'pending' AND due_date BETWEEN ? AND ?",
        (user_id, ws.isoformat(), we.isoformat()), one=True)["n"]
    post_n = db.q(
        """SELECT COUNT(*) AS n FROM task_logs WHERE user_id = ? AND action = 'postponed'
           AND substr(created_at,1,10) BETWEEN ? AND ?""",
        (user_id, ws.isoformat(), we.isoformat()), one=True)["n"]

    report = {
        "available": True,
        "week_start": ws.isoformat(), "week_end": we.isoformat(),
        "days_logged": wk["days"], "complete_week": wk["complete"],
        "avg_sleep_hours": round(wk["avg_sleep"], 2),
        "avg_steps": round(wk["avg_steps"]),
        "avg_exercise_minutes": round(wk["avg_exercise"], 1),
        "avg_caffeine_mg": round(wk["avg_caffeine"]),
        "avg_mood": round(wk["avg_mood"], 2),
        "avg_productivity": round(wk["avg_productivity"], 2),
        "productivity_class": classify(wk["avg_productivity"]),
        "habit_completion_rate": round(wk["habit_rate"], 3),
        "habit_completion_prev_week": None if prev is None else round(prev["habit_rate"], 3),
        "per_habit": per_habit,
        "best_day": {"date": best_day["log_date"], "rating": best_day["productivity_rating"]},
        "weakest_day": {"date": worst_day["log_date"], "rating": worst_day["productivity_rating"]},
        "tasks": {"completed": done_n, "still_pending_due_this_week": late_n, "postponed": post_n},
        "goals": [{"title": g["title"], "progress_pct": g["progress_pct"], "status": g["status"]}
                  for g in goals_overview(user_id)],
        "next_week_prediction": None,
        "suggestions": [],
    }

    weakest = min(per_habit, key=lambda h: h["rate"])
    report["suggestions"].append(
        "Your weakest habit this week was '%s' (%d%% of days). Start by improving that one."
        % (weakest["habit"], round(weakest["rate"] * 100)))
    if prev is not None:
        d = wk["habit_rate"] - prev["habit_rate"]
        if d < -0.05:
            report["suggestions"].append("Habit completion dropped compared with last week. Pick one habit to protect.")
        elif d > 0.05:
            report["suggestions"].append("Habit completion improved compared with last week. Keep the momentum.")

    try:
        nxt = predict_next_week(user_id, save=False)
        if nxt.get("available") and parse_date(nxt["target_week_start"]) == ws + timedelta(days=7):
            report["next_week_prediction"] = {k: nxt[k] for k in
                                              ("target_week_start", "predicted_habit_rate", "trend")}
    except ml.ModelUnavailable:
        pass
    try:
        feats = latest_features(user_id)
        tips = [t for t in ml.what_if(feats) if t["delta"] > 0.005][:2]
        for t in tips:
            report["suggestions"].append(
                "Model insight: '%s' raises your chance of a High-productivity day by about %d points."
                % (t["change"], round(t["delta"] * 100)))
    except ml.ModelUnavailable:
        pass

    if save:
        db.ex(
            """INSERT INTO productivity_reports (user_id, week_start, report_json) VALUES (?, ?, ?)
               ON CONFLICT(user_id, week_start) DO UPDATE SET report_json = excluded.report_json,
               created_at = CURRENT_TIMESTAMP""",
            (user_id, ws.isoformat(), json.dumps(report)),
        )
    return report


# ------------------------------------------------------------------ dashboard
def dashboard(user_id):
    rows = daily_rows(user_id)
    ref = ref_date_for(user_id)
    habits = habit_overview(user_id)["habits"]
    tasks = tasks_overview(user_id)["tasks"]
    pending = [t for t in tasks if t["status"] == "pending"]
    last = rows[-1] if rows else None
    last14 = rows[-14:]
    weeks = weekly_stats(rows)
    latest_pred = db.q(
        "SELECT kind, output_json, created_at FROM lifestyle_predictions WHERE user_id = ? ORDER BY id DESC LIMIT 6",
        (user_id,))
    preds = {}
    for p in latest_pred:
        if p["kind"] not in preds:
            preds[p["kind"]] = {"output": json.loads(p["output_json"]), "created_at": p["created_at"]}
    return {
        "ref_date": ref.isoformat(),
        "days_logged": len(rows),
        "today": None if last is None else {
            "date": last["log_date"], "sleep_hours": last["sleep_hours"], "steps": last["steps"],
            "exercise_minutes": last["exercise_minutes"], "mood_score": last["mood_score"],
            "productivity_rating": last["productivity_rating"],
            "productivity_class": last["productivity_class"],
            "habits_done": last["habits_done"], "habits_total": len(AUTO_HABITS),
        },
        "series": [{"date": r["log_date"], "sleep_hours": r["sleep_hours"], "mood_score": r["mood_score"],
                    "productivity_rating": r["productivity_rating"], "habit_rate": r["habit_rate"]}
                   for r in last14],
        "habits": habits,
        "tasks": {"pending": len(pending), "overdue": sum(1 for t in pending if t["overdue"]),
                  "next": pending[:4]},
        "goals": goals_overview(user_id)[:4],
        "weekly": weeks[-6:],
        "latest_predictions": preds,
    }
