#!/usr/bin/env bash
#
# Deploy this directory to the Bonto app.
#
# Usage:   ./scripts/deploy-bonto.sh
# Env:     BONTO_APP   app subdomain (default: the-panel)
#
# Uses the Bonto CLI, so you must be logged in: `bonto auth login`.
# Syncs tracked files, prunes files that no longer exist locally,
# and restarts the app. GitHub stays the source of truth; Bonto's
# own Git "Pull" is not used (the app repo has an unrelated history).

set -euo pipefail

APP="${BONTO_APP:-the-panel}"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

if ! bonto auth status >/dev/null 2>&1; then
  echo "Not authenticated to Bonto. Run: bonto auth login" >&2
  exit 1
fi

# Never touch these on the remote, whatever happens.
is_protected() {
  case "$1" in
    .git|.git/*|node_modules|node_modules/*|.bonto|.bonto/*) return 0 ;;
  esac
  return 1
}

# Dev-only files that shouldn't ship to the app.
is_excluded() {
  case "$1" in
    .gitignore|scripts/deploy-bonto.sh) return 0 ;;
  esac
  return 1
}

mapfile -t FILES < <(git ls-files | grep -vE '^(\.gitignore|scripts/deploy-bonto\.sh)$' || true)

if [ "${#FILES[@]}" -eq 0 ]; then
  echo "No tracked files to deploy." >&2
  exit 1
fi

echo "==> App: $APP"

echo "==> Creating directories"
dirs=()
for f in "${FILES[@]}"; do
  d="$(dirname "$f")"
  [ "$d" = "." ] && continue
  dirs+=("$d")
done
if [ "${#dirs[@]}" -gt 0 ]; then
  for d in $(printf '%s\n' "${dirs[@]}" | sort -u); do
    bonto files mkdir "$APP" "$d" >/dev/null 2>&1 || true
  done
fi

echo "==> Uploading ${#FILES[@]} file(s)"
for f in "${FILES[@]}"; do
  bonto files upload "$APP" "$f" "$f" >/dev/null
  echo "    $f"
done

echo "==> Pruning files that are not in this repo"
declare -A keep=()
for f in "${FILES[@]}"; do
  keep["$f"]=1
  d="$f"
  while [[ "$d" == */* ]]; do
    d="${d%/*}"
    keep["$d"]=1
  done
done

prune_dir() {
  local dir="$1" json type name path
  json="$(bonto files list "$APP" "$dir" --json 2>/dev/null)" || return 0
  while IFS=$'\t' read -r type name; do
    [ -z "${name:-}" ] && continue
    [[ "$name" == .* ]] && continue          # never touch dotfiles/dirs (.git, ...)
    path="${dir:+$dir/}$name"
    is_protected "$path" && continue
    if [ -z "${keep[$path]:-}" ]; then
      echo "    delete $path"
      bonto files delete "$APP" "$path" --json >/dev/null 2>&1 || true
    elif [ "$type" = "directory" ]; then
      prune_dir "$path"
    fi
  done < <(printf '%s' "$json" | python3 -c '
import json, sys
data = json.load(sys.stdin)
for f in data.get("files", []):
    print(f.get("type", "") + "\t" + f.get("name", ""))
')
}

prune_dir ""

echo "==> Restarting app"
bonto restart "$APP" >/dev/null

echo "==> Done. https://$APP.bonto.page"
