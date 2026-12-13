"""Give an existing profile a username and password (or change them).

Usage:   python set_password.py <profile_id> <username> <password>
Example: python set_password.py 1 dana mypassword

Use it for profiles that were created before login existed. Profile ids: run  python set_password.py list
"""
import re
import sys

from werkzeug.security import generate_password_hash

import db

db.init_db()
if len(sys.argv) == 2 and sys.argv[1] == "list":
    for r in db.q("SELECT id, name, username FROM lifestyle_profiles ORDER BY id"):
        print(r["id"], "|", r["name"], "|", r["username"] or "(no login yet)")
    sys.exit(0)
if len(sys.argv) != 4:
    sys.exit(__doc__)
pid, username, password = int(sys.argv[1]), sys.argv[2].strip().lower(), sys.argv[3]
if not re.fullmatch(r"[a-z0-9_.-]{3,30}", username):
    sys.exit("Username: 3 to 30 characters, only letters, numbers, _ . -")
if len(password) < 6:
    sys.exit("Password must be at least 6 characters.")
if not db.q("SELECT id FROM lifestyle_profiles WHERE id = ?", (pid,), one=True):
    sys.exit("No profile with id %d. Run: python set_password.py list" % pid)
if db.q("SELECT id FROM lifestyle_profiles WHERE username = ? AND id != ?", (username, pid), one=True):
    sys.exit("That username is already used by another profile.")
db.ex("UPDATE lifestyle_profiles SET username = ?, password_hash = ? WHERE id = ?",
      (username, generate_password_hash(password, method="pbkdf2:sha256"), pid))
print("Done. Profile %d can now log in as %s" % (pid, username))
