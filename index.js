const express = require('express');
const path = require('path');

const app = express();
const PORT = process.env.PORT || 3000;
const startedAt = new Date().toISOString();

app.use(express.json({ limit: '1mb' }));
app.use(express.static(path.join(__dirname, 'public')));

app.use(function (req, res, next) {
  console.log(`[${new Date().toISOString()}] ${req.method} ${req.url}`);
  next();
});

app.get('/health', function (req, res) {
  res.json({
    ok: true,
    startedAt,
    uptimeSeconds: Math.floor(process.uptime())
  });
});

app.post('/api/chat', async (req, res) => {
  const key = process.env.OPENROUTER_KEY;
  if (!key) return res.status(500).json({ error: { message: 'Server missing OPENROUTER_KEY' } });

  const modelToUse = req.body.model;
  if (!modelToUse) return res.status(400).json({ error: { message: 'Missing model in request body' } });

  const temperature = req.body.temperature != null ? req.body.temperature : 0.85;
  const maxTokens = req.body.max_tokens != null ? req.body.max_tokens : 3000;
  const shouldStream = Boolean(req.body.stream);

  console.log('-------------------------------------------------------------');
  console.log('=== LLM REQUEST BODY ===');
  console.log(JSON.stringify({
    model: modelToUse,
    stream: shouldStream,
    messages: req.body.messages,
    temperature,
    max_tokens: maxTokens
  }));

  const controller = new AbortController();
  const timeout = setTimeout(() => controller.abort(), 120000);

  try {
    const r = await fetch('https://openrouter.ai/api/v1/chat/completions', {
      method: 'POST',
      signal: controller.signal,
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer ' + key,
        'HTTP-Referer': req.headers.origin || 'https://the-panel.bonto.page',
        'X-Title': 'The Panel'
      },
      body: JSON.stringify({
        model: modelToUse,
        messages: req.body.messages,
        temperature,
        max_tokens: maxTokens,
        stream: shouldStream
      })
    });

    console.log('Upstream status:', r.status, 'stream:', shouldStream);

    if (!shouldStream) {
      const rawText = await r.text();
      let data;
      try {
        data = JSON.parse(rawText);
      } catch (parseErr) {
        console.error('Upstream non-JSON response:', r.status, rawText.slice(0, 500));
        return res.status(502).json({
          error: { message: `Upstream returned non-JSON (${r.status})` }
        });
      }
      return res.status(r.status).json(data);
    }

    if (!r.ok) {
      const errText = await r.text();
      console.error('Upstream stream error:', r.status, errText.slice(0, 500));
      return res.status(r.status).send(errText);
    }

    if (!r.body) {
      return res.status(502).json({ error: { message: 'Upstream returned an empty stream' } });
    }

    res.status(200);
    res.setHeader('Content-Type', 'text/event-stream; charset=utf-8');
    res.setHeader('Cache-Control', 'no-cache, no-transform');
    res.setHeader('Connection', 'keep-alive');
    if (typeof res.flushHeaders === 'function') res.flushHeaders();

    const reader = r.body.getReader();
    const decoder = new TextDecoder();

    req.on('close', () => {
      controller.abort();
    });

    while (true) {
      const { done, value } = await reader.read();
      if (done) break;
      const chunk = decoder.decode(value, { stream: true });
      res.write(chunk);
    }

    res.end();
  } catch (e) {
    console.error('Error in /api/chat:', e);
    const msg = e.name === 'AbortError' ? 'Upstream request timed out' : e.message;
    if (!res.headersSent) {
      return res.status(502).json({ error: { message: msg } });
    }
    res.write(`data: ${JSON.stringify({ error: { message: msg } })}\n\n`);
    res.end();
  } finally {
    clearTimeout(timeout);
  }
});

app.get('*', function (req, res) {
  res.sendFile(path.join(__dirname, 'public', 'index.html'));
});

app.listen(PORT, function () {
  console.log('listening on ' + PORT);
});
