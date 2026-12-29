// full-screen phosphor chart with a cat surfing the end of the line.

const canvas = document.getElementById("crt");
const ctx = canvas.getContext("2d");

const el = {
  slug: document.getElementById("slug"),
  remaining: document.getElementById("remaining"),
  price: document.getElementById("price"),
  contract: document.getElementById("contract"),
  contractSpread: document.getElementById("contractSpread"),
  downContract: document.getElementById("downContract"),
  start: document.getElementById("start"),
  move: document.getElementById("move"),
  target: document.getElementById("target"),
  distance: document.getElementById("distance"),
  pup: document.getElementById("pup"),
  pupLabel: document.getElementById("pupLabel"),
  gauge: document.getElementById("gauge"),
  position: document.getElementById("position"),
  recent: document.getElementById("recent"),
  feed: document.getElementById("feed"),
};

const PHOS = "166, 255, 138";
const PHOS_BRIGHT = "212, 255, 200";
const PHOS_MID = "rgba(166, 255, 138, 0.72)";
const PHOS_DIM = "rgba(166, 255, 138, 0.43)";
const PHOS_FAINT = "rgba(166, 255, 138, 0.13)";
const CYAN = "142, 226, 255";
const CYAN_BRIGHT = "205, 244, 255";
const CYAN_MID = "rgba(142, 226, 255, 0.65)";
const CYAN_DIM = "rgba(142, 226, 255, 0.36)";

let state = null;
let clockSkew = 0;
let lastFetchAt = 0;
let fetchError = null;
let view = { w: 0, h: 0, dpr: 1 };

function resize() {
  view.dpr = Math.min(2, window.devicePixelRatio || 1);
  view.w = window.innerWidth;
  view.h = window.innerHeight;
  canvas.width = Math.round(view.w * view.dpr);
  canvas.height = Math.round(view.h * view.dpr);
  canvas.style.width = `${view.w}px`;
  canvas.style.height = `${view.h}px`;
  ctx.setTransform(view.dpr, 0, 0, view.dpr, 0, 0);
}

function monofont(px) {
  ctx.font = `${px}px "Courier New", "Nimbus Mono PS", ui-monospace, monospace`;
}

function fmt2(n) {
  return n == null || !Number.isFinite(n) ? "--" : n.toFixed(2);
}

function fmtSigned(n, digits = 2) {
  if (n == null || !Number.isFinite(n)) return "--";
  const s = n >= 0 ? "+" : "";
  return `${s}${n.toFixed(digits)}`;
}

function fmtPct(n, digits = 2) {
  if (n == null || !Number.isFinite(n)) return "--";
  const s = n >= 0 ? "+" : "";
  return `${s}${(n * 100).toFixed(digits)}%`;
}

function fmtMoney(n) {
  if (n == null || !Number.isFinite(n)) return "--";
  return `${n >= 0 ? "+" : "-"}$${Math.abs(n).toFixed(2)}`;
}

function serverNow() {
  return Date.now() + clockSkew;
}

function clockTime(ms) {
  if (!Number.isFinite(ms)) return "--:--";
  return new Date(ms).toLocaleTimeString("en-US", {
    hour: "2-digit",
    minute: "2-digit",
    hour12: false,
    timeZone: "America/Chicago",
  });
}

function formatRemaining(ms) {
  const total = Math.max(0, Math.ceil(ms / 1000));
  const m = Math.floor(total / 60);
  const s = total % 60;
  return `${String(m).padStart(2, "0")}:${String(s).padStart(2, "0")}`;
}

function setText(node, text) {
  if (node && node.textContent !== text) node.textContent = text;
}

function setHTML(node, html) {
  if (node && node.innerHTML !== html) node.innerHTML = html;
}

function updateHud(now) {
  if (!state) return;
  const market = state.market;
  const rem = market ? market.endMs - now : null;

  setText(el.remaining, rem == null ? "--:--" : formatRemaining(rem));
  el.remaining.classList.toggle("urgent", rem != null && rem > 0 && rem < 120_000);
  setText(el.slug, market ? `${market.slug}  //  ${market.title}` : "ETH 15M  //  AWAITING MARKET");

  const spot = state.spot;
  if (spot != null) {
    const [whole, cents] = spot.toFixed(2).split(".");
    setHTML(el.price, `${whole}<span class="cents">.${cents}</span>`);
  } else {
    setHTML(el.price, "----.--");
  }

  const contract = state.contract;
  if (contract?.upMid != null && Number.isFinite(contract.upMid)) {
    setText(el.contract, `${(contract.upMid * 100).toFixed(1)}`);
    setText(el.contractSpread, contract.upBid != null && contract.upAsk != null
      ? `BID ${(contract.upBid * 100).toFixed(0)} / ASK ${(contract.upAsk * 100).toFixed(0)}`
      : "NO QUOTE");
    setText(el.downContract, `${((1 - contract.upMid) * 100).toFixed(1)}%`);
  } else {
    setText(el.contract, "--.-");
    setText(el.contractSpread, "NO QUOTE");
    setText(el.downContract, "--");
  }

  setText(el.start, fmt2(state.startPrice));
  setText(el.move, state.delta == null
    ? "--"
    : `${fmtSigned(state.delta)}  (${fmtPct(state.deltaPct)})`);
  setText(el.target, fmt2(market?.targetPrice));
  if (state.distanceToTarget == null || market?.targetPrice == null) {
    setText(el.distance, "--");
  } else {
    const d = state.distanceToTarget;
    setText(el.distance, `${fmtSigned(d)} ${d >= 0 ? "ABOVE" : "BELOW"}`);
  }

  const pUp = state.model?.pUp;
  const source = state.model?.source === "model" ? "MODEL" : "MARKET";
  setText(el.pupLabel, `${source} P(UP)`);
  if (pUp != null && Number.isFinite(pUp)) {
    setText(el.pup, `${(pUp * 100).toFixed(1)}%`);
    el.gauge.style.width = `${Math.max(0, Math.min(100, pUp * 100))}%`;
  } else {
    setText(el.pup, "--.-%");
    el.gauge.style.width = "0%";
  }

  updatePosition();
  updateRecent();

  const linkAge = lastFetchAt ? Math.max(0, Date.now() - lastFetchAt) / 1000 : null;
  setText(el.feed, fetchError
    ? `LINK LOST ..... ${fetchError}`
    : `LINK OK ..... ${clockTime(now)} CT ..... ${linkAge == null ? "--" : linkAge.toFixed(1)}s`);
}

function updatePosition() {
  if (!state) return;
  const positions = state.positions || [];
  if (!positions.length) {
    setHTML(el.position, '<span class="empty">NO POSITION — WATCHING</span>');
    return;
  }

  const rows = positions.slice(-2).map((p) => {
    const side = String(p.side || "?").toUpperCase();
    const stake = p.stakeUsd != null ? `$${p.stakeUsd.toFixed(2)}` : "--";
    const price = p.price != null ? p.price.toFixed(2) : "--";
    let tail = "";
    if (p.settled) {
      tail = ` · ${p.won ? "WON" : "LOST"} ${fmtMoney(p.pnl)}`;
    } else {
      tail = p.paper ? " · PAPER · OPEN" : " · LIVE · OPEN";
    }
    return `<div><b>${side}</b> ${stake} @ ${price}${tail}</div>`;
  });
  if (positions.length > 2) rows.push(`<div>+${positions.length - 2} MORE THIS WINDOW</div>`);
  setHTML(el.position, rows.join(""));
}

function updateRecent() {
  const recent = state?.recent || [];
  if (!recent.length) {
    setHTML(el.recent, "");
    return;
  }
  const rows = recent.slice(0, 4).map((r) => {
    const cls = r.won ? "win" : "loss";
    const side = String(r.side || "?").toUpperCase();
    return `<div><span class="${cls}">${fmtMoney(r.pnl)}</span><span>${side}</span><span>${clockTime(Date.parse(r.outcomeAt || 0))}</span></div>`;
  });
  setHTML(el.recent, rows.join(""));
}

async function refresh() {
  try {
    const res = await fetch("./api/state", { cache: "no-store" });
    if (!res.ok) throw new Error(`http ${res.status}`);
    const next = await res.json();
    if (!next || !next.now) throw new Error("empty snapshot");
    state = next;
    clockSkew = (next.serverNow || Date.now()) - Date.now();
    lastFetchAt = Date.now();
    fetchError = null;
  } catch (err) {
    fetchError = err.message;
  } finally {
    const rem = state?.market ? state.market.endMs - serverNow() : null;
    setTimeout(refresh, rem != null && rem <= 1500 ? 900 : 2600);
  }
}

function chartBounds() {
  const w = view.w;
  const h = view.h;
  const narrow = w <= 600;
  // phones can afford much tighter gutters: the old 52px + 92px side margins
  // were eating over a third of a 390px viewport. keep just enough for the
  // 0-100¢ scale on the left and two-decimal USD labels on the right.
  const left = narrow ? 30 : Math.max(52, w * 0.07);
  const rightPad = narrow ? 50 : Math.max(92, Math.min(190, w * 0.12));
  const top = narrow ? 98 : Math.max(112, Math.min(h * 0.17, 150));
  // keep the chart above the actual HUD block instead of guessing its height:
  // the seven-segment hero row is taller than the old spot price on mobile.
  let bottom = Math.max(190, Math.min(h * 0.31, 290));
  const hudBottom = document.querySelector(".bottom");
  if (hudBottom) {
    const r = hudBottom.getBoundingClientRect();
    if (r.height > 0 && r.top > top + 120) {
      bottom = h - r.top + 18;
    }
  }
  return {
    x: left,
    y: top,
    w: Math.max(80, w - left - rightPad),
    h: Math.max(80, h - top - bottom),
  };
}

function drawChart(now) {
  ctx.clearRect(0, 0, view.w, view.h);

  if (!state || !state.market || !state.series?.length) {
    drawNoData(now);
    return;
  }

  const market = state.market;
  const series = state.series
    .filter((p) => Number.isFinite(p.t) && Number.isFinite(p.price))
    .sort((a, b) => a.t - b.t);
  if (!series.length) {
    drawNoData(now);
    return;
  }

  const c = chartBounds();
  const start = market.startMs;
  const end = market.endMs;
  const span = Math.max(1000, end - start);
  const nowMs = Math.min(serverNow(), end);
  const target = market.targetPrice;

  const allValues = series.map((p) => p.price);
  if (target != null) allValues.push(target);
  let min = Math.min(...allValues);
  let max = Math.max(...allValues);
  const rawSpan = max - min;
  const pad = Math.max(rawSpan * 0.16, 0.45);
  min -= pad;
  max += pad;

  const xOf = (t) => c.x + ((Math.max(start, Math.min(end, t)) - start) / span) * c.w;
  const yOf = (p) => c.y + ((max - p) / (max - min)) * c.h;
  const yOfContract = (p) => c.y + (1 - Math.max(0, Math.min(1, p))) * c.h;

  const contractSeries = (state.contractSeries || [])
    .filter((p) => Number.isFinite(p.t) && Number.isFinite(p.mid))
    .map((p) => ({ ...p, t: Math.max(start, Math.min(nowMs, p.t)) }))
    .sort((a, b) => a.t - b.t);

  drawGrid(c, { start, end, min, max, xOf, yOf });
  drawContractScale(c);
  drawAverageWindow(c, { start, end, xOf, now });
  if (target != null) drawTarget(c, target, yOf, xOf);

  // future zone is deliberately left dark so the cat has somewhere to run.
  const nowX = xOf(nowMs);
  ctx.fillStyle = "rgba(0, 0, 0, 0.16)";
  ctx.fillRect(nowX, c.y, Math.max(0, c.x + c.w - nowX), c.h);

  drawContractSeries(c, contractSeries, nowMs, xOf, yOfContract, now);
  drawSeries(c, series, nowMs, xOf, yOf, now);
  drawCat(nowX, yOf(series[series.length - 1].price), now, c);
}

function drawNoData(now) {
  const { w, h } = view;
  monofont(Math.max(11, Math.min(18, w * 0.012)));
  ctx.fillStyle = PHOS_DIM;
  ctx.textAlign = "center";
  ctx.fillText("ACQUIRING SIGNAL", w / 2, h / 2 - 12);
  const dots = ".".repeat(1 + (Math.floor(now / 450) % 3));
  ctx.fillStyle = PHOS_MID;
  ctx.fillText(dots, w / 2, h / 2 + 16);
  ctx.textAlign = "left";
}

function drawContractScale(c) {
  const narrow = view.w <= 600;
  ctx.save();
  monofont(Math.max(8, Math.min(narrow ? 10 : 12, view.w * 0.0085)));
  ctx.textAlign = "right";
  ctx.textBaseline = "middle";
  for (let i = 0; i <= 4; i++) {
    const cents = 100 - i * 25;
    const y = c.y + (c.h * i) / 4;
    ctx.fillStyle = CYAN_DIM;
    ctx.fillText(`${cents}¢`, c.x - (narrow ? 5 : 9), y);
  }
  ctx.restore();
}

function drawAverageWindow(c, { start, end, xOf, now }) {
  const avgStart = end - 60_000;
  const x0 = xOf(avgStart);
  const x1 = xOf(end);
  ctx.save();
  // the settlement average is taken over the final minute. mark the area on
  // the time axis so the line's progress into it is obvious.
  const pulse = 0.5 + 0.5 * Math.sin(now / 900);
  ctx.fillStyle = `rgba(255, 226, 142, ${0.045 + pulse * 0.018})`;
  ctx.fillRect(x0, c.y, Math.max(2, x1 - x0), c.h);
  ctx.strokeStyle = "rgba(255, 226, 142, 0.36)";
  ctx.lineWidth = 1;
  ctx.setLineDash([3, 5]);
  ctx.beginPath();
  ctx.moveTo(x0 + 0.5, c.y);
  ctx.lineTo(x0 + 0.5, c.y + c.h);
  ctx.stroke();
  ctx.setLineDash([]);

  monofont(Math.max(8, Math.min(10, view.w * 0.0075)));
  ctx.fillStyle = "rgba(255, 226, 142, 0.72)";
  ctx.textAlign = "center";
  ctx.textBaseline = "top";
  const label = "60S SETTLEMENT AVG";
  const room = x1 - x0;
  if (room > ctx.measureText(label).width + 8) {
    ctx.fillText(label, (x0 + x1) / 2, c.y + 7);
  } else {
    ctx.textAlign = "right";
    ctx.fillText("AVG", x1 - 3, c.y + 7);
  }
  ctx.restore();
}

function drawContractSeries(c, series, nowMs, xOf, yOf, now) {
  const visible = series.filter((p) => p.t <= nowMs + 1000);
  if (!visible.length) return;
  const path = () => {
    ctx.beginPath();
    let first = true;
    for (const p of visible) {
      const x = xOf(p.t);
      const y = yOf(p.mid);
      if (first) { ctx.moveTo(x, y); first = false; }
      else ctx.lineTo(x, y);
    }
  };

  ctx.save();
  ctx.lineCap = "round";
  ctx.lineJoin = "round";
  const pulse = 0.5 + 0.5 * Math.sin(now / 520);
  ctx.shadowColor = `rgba(${CYAN}, 0.7)`;
  for (const pass of [
    { width: 7, color: "rgba(142, 226, 255, 0.055)", blur: 20 },
    { width: 2.8, color: "rgba(142, 226, 255, 0.28)", blur: 14 },
    { width: 1.45, color: `rgba(${CYAN_BRIGHT}, ${0.68 + pulse * 0.16})`, blur: 7 },
  ]) {
    ctx.lineWidth = pass.width;
    ctx.strokeStyle = pass.color;
    ctx.shadowBlur = pass.blur;
    path();
    ctx.stroke();
  }

  const b = visible[visible.length - 1];
  const bx = xOf(b.t);
  const by = yOf(b.mid);
  ctx.shadowBlur = 16;
  ctx.fillStyle = `rgba(${CYAN_BRIGHT}, 0.7)`;
  ctx.beginPath();
  ctx.arc(bx, by, 2.2 + pulse * 1.5, 0, Math.PI * 2);
  ctx.fill();
  ctx.strokeStyle = `rgba(${CYAN}, ${0.25 + pulse * 0.25})`;
  ctx.lineWidth = 1;
  ctx.beginPath();
  ctx.arc(bx, by, 5.5 + pulse * 2.5, 0, Math.PI * 2);
  ctx.stroke();

  // dim guide to the contract's current value at the right edge.
  ctx.strokeStyle = CYAN_DIM;
  ctx.setLineDash([2, 8]);
  ctx.beginPath();
  ctx.moveTo(bx, by);
  ctx.lineTo(c.x + c.w, by);
  ctx.stroke();
  ctx.setLineDash([]);
  ctx.restore();
}

function drawGrid(c, { start, end, min, max, xOf, yOf }) {
  ctx.save();
  ctx.lineWidth = 1;

  // horizontal price grid
  monofont(Math.max(8, Math.min(view.w <= 600 ? 10 : 12, view.w * 0.0085)));
  ctx.textBaseline = "middle";
  for (let i = 0; i <= 4; i++) {
    const value = min + ((max - min) * i) / 4;
    const y = yOf(value);
    ctx.strokeStyle = i === 0 || i === 4 ? PHOS_FAINT : "rgba(166, 255, 138, 0.075)";
    ctx.beginPath();
    ctx.moveTo(c.x, y + 0.5);
    ctx.lineTo(c.x + c.w, y + 0.5);
    ctx.stroke();
    ctx.fillStyle = PHOS_DIM;
    ctx.textAlign = "left";
    ctx.fillText(value.toFixed(2), c.x + c.w + (view.w <= 600 ? 6 : 12), y);
  }

  // vertical 3-minute grid + time labels
  const gridMin = 3;
  for (let m = 0; m <= 15; m += gridMin) {
    const t = start + m * 60_000;
    const x = xOf(t);
    ctx.strokeStyle = "rgba(166, 255, 138, 0.07)";
    ctx.beginPath();
    ctx.moveTo(x + 0.5, c.y);
    ctx.lineTo(x + 0.5, c.y + c.h);
    ctx.stroke();
    ctx.fillStyle = PHOS_DIM;
    ctx.textAlign = m === 0 ? "left" : m === 15 ? "right" : "center";
    ctx.textBaseline = "top";
    ctx.fillText(clockTime(t), x, c.y + c.h + 13);
  }

  // baseline
  ctx.strokeStyle = PHOS_FAINT;
  ctx.beginPath();
  ctx.moveTo(c.x, c.y + c.h + 0.5);
  ctx.lineTo(c.x + c.w, c.y + c.h + 0.5);
  ctx.stroke();

  // corner brackets
  const len = Math.min(22, c.w * 0.03);
  ctx.strokeStyle = "rgba(166, 255, 138, 0.3)";
  for (const [bx, by, sx, sy] of [
    [c.x, c.y, 1, 1],
    [c.x + c.w, c.y, -1, 1],
    [c.x, c.y + c.h, 1, -1],
    [c.x + c.w, c.y + c.h, -1, -1],
  ]) {
    ctx.beginPath();
    ctx.moveTo(bx + sx * len, by);
    ctx.lineTo(bx, by);
    ctx.lineTo(bx, by + sy * len);
    ctx.stroke();
  }

  ctx.restore();
}

function drawTarget(c, target, yOf, xOf) {
  const y = yOf(target);
  ctx.save();
  ctx.strokeStyle = "rgba(212, 255, 200, 0.34)";
  ctx.lineWidth = 1;
  ctx.setLineDash([3, 7]);
  ctx.beginPath();
  ctx.moveTo(c.x, y + 0.5);
  ctx.lineTo(c.x + c.w, y + 0.5);
  ctx.stroke();
  ctx.setLineDash([]);

  const label = `TARGET ${target.toFixed(2)}`;
  monofont(Math.max(9, Math.min(11, view.w * 0.0085)));
  const tw = ctx.measureText(label).width;
  const lx = c.x + 10;
  ctx.fillStyle = "rgba(1, 6, 1, 0.8)";
  ctx.fillRect(lx - 4, y - 16, tw + 8, 14);
  ctx.fillStyle = PHOS_MID;
  ctx.textAlign = "left";
  ctx.textBaseline = "middle";
  ctx.fillText(label, lx, y - 9);
  ctx.restore();
}

function drawSeries(c, series, nowMs, xOf, yOf, now = Date.now()) {
  const visible = series.filter((p) => p.t <= nowMs + 1000);
  if (!visible.length) return;

  const linePath = () => {
    ctx.beginPath();
    let first = true;
    for (const p of visible) {
      const x = xOf(p.t);
      const y = yOf(p.price);
      if (first) {
        ctx.moveTo(x, y);
        first = false;
      } else {
        ctx.lineTo(x, y);
      }
    }
  };

  // phosphor bloom under the line
  ctx.save();
  linePath();
  ctx.lineTo(xOf(visible[visible.length - 1].t), c.y + c.h);
  ctx.lineTo(xOf(visible[0].t), c.y + c.h);
  ctx.closePath();
  const fill = ctx.createLinearGradient(0, c.y, 0, c.y + c.h);
  fill.addColorStop(0, "rgba(166, 255, 138, 0.085)");
  fill.addColorStop(0.72, "rgba(166, 255, 138, 0.022)");
  fill.addColorStop(1, "rgba(166, 255, 138, 0)");
  ctx.fillStyle = fill;
  ctx.fill();
  ctx.restore();

  ctx.save();
  ctx.lineCap = "round";
  ctx.lineJoin = "round";
  ctx.shadowColor = `rgba(${PHOS}, 0.8)`;

  const passes = [
    { width: 10, color: "rgba(166, 255, 138, 0.055)", blur: 26 },
    { width: 4.5, color: "rgba(166, 255, 138, 0.22)", blur: 18 },
    { width: 2.1, color: `rgba(${PHOS_BRIGHT}, 0.95)`, blur: 9 },
  ];
  for (const pass of passes) {
    ctx.lineWidth = pass.width;
    ctx.strokeStyle = pass.color;
    ctx.shadowBlur = pass.blur;
    linePath();
    ctx.stroke();
  }
  ctx.restore();

  // begin / end markers
  const a = visible[0];
  const b = visible[visible.length - 1];
  const pulse = 0.5 + 0.5 * Math.sin(now / 470);
  ctx.save();
  ctx.fillStyle = PHOS_MID;
  ctx.beginPath();
  ctx.arc(xOf(a.t), yOf(a.price), 2.2, 0, Math.PI * 2);
  ctx.fill();
  ctx.strokeStyle = `rgba(${PHOS_BRIGHT}, ${0.5 + pulse * 0.35})`;
  ctx.lineWidth = 1.2;
  ctx.beginPath();
  ctx.arc(xOf(b.t), yOf(b.price), 4.8 + pulse * 2.4, 0, Math.PI * 2);
  ctx.stroke();
  ctx.fillStyle = `rgba(${PHOS_BRIGHT}, ${0.6 + pulse * 0.3})`;
  ctx.beginPath();
  ctx.arc(xOf(b.t), yOf(b.price), 1.8 + pulse, 0, Math.PI * 2);
  ctx.fill();

  // dashed flight path to the far edge, just a hint of where the tape is going.
  ctx.strokeStyle = "rgba(166, 255, 138, 0.13)";
  ctx.setLineDash([2, 9]);
  ctx.beginPath();
  ctx.moveTo(xOf(b.t), yOf(b.price));
  ctx.lineTo(c.x + c.w, yOf(b.price));
  ctx.stroke();
  ctx.setLineDash([]);
  ctx.restore();
}

function drawCat(anchorX, anchorY, now, c) {
  const s = Math.max(0.8, Math.min(1.35, c.w / 950));
  const bob = Math.sin(now / 420) * 1.3 * s;
  const sway = Math.sin(now / 620) * 4.5 * s;
  const blink = Math.sin(now / 2100) > 0.976;

  // keep the cat inside the right margin when the line reaches the edge
  const maxAnchor = c.x + c.w;
  const x = Math.min(anchorX, maxAnchor);
  const y = anchorY + bob;

  const bodyX = x + 21 * s;
  const bodyY = y - 7 * s;
  const headX = bodyX + 14 * s;
  const headY = bodyY - 7 * s;

  ctx.save();
  ctx.lineCap = "round";
  ctx.lineJoin = "round";
  ctx.strokeStyle = `rgba(${PHOS_BRIGHT}, 0.93)`;
  ctx.fillStyle = "rgba(166, 255, 138, 0.08)";
  ctx.lineWidth = Math.max(1.35, 1.65 * s);
  ctx.shadowColor = `rgba(${PHOS}, 0.9)`;
  ctx.shadowBlur = 12;

  // tail starts exactly where the price line ends
  ctx.beginPath();
  ctx.moveTo(x, y);
  ctx.bezierCurveTo(
    x + 5 * s, y - 12 * s + sway,
    bodyX - 16 * s, bodyY + 14 * s + sway,
    bodyX - 10 * s, bodyY + 3 * s,
  );
  ctx.stroke();

  // body
  ctx.beginPath();
  ctx.ellipse(bodyX, bodyY + 3 * s, 12 * s, 8.5 * s, 0, 0, Math.PI * 2);
  ctx.fill();
  ctx.stroke();

  // little legs
  ctx.beginPath();
  ctx.moveTo(bodyX - 6 * s, bodyY + 10 * s);
  ctx.lineTo(bodyX - 6 * s, bodyY + 16 * s);
  ctx.moveTo(bodyX + 5 * s, bodyY + 10 * s);
  ctx.lineTo(bodyX + 5 * s, bodyY + 16 * s);
  ctx.stroke();

  // head + ears
  ctx.beginPath();
  ctx.arc(headX, headY, 8.2 * s, 0, Math.PI * 2);
  ctx.fill();
  ctx.stroke();

  ctx.beginPath();
  ctx.moveTo(headX - 6.4 * s, headY - 5.3 * s);
  ctx.lineTo(headX - 4.4 * s, headY - 12.8 * s);
  ctx.lineTo(headX + 0.2 * s, headY - 7.5 * s);
  ctx.closePath();
  ctx.stroke();

  ctx.beginPath();
  ctx.moveTo(headX + 2.4 * s, headY - 7.7 * s);
  ctx.lineTo(headX + 6.9 * s, headY - 12.3 * s);
  ctx.lineTo(headX + 7.3 * s, headY - 4.8 * s);
  ctx.closePath();
  ctx.stroke();

  // face
  ctx.fillStyle = `rgba(${PHOS_BRIGHT}, 0.92)`;
  if (blink) {
    ctx.beginPath();
    ctx.moveTo(headX + 1.2 * s, headY - 1.2 * s);
    ctx.lineTo(headX + 4.3 * s, headY - 1.2 * s);
    ctx.moveTo(headX + 5.3 * s, headY - 1.2 * s);
    ctx.lineTo(headX + 7.5 * s, headY - 1.2 * s);
    ctx.strokeStyle = `rgba(${PHOS_BRIGHT}, 0.92)`;
    ctx.lineWidth = 1.1 * s;
    ctx.stroke();
  } else {
    ctx.beginPath();
    ctx.arc(headX + 2.7 * s, headY - 1.3 * s, 0.95 * s, 0, Math.PI * 2);
    ctx.arc(headX + 6.2 * s, headY - 1.3 * s, 0.95 * s, 0, Math.PI * 2);
    ctx.fill();
  }

  // nose + whiskers
  ctx.strokeStyle = PHOS_MID;
  ctx.lineWidth = 1;
  ctx.beginPath();
  ctx.moveTo(headX + 4.5 * s, headY + 1.2 * s);
  ctx.lineTo(headX + 5.7 * s, headY + 2.1 * s);
  ctx.lineTo(headX + 4.5 * s, headY + 2.8 * s);
  ctx.stroke();

  ctx.strokeStyle = "rgba(166, 255, 138, 0.28)";
  ctx.beginPath();
  ctx.moveTo(headX + 6.3 * s, headY + 2.2 * s);
  ctx.lineTo(headX + 13.5 * s, headY + 0.6 * s);
  ctx.moveTo(headX + 6.3 * s, headY + 3.1 * s);
  ctx.lineTo(headX + 13.8 * s, headY + 3.8 * s);
  ctx.stroke();

  ctx.restore();
}

function loop(now) {
  if (state) updateHud(serverNow());
  drawChart(now);
  requestAnimationFrame(loop);
}

window.addEventListener("resize", resize);
resize();
refresh();
requestAnimationFrame(loop);

// pause polling when the tab is hidden; refresh immediately on return.
document.addEventListener("visibilitychange", () => {
  if (!document.hidden) refresh();
});
