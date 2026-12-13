"""Loads the two trained models and wraps their prediction logic.

Expected files inside the `models/` folder (created in the Colab notebook):
    habit_adherence_model.pkl      Model 1 (Linear Regression)
    habit_adherence_features.pkl   list of the 9 feature names, in order
    productivity_model.pkl         Model 2 (XGBoost classifier)
    productivity_meta.pkl          {"features": [...], "classes": {0:"Low",1:"Moderate",2:"High"}}
"""
import os

import joblib
import numpy as np
import pandas as pd

BASE_DIR = os.path.dirname(os.path.abspath(__file__))
MODELS_DIR = os.environ.get("LH_MODELS", os.path.join(BASE_DIR, "models"))

FILES = {
    "habit_model": "habit_adherence_model.pkl",
    "habit_features": "habit_adherence_features.pkl",
    "prod_model": "productivity_model.pkl",
    "prod_meta": "productivity_meta.pkl",
}

# Same clipping bounds the models were trained with (1% / 99% quantiles).
CLIP = {
    "steps": (1534.11, 20223.79),
    "exercise_minutes": (0.0, 90.0),
    "caffeine_mg": (5.0, 800.0),
    "screen_time_hours": (2.0, 13.5),
}

_loaded = {}
_errors = {}


class ModelUnavailable(Exception):
    pass


def load_models():
    _loaded.clear()
    _errors.clear()
    for key, fname in FILES.items():
        path = os.path.join(MODELS_DIR, fname)
        try:
            _loaded[key] = joblib.load(path)
        except Exception as e:  # missing file, missing xgboost, version mismatch...
            _errors[key] = "%s: %s: %s" % (fname, type(e).__name__, e)


def status():
    def part(keys):
        return {
            "ready": all(k in _loaded for k in keys),
            "errors": [_errors[k] for k in keys if k in _errors],
        }

    return {
        "habit_adherence": part(["habit_model", "habit_features"]),
        "productivity": part(["prod_model", "prod_meta"]),
        "models_dir": MODELS_DIR,
    }


def bedtime_to_num(t):
    """'02:10' -> 8.17 (hours after 6 PM). Same formula as the notebook."""
    if t is None or t == "" or (isinstance(t, float) and np.isnan(t)):
        return None
    h, m = [int(x) for x in str(t).split(":")[:2]]
    return ((h + m / 60.0) - 18) % 24


def _need(part):
    st = status()[part]
    if not st["ready"]:
        raise ModelUnavailable(
            "Model not loaded. Put the .pkl files in the models/ folder and restart. %s"
            % "; ".join(st["errors"])
        )


def clip_inputs(feat):
    f = dict(feat)
    for k, (lo, hi) in CLIP.items():
        if f.get(k) is not None:
            f[k] = float(min(max(float(f[k]), lo), hi))
    return f


# ---------------------------------------------------------------- Model 2
def _prod_proba(f):
    meta = _loaded["prod_meta"]
    model = _loaded["prod_model"]
    features = meta["features"]
    X = pd.DataFrame([[float(f[c]) for c in features]], columns=features)
    proba = model.predict_proba(X)[0]
    names = meta["classes"]
    return {names[int(c)]: float(p) for c, p in zip(model.classes_, proba)}


def predict_productivity(feat):
    _need("productivity")
    f = clip_inputs(feat)
    probs = _prod_proba(f)
    label = max(probs, key=probs.get)
    used = {c: f[c] for c in _loaded["prod_meta"]["features"]}   # only the numeric model inputs
    return {"label": label, "probabilities": probs, "features_used": used}


SCENARIOS = [
    ("Sleep 1 more hour", "sleep_hours", 1.0),
    ("Exercise 20 more minutes", "exercise_minutes", 20.0),
    ("Walk 2,000 more steps", "steps", 2000.0),
    ("Cut caffeine by 100 mg", "caffeine_mg", -100.0),
    ("Spend 1 hour less on screens", "screen_time_hours", -1.0),
    ("Go to bed 1 hour earlier", "bedtime_num", -1.0),
]


def what_if(feat):
    """For each small change, how much does the chance of a High day move?"""
    _need("productivity")
    base_f = clip_inputs(feat)
    base_high = _prod_proba(base_f)["High"]
    out = []
    for text, key, delta in SCENARIOS:
        f = dict(base_f)
        f[key] = f[key] + delta
        if key == "sleep_hours":
            f[key] = min(f[key], 12.0)
        f = clip_inputs(f)
        new_high = _prod_proba(f)["High"]
        out.append({
            "change": text,
            "high_before": round(base_high, 3),
            "high_after": round(new_high, 3),
            "delta": round(new_high - base_high, 3),
        })
    out.sort(key=lambda x: x["delta"], reverse=True)
    return out


# ---------------------------------------------------------------- Model 1
def habit_feature_names():
    _need("habit_adherence")
    return list(_loaded["habit_features"])


def predict_habit_adherence(feat):
    _need("habit_adherence")
    features = _loaded["habit_features"]
    X = pd.DataFrame([[float(feat[c]) for c in features]], columns=features)
    return float(np.clip(_loaded["habit_model"].predict(X)[0], 0.0, 1.0))
