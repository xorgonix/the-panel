# 🎭 The Panel

Submit a business idea. Five AI expert investors debate whether it works.

This is **v2**: a small Express server that serves the static UI and proxies
chat requests to OpenRouter, so your API key stays on the server. The original
single-file version lives on the `v1` branch.

## Requirements

- Node.js 18 or newer (uses the built-in `fetch`)

## Run locally

```bash
npm install
OPENROUTER_KEY=sk-or-... npm start
```

Then open http://localhost:3000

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

## History

- `main` — this Express version
- `v1` — earlier single-file build (served as a static page)
