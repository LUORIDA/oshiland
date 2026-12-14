#!/usr/bin/env python3
"""
《欧世兰德传奇》阿里云服务端账号管理工具 (/opt/xianxia-server/manage_accounts.py)
用法:
  python3 manage_accounts.py add <username> <password> <display_name> [character_id] [orb_color] [role]
  python3 manage_accounts.py set-char <username> <character_id> [orb_color]
  python3 manage_accounts.py set-pass <username> <new_password>
  python3 manage_accounts.py list
"""
import hashlib
import json
import os
import secrets
import sys
from datetime import datetime

ACCOUNTS_DIR = os.environ.get("OSHILAND_ACCOUNTS_DIR", "/opt/xianxia-server/data/accounts")


def clean_user(raw: str) -> str:
    s = raw.strip().lower()[:28]
    return "".join(c for c in s if c.isalnum() or c in "_-")


def hash_password(password: str, salt: str | None = None):
    if not salt:
        salt = secrets.token_hex(8)
    digest = hashlib.sha256(f"{salt}:{password}".encode("utf-8")).hexdigest().lower()
    return salt, digest


def acct_path(username: str) -> str:
    return os.path.join(ACCOUNTS_DIR, f"{username}.json")


def atomic_save(path: str, data: dict) -> None:
    os.makedirs(os.path.dirname(path), exist_ok=True)
    tmp = path + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(data, f, ensure_ascii=False, indent=2)
    os.replace(tmp, path)


def load_acct(username: str) -> dict | None:
    p = acct_path(username)
    if not os.path.exists(p):
        return None
    with open(p, "r", encoding="utf-8") as f:
        return json.load(f)


def cmd_add(args):
    if len(args) < 3:
        print("Usage: add <username> <password> <display_name> [character_id=spirit_orb] [orb_color=#66e6ff] [role=player]")
        sys.exit(1)
    u = clean_user(args[0])
    pw = args[1]
    display_name = args[2].strip()
    char_id = args[3].strip() if len(args) >= 4 else "spirit_orb"
    orb_color = args[4].strip() if len(args) >= 5 else "#66e6ff"
    role = args[5].strip() if len(args) >= 6 else "player"
    if not u:
        print("Invalid username")
        sys.exit(1)

    now = datetime.now().strftime("%Y-%m-%d %H:%M:%S")
    existing = load_acct(u) or {}
    salt, pw_hash = hash_password(pw)
    record = {
        "username": u,
        "password_salt": salt,
        "password_hash": pw_hash,
        "session_token": existing.get("session_token", ""),
        "display_name": display_name,
        "role": role,
        "character_id": char_id,
        "orb_color": orb_color,
        "pos": existing.get("pos", [4.2, 0.02, 0.2]),
        "yaw": existing.get("yaw", 2.3038),
        "flying": existing.get("flying", False),
        "realm": existing.get("realm", "炼气一层"),
        "xp": existing.get("xp", 0),
        "spirit_stones": existing.get("spirit_stones", 0),
        "play_seconds": existing.get("play_seconds", 0),
        "first_seen": existing.get("first_seen", now),
        "last_seen": existing.get("last_seen", now),
    }
    atomic_save(acct_path(u), record)
    print(f"OK account={u} name={display_name} char={char_id} orb={orb_color} role={role}")


def cmd_set_char(args):
    if len(args) < 2:
        print("Usage: set-char <username> <character_id> [orb_color]")
        sys.exit(1)
    u = clean_user(args[0])
    rec = load_acct(u)
    if not rec:
        print(f"Account not found: {u}")
        sys.exit(1)
    rec["character_id"] = args[1].strip()
    if len(args) >= 3:
        rec["orb_color"] = args[2].strip()
    atomic_save(acct_path(u), rec)
    print(f"OK updated char for {u} -> {rec['character_id']} ({rec['orb_color']})")


def cmd_set_pass(args):
    if len(args) < 2:
        print("Usage: set-pass <username> <new_password>")
        sys.exit(1)
    u = clean_user(args[0])
    rec = load_acct(u)
    if not rec:
        print(f"Account not found: {u}")
        sys.exit(1)
    salt, pw_hash = hash_password(args[1])
    rec["password_salt"] = salt
    rec["password_hash"] = pw_hash
    rec["session_token"] = ""
    atomic_save(acct_path(u), rec)
    print(f"OK reset password for {u} (old session invalidated)")


def cmd_list():
    os.makedirs(ACCOUNTS_DIR, exist_ok=True)
    files = sorted(f for f in os.listdir(ACCOUNTS_DIR) if f.endswith(".json"))
    if not files:
        print("(no accounts)")
        return
    for fn in files:
        with open(os.path.join(ACCOUNTS_DIR, fn), "r", encoding="utf-8") as f:
            d = json.load(f)
        print(f"- {d.get('username'):12s} | 道号={d.get('display_name'):8s} | 形象={d.get('character_id'):12s} | 光色={d.get('orb_color'):8s} | 角色={d.get('role')} | pos={d.get('pos')}")


if __name__ == "__main__":
    if len(sys.argv) < 2:
        print(__doc__)
        sys.exit(1)
    cmd = sys.argv[1].lower()
    if cmd == "add":
        cmd_add(sys.argv[2:])
    elif cmd == "set-char":
        cmd_set_char(sys.argv[2:])
    elif cmd == "set-pass":
        cmd_set_pass(sys.argv[2:])
    elif cmd == "list":
        cmd_list()
    else:
        print(f"Unknown command: {cmd}")
        sys.exit(1)
