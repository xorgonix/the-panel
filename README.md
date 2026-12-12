# 🎭 The Panel

Submit a business idea. Five AI expert investors debate whether it works.

A small Express server that serves the static UI and proxies chat requests to
OpenRouter, so your API key stays on the server.

## Requirements

- Node.js 18 or newer (uses the built-in `fetch`)

## Run locally

```bash
npm install
cp .env.example .env   # then put your OpenRouter key in .env
npm run start:local    # loads .env (Node >= 20.6)
```

Or pass the key inline instead:

```bash
OPENROUTER_KEY=sk-or-... npm start
```

`npm start` is intentionally plain (no `.env`), because that's what Bonto runs;
there the key comes from the app's environment variables. `.env` is gitignored
and never deployed.

Then open http://localhost:3000

## Deploying to Bonto

GitHub is the source of truth. The Bonto app repo has its own, unrelated Git
history, so Bonto's "Git Pull" button cannot fast-forward it — deploy from a
checkout instead:

```bash
./scripts/deploy-bonto.sh
```

Requires the Bonto CLI (`npm install -g @sidequestvr/bonto`) and `bonto auth
login`. The script uploads tracked files, deletes files that no longer exist
locally, and restarts the app. `.git`, `node_modules`, dotfiles, and lockfiles
are never touched on the remote.

If you edit in Bonto's browser editor and want those changes locally, run:

```bash
./scripts/pull-bonto.sh          # update changed files
./scripts/pull-bonto.sh --prune  # also remove tracked files gone from the app
```

It only reads text files (`bonto files read` returns line-numbered content,
which the script strips); binaries are reported and skipped.

## Configuration

| Variable         | Purpose                                              |
| ---------------- | ---------------------------------------------------- |
| `PORT`           | HTTP port (default `3000`)                           |
| `OPENROUTER_KEY` | OpenRouter API key used by `/api/chat` (required)    |

## Endpoints

- `GET /` — the panel UI (`public/index.html`)
- `GET /health` — JSON health check with uptime
- `POST /api/chat` — proxies to OpenRouter's `/chat/completions`

`POST /api/chat` expects JSON with `model` and `messages`; optional
`temperature` (default `0.85`), `max_tokens` (default `3000`), and `stream`.

```bash
curl -s localhost:3000/api/chat \
  -H 'Content-Type: application/json' \
  -d '{"model":"anthropic/claude-sonnet-4","messages":[{"role":"user","content":"hi"}]}'
```
