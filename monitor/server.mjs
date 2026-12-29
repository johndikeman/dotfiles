// dude2 gambling monitor: a tiny, dependency-free web app for the current
// 15-minute ETH window. it serves a full-screen "old monitor" chart and a JSON
// snapshot of the live window: spot series, strike, model probability, and the
// bot's current/recent positions.
//
// data sources are public: kalshi for the market/window, binance for the spot
// series. the journal is read locally (and tailed) for the model and bets.

import fs from "node:fs";
import http from "node:http";
import path from "node:path";

// nix home-manager symlinks each file separately into the store, so
// import.meta.url resolves to an isolated store path. use the app directory
// (WorkingDirectory in the service, or cwd locally) for static assets.
const HERE = process.env.MONITOR_DIR
  ? path.resolve(process.env.MONITOR_DIR)
  : process.cwd();
const PORT = Number(process.env.PORT || 4730);
const HOST = process.env.HOST || "127.0.0.1";
const STATE_DIR = process.env.GAMBLING_STATE_DIR
  || path.join(process.env.HOME || "/home/ubuntu", ".local/state", "dude-gambling-kalshi");
const JOURNAL = path.join(STATE_DIR, "journal.jsonl");
const KALSHI_ENV = process.env.KALSHI_ENV || "prod";
const KALSHI_BASE = KALSHI_ENV === "demo"
  ? "https://external-api.demo.kalshi.co/trade-api/v2"
  : "https://external-api.kalshi.com/trade-api/v2";
const SERIES = "KXETH15M";
const WINDOW_MS = 15 * 60 * 1000;
const BINANCE = "https://api.binance.com/api/v3";

const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

async function fetchJson(url, { timeoutMs = 12000 } = {}) {
  const ctrl = new AbortController();
  const timer = setTimeout(() => ctrl.abort(), timeoutMs);
  try {
    const res = await fetch(url, {
      signal: ctrl.signal,
      headers: { "user-agent": "dude-gambling-monitor/1" },
    });
    if (!res.ok) throw new Error(`http ${res.status} from ${url}`);
    return await res.json();
  } finally {
    clearTimeout(timer);
  }
}

function numberOrNull(v) {
  const n = Number(v);
  return Number.isFinite(n) ? n : null;
}

// ---------------------------------------------------------------- kalshi market

function marketFromKalshi(m) {
  const startMs = Date.parse(m.open_time);
  const endMs = Date.parse(m.close_time);
  const targetText = m.yes_sub_title || m.no_sub_title || "";
  const targetMatch = /\$([\d,]+(?:\.\d+)?)/.exec(targetText);
  const targetPrice = numberOrNull(m.floor_strike)
    ?? (targetMatch ? Number(targetMatch[1].replaceAll(",", "")) : null);
  return {
    slug: m.ticker,
    title: m.title || "ETH price up in next 15 mins?",
    startMs,
    endMs,
    targetPrice,
    yesBid: numberOrNull(m.yes_bid_dollars),
    yesAsk: numberOrNull(m.yes_ask_dollars),
  };
}

function pickMarket(markets, nowMs) {
  if (!markets.length) return null;
  const current = markets
    .filter((m) => m.startMs <= nowMs && nowMs < m.endMs)
    .sort((a, b) => a.endMs - b.endMs)[0];
  if (current) return current;
  return markets
    .filter((m) => m.startMs > nowMs)
    .sort((a, b) => a.startMs - b.startMs)[0] || null;
}

let marketCache = { at: 0, market: null, markets: [] };

async function getMarket(nowMs = Date.now()) {
  const cacheFresh = nowMs - marketCache.at < 6000;
  const stillInWindow = marketCache.market && nowMs < marketCache.market.endMs;
  if (cacheFresh && stillInWindow) return marketCache.market;

  try {
    const url = `${KALSHI_BASE}/markets?series_ticker=${SERIES}&status=open&limit=200`;
    const data = await fetchJson(url);
    const markets = (data.markets || [])
      .map(marketFromKalshi)
      .filter((m) => Number.isFinite(m.startMs) && Number.isFinite(m.endMs))
      .sort((a, b) => a.startMs - b.startMs);
    const market = pickMarket(markets, nowMs);
    marketCache = { at: nowMs, market, markets };
    return market;
  } catch (err) {
    console.error(`[market] ${err.message}`);
    // keep serving a window that is still running even if kalshi hiccups.
    if (marketCache.market && nowMs < marketCache.market.endMs) return marketCache.market;
    return marketCache.market;
  }
}

// ---------------------------------------------------------- contract prices

// kalshi's own yes-price history for this 15m contract, on the same clock as
// the spot series. this is the line traders actually pay, not the underlying.
const contractCache = new Map();

function contractMid(bid, ask) {
  const b = numberOrNull(bid);
  const a = numberOrNull(ask);
  if (b == null || a == null || a < b) return null;
  return (b + a) / 2;
}

function candleContractPoint(c) {
  const bid = c.yes_bid?.close_dollars;
  const ask = c.yes_ask?.close_dollars;
  const mid = contractMid(bid, ask);
  if (mid == null || mid <= 0 || mid >= 1) return null;
  return {
    t: Number(c.end_period_ts) * 1000,
    mid,
    bid: numberOrNull(bid),
    ask: numberOrNull(ask),
  };
}

async function getContractCandles(market, nowMs) {
  const start = Math.floor(market.startMs / 1000) - 60;
  const end = Math.ceil(Math.min(nowMs, market.endMs) / 1000) + 60;
  const url = `${KALSHI_BASE}/series/${SERIES}/markets/${encodeURIComponent(market.slug)}`
    + `/candlesticks?start_ts=${start}&end_ts=${end}&period_interval=1`;
  const data = await fetchJson(url, { timeoutMs: 7000 });
  return (data.candlesticks || [])
    .map(candleContractPoint)
    .filter(Boolean)
    .filter((p) => p.t >= market.startMs - 60_000 && p.t <= nowMs + 60_000)
    .sort((a, b) => a.t - b.t);
}

/**
 * kalshi only exposes 1-minute contract candles, so the old line had just
 * 15 vertices. the public trades feed has exact timestamps; aggregate it into
 * 5-second volume-weighted buckets for a much finer contract curve, paging
 * back far enough to cover the contract open.
 */
async function getContractTradeSeries(market, nowMs) {
  let cursor = null;
  const trades = [];
  for (let page = 0; page < 6; page++) {
    const params = new URLSearchParams({ ticker: market.slug, limit: "1000" });
    if (cursor) params.set("cursor", cursor);
    const data = await fetchJson(`${KALSHI_BASE}/markets/trades?${params.toString()}`, { timeoutMs: 7000 });
    const batch = data.trades || [];
    trades.push(...batch);
    const oldest = batch.length ? Date.parse(batch[batch.length - 1].created_time) : NaN;
    if (!data.cursor || !batch.length || (Number.isFinite(oldest) && oldest <= market.startMs)) break;
    cursor = data.cursor;
  }

  const buckets = new Map();
  for (const trade of trades) {
    const t = Date.parse(trade.created_time);
    const yes = numberOrNull(trade.yes_price_dollars);
    const no = numberOrNull(trade.no_price_dollars);
    const price = yes ?? (no == null ? null : 1 - no);
    const count = numberOrNull(trade.count_fp) ?? 1;
    if (!Number.isFinite(t) || price == null || price <= 0 || price >= 1 || count <= 0) continue;
    if (t < market.startMs || t > nowMs) continue;
    const bucketMs = Math.floor(t / 5000) * 5000;
    const b = buckets.get(bucketMs) || { t: bucketMs, pv: 0, vol: 0 };
    b.pv += price * count;
    b.vol += count;
    buckets.set(bucketMs, b);
  }

  const points = [...buckets.values()]
    .sort((a, b) => a.t - b.t)
    .map((b) => ({ t: b.t, mid: b.pv / b.vol }));
  if (points.length && points[0].t > market.startMs + 1000) {
    points.unshift({ t: market.startMs, mid: points[0].mid });
  }
  return points;
}

async function getContractSeries(market, nowMs) {
  if (!market) return [];
  const cached = contractCache.get(market.slug);
  if (cached && nowMs - cached.at < 15_000) return cached.points;

  try {
    let points = await getContractTradeSeries(market, nowMs);
    if (!points.length) points = await getContractCandles(market, nowMs);
    // a candle is stamped at the end of its minute; pull the first one back to
    // the contract open so the line starts where the period starts.
    if (points.length && points[0].t > market.startMs + 1000) {
      points.unshift({ ...points[0], t: market.startMs });
    }
    contractCache.set(market.slug, { at: nowMs, points });
    return points;
  } catch (err) {
    console.error(`[contract] ${err.message}`);
    if (cached) return cached.points;
    return [];
  }
}

// ------------------------------------------------------------------ spot prices

async function getBinanceCandles(limit = 1000) {
  // 1-second candles: the 15m contract window is 900s, so one request covers
  // the whole line at much finer resolution than the old 1-minute series.
  const url = `${BINANCE}/klines?symbol=ETHUSDT&interval=1s&limit=${limit}`;
  const rows = await fetchJson(url, { timeoutMs: 7000 });
  if (!Array.isArray(rows)) return [];
  return rows.map((r) => ({
    t: Number(r[0]),
    o: Number(r[1]),
    c: Number(r[4]),
    T: Number(r[6]),
  })).filter((c) => Number.isFinite(c.t) && Number.isFinite(c.c) && c.c > 0);
}

async function getBinanceSpot() {
  const data = await fetchJson(`${BINANCE}/ticker/price?symbol=ETHUSDT`, { timeoutMs: 5000 });
  return numberOrNull(data.price);
}

let priceCache = { candlesAt: 0, candles: [], spot: null };

async function getPrices(nowMs) {
  // 1s candles refresh every few seconds; spot on every poll. keep separate
  // timestamps so updating spot doesn't accidentally suppress the candle fetch.
  const needCandles = nowMs - priceCache.candlesAt > 3000 || !priceCache.candles.length;
  const [candles, spot] = await Promise.all([
    needCandles ? getBinanceCandles().catch(() => null) : Promise.resolve(null),
    getBinanceSpot().catch(() => null),
  ]);
  if (candles) {
    priceCache.candles = candles;
    priceCache.candlesAt = nowMs;
  }
  if (spot != null) priceCache.spot = spot;
  return { candles: priceCache.candles, spot: priceCache.spot, stale: !priceCache.candles.length };
}

function buildSeries({ market, candles, spot, nowMs }) {
  const points = [];
  const push = (t, price) => {
    if (!Number.isFinite(t) || !Number.isFinite(price) || price <= 0) return;
    const prev = points[points.length - 1];
    if (prev && Math.abs(prev.t - t) < 1) {
      prev.price = price;
      return;
    }
    points.push({ t, price });
  };

  if (!market) return points;

  const startCandle = candles.find((c) => c.t <= market.startMs && market.startMs < c.T)
    || candles.find((c) => c.t >= market.startMs);
  if (startCandle) push(market.startMs, startCandle.o);
  else push(market.startMs, candles[0]?.o ?? spot);

  for (const c of candles) {
    if (c.t < market.startMs || c.t > nowMs) continue;
    push(Math.min(c.T, nowMs), c.c);
  }
  if (spot != null) push(nowMs, spot);
  return points;
}

// ------------------------------------------------------------- journal indexes

class JournalIndex {
  constructor(file) {
    this.file = file;
    this.offset = 0;
    this.partial = "";
    this.quotes = new Map(); // slug -> latest quote event
    this.bets = new Map(); // bet id -> bet event
    this.betOutcomes = new Map(); // bet id -> betOutcome event
    this.betIdsBySlug = new Map();
    this.lastPoll = 0;
  }

  reset() {
    this.offset = 0;
    this.partial = "";
    this.quotes.clear();
    this.bets.clear();
    this.betOutcomes.clear();
    this.betIdsBySlug.clear();
  }

  ingest(event) {
    if (!event || typeof event !== "object") return;
    if (event.type === "quote" && event.slug) {
      const prev = this.quotes.get(event.slug);
      const ts = Number(event.ts) || Date.parse(event.at) || 0;
      const prevTs = prev ? (Number(prev.ts) || Date.parse(prev.at) || 0) : 0;
      if (!prev || ts >= prevTs) this.quotes.set(event.slug, event);
    } else if (event.type === "bet" && event.id) {
      this.bets.set(event.id, event);
      const ids = this.betIdsBySlug.get(event.slug) || [];
      if (!ids.includes(event.id)) ids.push(event.id);
      this.betIdsBySlug.set(event.slug, ids);
    } else if (event.type === "betOutcome" && event.betId) {
      this.betOutcomes.set(event.betId, event);
    }
  }

  poll(force = false) {
    const now = Date.now();
    if (!force && now - this.lastPoll < 2000) return;
    this.lastPoll = now;
    let stat;
    try {
      stat = fs.statSync(this.file);
    } catch {
      return;
    }
    if (stat.size < this.offset) this.reset();
    if (stat.size === this.offset && !force) return;

    let fd;
    try {
      fd = fs.openSync(this.file, "r");
      const length = stat.size - this.offset;
      const buf = Buffer.alloc(length);
      fs.readSync(fd, buf, 0, length, this.offset);
      this.offset = stat.size;
      const text = this.partial + buf.toString("utf8");
      const lines = text.split("\n");
      this.partial = lines.pop() ?? "";
      for (const line of lines) {
        if (!line.trim()) continue;
        try { this.ingest(JSON.parse(line)); } catch { /* half-written line */ }
      }
    } catch (err) {
      console.error(`[journal] ${err.message}`);
    } finally {
      if (fd != null) {
        try { fs.closeSync(fd); } catch { /* ignore */ }
      }
    }
  }
}

const journal = new JournalIndex(JOURNAL);
journal.poll(true);

function positionFromBet(bet, outcome) {
  return {
    id: bet.id,
    side: bet.side,
    price: numberOrNull(bet.price),
    cost: numberOrNull(bet.cost),
    stakeUsd: numberOrNull(bet.stakeUsd),
    shares: numberOrNull(bet.shares),
    paper: Boolean(bet.paper),
    at: bet.at || null,
    settled: Boolean(outcome),
    won: outcome ? Boolean(outcome.won) : null,
    pnl: outcome ? numberOrNull(outcome.pnl) : null,
  };
}

function snapshot({ market, candles, spot, nowMs, contractSeries = [] }) {
  journal.poll();
  const series = buildSeries({ market, candles, spot, nowMs });
  // the watcher sleeps during quiet hours; fall back to kalshi's own up mid so
  // the display still has a live probability.
  const quote = market ? journal.quotes.get(market.slug) : null;
  const yesMid = market && market.yesBid != null && market.yesAsk != null
    ? (market.yesBid + market.yesAsk) / 2
    : null;

  const currentIds = market ? (journal.betIdsBySlug.get(market.slug) || []) : [];
  const positions = currentIds
    .map((id) => journal.bets.get(id))
    .filter(Boolean)
    .map((b) => positionFromBet(b, journal.betOutcomes.get(b.id)))
    .sort((a, b) => Date.parse(a.at || 0) - Date.parse(b.at || 0));

  const settled = [];
  for (const bet of journal.bets.values()) {
    const outcome = journal.betOutcomes.get(bet.id);
    if (!outcome) continue;
    settled.push({
      ...positionFromBet(bet, outcome),
      slug: bet.slug,
      endMs: journal.quotes.get(bet.slug)?.windowEnd ?? null,
      outcomeAt: outcome.at,
    });
  }
  settled.sort((a, b) => Date.parse(b.outcomeAt || 0) - Date.parse(a.outcomeAt || 0));

  const dayAgo = nowMs - 24 * 60 * 60 * 1000;
  const recentOutcomes = settled.filter((s) => Date.parse(s.outcomeAt || 0) >= dayAgo);
  const pnl24h = recentOutcomes.reduce((sum, s) => sum + (s.pnl || 0), 0);
  const wins24h = recentOutcomes.filter((s) => s.won).length;

  const startPrice = series.length ? series[0].price : (quote?.meta?.startPrice ?? null);
  const livePrice = spot ?? (series.length ? series[series.length - 1].price : null);
  const remainingMs = market ? Math.max(0, market.endMs - nowMs) : null;

  const liveMid = market ? contractMid(market.yesBid, market.yesAsk) : null;
  const contractPoints = contractSeries
    .filter((p) => Number.isFinite(p.t) && Number.isFinite(p.mid))
    .sort((a, b) => a.t - b.t);
  if (market && liveMid != null) {
    const last = contractPoints[contractPoints.length - 1];
    if (!last || nowMs - last.t > 1500) contractPoints.push({ t: nowMs, mid: liveMid, bid: market.yesBid, ask: market.yesAsk });
    else {
      last.t = nowMs;
      last.mid = liveMid;
      last.bid = market.yesBid;
      last.ask = market.yesAsk;
    }
  }
  const contractLast = contractPoints.length ? contractPoints[contractPoints.length - 1] : null;
  const contractPrev = contractPoints.length > 1 ? contractPoints[contractPoints.length - 2] : null;

  return {
    now: nowMs,
    serverNow: Date.now(),
    source: "binance",
    market: market ? {
      ...market,
      totalMs: market.endMs - market.startMs,
    } : null,
    window: market ? {
      elapsedMs: Math.max(0, nowMs - market.startMs),
      remainingMs,
      totalMs: market.endMs - market.startMs,
    } : null,
    series,
    spot: livePrice,
    startPrice,
    contract: market ? {
      upMid: liveMid ?? contractLast?.mid ?? null,
      upBid: market.yesBid ?? null,
      upAsk: market.yesAsk ?? null,
      downMid: (liveMid ?? contractLast?.mid) == null ? null : 1 - (liveMid ?? contractLast?.mid),
      change: contractLast && contractPrev ? contractLast.mid - contractPrev.mid : null,
      at: contractLast?.at || null,
      // the settlement rule takes the simple average of the final 60 seconds.
      averageStartMs: market.endMs - 60_000,
      averageEndMs: market.endMs,
    } : null,
    contractSeries: contractPoints,
    delta: (livePrice != null && startPrice != null) ? livePrice - startPrice : null,
    deltaPct: (livePrice != null && startPrice) ? (livePrice - startPrice) / startPrice : null,
    distanceToTarget: (livePrice != null && market?.targetPrice != null)
      ? livePrice - market.targetPrice
      : null,
    model: (quote || yesMid != null) ? {
      pUp: numberOrNull(quote?.pUp) ?? yesMid,
      source: numberOrNull(quote?.pUp) != null ? "model" : "market",
      marketMid: numberOrNull(quote?.marketMid) ?? yesMid,
      model: quote?.model || null,
      at: quote?.at || null,
      meta: {
        startPrice: numberOrNull(quote?.meta?.startPrice),
        sigmaPerMin: numberOrNull(quote?.meta?.sigmaPerMin),
      },
    } : null,
    position: positions.length ? positions[positions.length - 1] : null,
    positions,
    recent: settled.slice(0, 6),
    stats: {
      pnl24h,
      wins24h,
      settled24h: recentOutcomes.length,
      totalSettled: settled.length,
    },
  };
}

// --------------------------------------------------------------------- server

function contentType(file) {
  if (file.endsWith(".html")) return "text/html; charset=utf-8";
  if (file.endsWith(".js")) return "text/javascript; charset=utf-8";
  if (file.endsWith(".css")) return "text/css; charset=utf-8";
  if (file.endsWith(".woff2")) return "font/woff2";
  if (file.endsWith(".woff")) return "font/woff";
  if (file.endsWith(".svg")) return "image/svg+xml";
  return "application/octet-stream";
}

function json(res, status, body) {
  const text = JSON.stringify(body);
  res.writeHead(status, {
    "content-type": "application/json; charset=utf-8",
    "cache-control": "no-store",
  }).end(text);
}

const server = http.createServer(async (req, res) => {
  const url = new URL(req.url, `http://${req.headers.host || "localhost"}`);

  if (url.pathname === "/health") {
    return json(res, 200, { ok: true });
  }

  if (url.pathname === "/api/state") {
    try {
      const nowMs = Date.now();
      const market = await getMarket(nowMs);
      const [prices, contractSeries] = await Promise.all([
        getPrices(nowMs),
        getContractSeries(market, nowMs).catch(() => []),
      ]);
      const { candles, spot } = prices;
      return json(res, 200, snapshot({ market, candles, spot, nowMs, contractSeries }));
    } catch (err) {
      console.error(`[state] ${err.message}`);
      return json(res, 503, { error: err.message, serverNow: Date.now() });
    }
  }

  let file = url.pathname;
  if (file === "/" || file === "") file = "/index.html";
  const target = path.join(HERE, path.normalize(file).replace(/^(\.\.[/\\])+/, ""));
  if (!target.startsWith(HERE)) return json(res, 404, { error: "not found" });

  fs.readFile(target, (err, data) => {
    if (err) return json(res, 404, { error: "not found" });
    res.writeHead(200, {
      "content-type": contentType(target),
      "cache-control": target.endsWith(".html") ? "no-store" : "public, max-age=300",
    }).end(data);
  });
});

server.listen(PORT, HOST, () => {
  console.log(`dude gambling monitor on http://${HOST}:${PORT}`);
  console.log(`journal ${JOURNAL}`);
});

// keep the journal index warm even when nobody is watching.
setInterval(() => {
  try { journal.poll(); } catch (err) { console.error(`[journal] ${err.message}`); }
}, 5000);

process.on("SIGTERM", () => {
  server.close(() => process.exit(0));
  setTimeout(() => process.exit(0), 2000).unref();
});
