const rowsEl = document.getElementById("readingRows");
const refreshBtn = document.getElementById("refreshBtn");
const canvas = document.getElementById("energyChart");
const ctx = canvas.getContext("2d");

async function getJson(path) {
  const res = await fetch(`${window.API_URL}${path}`);
  if (!res.ok) throw new Error("API isteği başarısız oldu");
  return res.json();
}

function fmt(value, suffix = "") {
  if (value === undefined || value === null || value === "") return "-";
  return `${value}${suffix}`;
}

function drawChart(readings) {
  ctx.clearRect(0, 0, canvas.width, canvas.height);
  const data = readings.slice(0, 12).reverse();
  const values = data.map(x => Number(x.power_kw || 0));
  const max = Math.max(...values, 1);
  const padding = 42;
  const w = canvas.width - padding * 2;
  const h = canvas.height - padding * 2;
  const step = data.length > 1 ? w / (data.length - 1) : w;

  ctx.beginPath();
  ctx.moveTo(padding, padding);
  ctx.lineTo(padding, canvas.height - padding);
  ctx.lineTo(canvas.width - padding, canvas.height - padding);
  ctx.stroke();

  ctx.beginPath();
  data.forEach((item, i) => {
    const x = padding + i * step;
    const y = canvas.height - padding - (Number(item.power_kw || 0) / max) * h;
    if (i === 0) ctx.moveTo(x, y);
    else ctx.lineTo(x, y);
  });
  ctx.lineWidth = 3;
  ctx.stroke();

  data.forEach((item, i) => {
    const x = padding + i * step;
    const y = canvas.height - padding - (Number(item.power_kw || 0) / max) * h;
    ctx.beginPath();
    ctx.arc(x, y, 5, 0, Math.PI * 2);
    ctx.fill();
    ctx.fillText(`${item.power_kw} kW`, x - 18, y - 10);
  });
}

function renderRows(readings) {
  if (!readings.length) {
    rowsEl.innerHTML = `<tr><td colspan="6">Henüz veri yok. Simülatörü çalıştırınca burada görünecek.</td></tr>`;
    return;
  }

  rowsEl.innerHTML = readings.map(item => `
    <tr>
      <td>${fmt(item.timestamp)}</td>
      <td>${fmt(item.device_id)}</td>
      <td>${fmt(item.location)}</td>
      <td>${fmt(item.power_kw, " kW")}</td>
      <td>${fmt(item.consumption_kwh, " kWh")}</td>
      <td><span class="status">${fmt(item.status)}</span></td>
    </tr>
  `).join("");
}

async function loadDashboard() {
  try {
    refreshBtn.disabled = true;
    const [stats, readingsData] = await Promise.all([
      getJson("/stats"),
      getJson("/readings")
    ]);

    document.getElementById("count").textContent = stats.count;
    document.getElementById("totalKwh").textContent = `${stats.total_kwh} kWh`;
    document.getElementById("avgPower").textContent = `${stats.average_power_kw} kW`;
    document.getElementById("latestStatus").textContent = stats.latest_status;

    const readings = readingsData.readings || [];
    renderRows(readings);
    drawChart(readings);
  } catch (err) {
    rowsEl.innerHTML = `<tr><td colspan="6"><div class="error">Veri alınamadı: ${err.message}</div></td></tr>`;
  } finally {
    refreshBtn.disabled = false;
  }
}

refreshBtn.addEventListener("click", loadDashboard);
loadDashboard();
setInterval(loadDashboard, 15000);
