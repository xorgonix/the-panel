#!/usr/bin/env bash
#
# Pull the Bonto app's files down into this directory.
#
# Usage:   ./scripts/pull-bonto.sh [--prune]
# Env:     BONTO_APP   app subdomain (default: the-panel)
#
# The inverse of deploy-bonto.sh: brings browser-editor changes back into
# this checkout. Use --prune to also delete tracked files that no longer
# exist on the app. .git, node_modules, dotfiles, and the scripts in
# scripts/ are never touched locally.

set -euo pipefail

APP="${BONTO_APP:-the-panel}"
export BONTO_APP="$APP"
cd "$(dirname "${BASH_SOURCE[0]}")/.."

if ! bonto auth status >/dev/null 2>&1; then
  echo "Not authenticated to Bonto. Run: bonto auth login" >&2
  exit 1
fi

python3 - "$@" <<'PY'
import json
import os
import re
import subprocess
import sys

APP = os.environ.get("BONTO_APP", "the-panel")
ROOT = os.getcwd()  # the shell wrapper cd's into the repo root
PRUNE = "--prune" in sys.argv[1:]

SKIP_DIRS = {".git", "node_modules", ".bonto"}
# Local-only files, plus lockfiles the app regenerates on install.
EXCLUDE = {
    ".gitignore",
    "scripts/deploy-bonto.sh",
    "scripts/pull-bonto.sh",
    "yarn.lock",
    "package-lock.json",
    "npm-shrinkwrap.json",
}
SKIP_FILES = {"yarn.lock", "package-lock.json", "npm-shrinkwrap.json"}
PREFIX_RE = re.compile(r"^ *\d+\t")


def bonto(*args):
    r = subprocess.run(["bonto", *args], capture_output=True, text=True)
    if r.returncode != 0:
        sys.stderr.write(r.stderr or r.stdout or "")
        raise SystemExit("bonto %s failed" % " ".join(args))
    return r.stdout


def walk(prefix=""):
    raw = bonto("files", "list", APP, *( [prefix] if prefix else [] ), "--json")
    for entry in json.loads(raw).get("files", []):
        name = entry.get("name", "")
        if not name or name.startswith(".") or name in SKIP_DIRS:
            continue
        path = f"{prefix}/{name}" if prefix else name
        if entry.get("type") == "directory":
            yield from walk(path)
        elif name not in SKIP_FILES:
            yield path


def fetch(path):
    """Return file bytes, or None if the file looks binary/unsupported."""
    content = json.loads(bonto("files", "read", APP, path, "--json"))["content"]
    if "\x00" in content:
        return None
    body = "\n".join(PREFIX_RE.sub("", line, count=1) for line in content.split("\n"))
    return body.encode()


remote = sorted(walk())
changed, same, skipped = [], [], []

for path in remote:
    data = fetch(path)
    if data is None:
        skipped.append(path)
        continue
    dest = os.path.join(ROOT, path)
    try:
        current = open(dest, "rb").read()
    except FileNotFoundError:
        current = None
    if current == data:
        same.append(path)
        continue
    os.makedirs(os.path.dirname(dest) or ROOT, exist_ok=True)
    with open(dest, "wb") as fh:
        fh.write(data)
    changed.append(("new" if current is None else "updated", path))

pruned = []
if PRUNE:
    tracked = subprocess.run(
        ["git", "-C", ROOT, "ls-files"], capture_output=True, text=True, check=True
    ).stdout.split()
    remote_set = set(remote)
    for path in tracked:
        if path in remote_set or path in EXCLUDE:
            continue
        local = os.path.join(ROOT, path)
        if os.path.isfile(local):
            os.remove(local)
            pruned.append(path)
            parent = os.path.dirname(local)
            while parent and parent != ROOT:
                try:
                    os.rmdir(parent)
                except OSError:
                    break
                parent = os.path.dirname(parent)

print(f"==> App: {APP}")
for state, path in changed:
    print(f"    {state:8} {path}")
print(f"==> {len(changed)} changed, {len(same)} unchanged")
if pruned:
    print("==> Pruned (not on app):")
    for path in pruned:
        print(f"    deleted  {path}")
if skipped:
    print("==> Skipped (binary/unsupported), handle manually:")
    for path in skipped:
        print(f"    {path}")
if not changed and not pruned:
    print("==> Already up to date.")
PY
