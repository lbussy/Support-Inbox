// SPDX-License-Identifier: MIT
// Adapted from WsprryPi. See ../../../Development/Qualification/LICENSE-WsprryPi.md
import { DurableObject } from "cloudflare:workers";

export class Inbox extends DurableObject {
  reserve(issue, limit, dailyLimit, day) {
    const sql = this.ctx.storage.sql;
    return this.ctx.storage.transactionSync(() => {
      sql.exec("CREATE TABLE IF NOT EXISTS counts (name TEXT PRIMARY KEY, used INTEGER NOT NULL)");
      sql.exec("DELETE FROM counts WHERE name LIKE 'day:%' AND name <> ?", day);
      const keys = [[issue, limit], [day, dailyLimit]];
      for (const [key, max] of keys) {
        const row = sql.exec("SELECT used FROM counts WHERE name = ?", key).toArray()[0];
        if ((row?.used ?? 0) >= max) return false;
      }
      for (const [key] of keys) {
        sql.exec("INSERT INTO counts VALUES (?, 1) ON CONFLICT(name) DO UPDATE SET used = used + 1", key);
      }
      return true;
    });
  }
}

async function dropboxJson(url, options) {
  const response = await fetch(url, { ...options, redirect: "manual", signal: AbortSignal.timeout(12000) });
  if (!response.ok) throw new Error("Dropbox request failed");
  return response.json();
}

async function uploadLink(token, path) {
  const data = await dropboxJson("https://api.dropboxapi.com/2/files/get_temporary_upload_link", {
    method: "POST",
    headers: { Authorization: "Bearer " + token, "Content-Type": "application/json" },
    body: JSON.stringify({
      duration: 1800,
      commit_info: { path, mode: "add", autorename: false, strict_conflict: true },
    }),
  });
  if (typeof data.link !== "string" || !data.link.startsWith("https://content.dropboxapi.com/apitul/")) {
    throw new Error("Unexpected upload destination");
  }
  return data.link;
}

// Preserve the deployed SQLite class. Use a separate named instance for the original issuer quotas.
const reply = (status, message) => new Response(message, { status, headers: { "Cache-Control": "no-store" } });

async function writer(env) {
  if (env.WRITER) return env.WRITER;
  if (env.MODE !== "beta" || !env.DROPBOX_APP_KEY || !env.DROPBOX_APP_SECRET || !env.DROPBOX_REFRESH_TOKEN) {
    throw new Error("Missing app-folder authorization");
  }
  const auth = await dropboxJson("https://api.dropboxapi.com/oauth2/token", {
    method: "POST",
    body: new URLSearchParams({
      grant_type: "refresh_token", client_id: env.DROPBOX_APP_KEY,
      client_secret: env.DROPBOX_APP_SECRET, refresh_token: env.DROPBOX_REFRESH_TOKEN,
    }),
  });
  if (!auth.access_token) throw new Error("Missing access token");
  return auth.access_token;
}

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    const match = /^\/v1\/issues\/([1-9][0-9]{0,9})\/uploads$/.exec(url.pathname);
    if (!match || url.search || url.origin !== "https://support.wsprrypi.net") return reply(404, "Unknown route");
    if (request.method !== "POST") return reply(405, "POST required");
    const test = env.MODE === "qualification";
    if (!test && env.MODE !== "beta") return reply(403, "Closed");
    if (test && (!/^[a-f0-9]{64}$/.test(env.ACCESS) ||
        request.headers.get("Authorization") !== "Bearer " + env.ACCESS)) return reply(403, "Closed");
    // SSH sends no Origin. Browser requests must come from an explicitly
    // enrolled secure console. This is CORS policy, never reporter identity.
    const origin = request.headers.get("Origin");
    if (origin !== null && (test || !origin.startsWith("https://") ||
        !Array.isArray(env.BROWSER_ORIGINS) || !env.BROWSER_ORIGINS.includes(origin))) {
      return reply(403, "Closed");
    }
    try {
      const issue = match[1];
      const policy = env.OPEN_ISSUES?.[issue];
      const expires = Date.parse(policy?.expires);
      if (!Number.isFinite(expires) || expires <= Date.now()) return reply(403, "Issue closed");
      if (request.body) {
        const reader = request.body.getReader();
        if (!(await reader.read()).done) {
          await reader.cancel();
          return reply(400, "Empty request required");
        }
      }
      const daily = Number(env.DAILY_LIMIT);
      if (![daily, policy.limit].every(n => Number.isSafeInteger(n) && n > 0 && n <= 1000)) {
        return reply(503, "Invalid quota");
      }
      const quotas = env.INBOX.get(env.INBOX.idFromName("direct-" + env.MODE));
      const day = "day:" + new Date().toISOString().slice(0, 10);
      if (!await quotas.reserve("issue:" + issue, policy.limit, daily, day)) {
        return reply(429, "Upload allowance exhausted");
      }
      const token = await writer(env);
      if (expires <= Date.now()) return reply(403, "Issue closed");
      const folder = test ? "/_Qualification/Incoming/" : "/Incoming/";
      const prefix = folder + issue + "-" + crypto.randomUUID();
      const [bundle, receipt] = await Promise.all([
        uploadLink(token, prefix + ".tar.gz.age"),
        uploadLink(token, prefix + ".receipt.json"),
      ]);
      if (bundle === receipt) throw new Error("Duplicate destination");
      const headers = new Headers({ "Cache-Control": "no-store", Vary: "Origin" });
      if (origin !== null) headers.set("Access-Control-Allow-Origin", origin);
      return Response.json({ bundle, receipt }, { headers });
    } catch {
      return reply(503, "Issuer unavailable. Contact the maintainer.");
    }
  },
};
