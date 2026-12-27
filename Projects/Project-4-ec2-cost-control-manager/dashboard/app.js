"use strict";

let dashboardData = null;

function safe(value) {
  return String(value ?? "Not available").replace(/[&<>"']/g, char => ({
    "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;"
  })[char]);
}

function parseDate(value) {
  if (!value) return null;
  const date = new Date(value);
  return Number.isNaN(date.getTime()) ? null : date;
}

function remaining(value) {
  const date = parseDate(value);
  if (!date) return "Not scheduled";
  const seconds = Math.max(0, Math.floor((date.getTime() - Date.now()) / 1000));
  const days = Math.floor(seconds / 86400);
  const hours = Math.floor((seconds % 86400) / 3600);
  const minutes = Math.floor((seconds % 3600) / 60);
  const secs = seconds % 60;
  return `${days}d ${hours}h ${minutes}m ${secs}s`;
}

function statusClass(value) {
  const status = String(value || "").toLowerCase();
  if (status.includes("running")) return "running";
  if (status.includes("stopped")) return "stopped";
  if (status.includes("destroyed")) return "destroyed";
  if (status.includes("pending")) return "pending";
  if (status.includes("waiting")) return "waiting";
  if (status.includes("scheduled")) return "scheduled";
  return "";
}

function field(label, value, extraClass = "") {
  return `<div class="detail"><span>${safe(label)}</span><strong class="${extraClass}">${safe(value)}</strong></div>`;
}

function renderEnvironment(env) {
  const expiry = env.expires_at || env.ExpiresAt || "Not available";
  const actionTime = env.scheduled_action_time || env.next_action_at || "Not scheduled";
  const status = env.status || env.current_state || "Unknown";
  const countdown = env.countdown_target || actionTime;

  return `
    <article class="environment-card">
      <div class="card-top">
        <h3>${safe(env.environment || env.name)}</h3>
        <span class="status ${statusClass(status)}">${safe(status)}</span>
      </div>
      <div class="details">
        ${field("Instance ID", env.instance_id)}
        ${field("Current state", env.current_state || env.state)}
        ${field("Schedule", env.schedule)}
        ${field("Start time", env.start_at)}
        ${field("Stop time", env.stop_at)}
        ${field("Next action", env.next_action)}
        ${field("Scheduled action time", actionTime)}
        ${field("Time remaining", remaining(countdown), "countdown")}
        ${field("ExpiresAt", expiry)}
        ${field("Destruction status", env.destruction_status)}
        ${field("Last action result", env.last_action_result)}
        ${field("Workspace", env.workspace)}
      </div>
    </article>`;
}

function render() {
  if (!dashboardData) return;

  const environments = Array.isArray(dashboardData.environments)
    ? dashboardData.environments : [];

  document.getElementById("current-time").textContent =
    new Date().toLocaleString("en-GB", { timeZone: dashboardData.timezone || "Asia/Karachi" });

  document.getElementById("timezone").textContent =
    `Timezone: ${dashboardData.timezone || "Not available"}`;

  document.getElementById("total-count").textContent = environments.length;
  document.getElementById("running-count").textContent =
    environments.filter(e => String(e.current_state || e.state).toLowerCase() === "running").length;
  document.getElementById("stopped-count").textContent =
    environments.filter(e => String(e.current_state || e.state).toLowerCase() === "stopped").length;
  const history = Array.isArray(dashboardData.destroyed_history)
    ? dashboardData.destroyed_history : [];

  document.getElementById("destroyed-count").textContent =
    history.length + environments.filter(
      e => String(e.status || "").toLowerCase().includes("destroyed")
    ).length;

  document.getElementById("environment-grid").innerHTML = environments.length
    ? environments.map(renderEnvironment).join("")
    : '<p class="loading">No environment records are currently available.</p>';

  document.getElementById("refresh-time").textContent =
    `Last refresh: ${dashboardData.last_refresh || "Not available"}`;

  const action = dashboardData.last_action;
  document.getElementById("last-action").textContent = action
    ? `${action.timestamp || ""} | ${action.action || ""} | ${action.environment || ""} | ${action.result || ""}`
    : "No action recorded yet.";

  document.getElementById("destroyed-history").textContent = history.length
    ? history.map(item =>
        `${item.environment || "Unknown"} | ${item.instance_id || "ID unavailable"} | ${item.destroyed_at || "Time unavailable"} | ${item.result || "Recorded"}`
      ).join("   •   ")
    : "No destroyed environments recorded.";
}

async function refreshDashboard() {
  try {
    const response = await fetch(`data/status.json?t=${Date.now()}`, { cache: "no-store" });
    if (!response.ok) throw new Error(`HTTP ${response.status}`);
    dashboardData = await response.json();
    render();
  } catch (error) {
    document.getElementById("environment-grid").innerHTML =
      `<p class="loading">Status data is not available yet. ${safe(error.message)}</p>`;
  }
}

refreshDashboard();
setInterval(refreshDashboard, 30000);
setInterval(() => {
  if (dashboardData) render();
}, 1000);
