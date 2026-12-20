// SPDX-License-Identifier: MIT
// Adapted from WsprryPi. See ../../../Development/Qualification/LICENSE-WsprryPi.md
import { DurableObject } from "cloudflare:workers";

import { acceptGeneration, configured, currentGrant, operation, reserve, transition } from "./invitations.mjs";

export class Inbox extends DurableObject {
  // Keep RPC positions compatible with in-flight calls during deployment.
  reserve(issue, limit, dailyLimit, beta, generation, deadline) {
    return this.ctx.storage.transactionSync(() =>
      (beta === undefined || (deadline > Date.now() && acceptGeneration(this.ctx.storage.sql, generation))) &&
      reserve(this.ctx.storage.sql, issue, limit, beta === undefined ? dailyLimit : undefined, Date.now()));
  }

  current(generation, deadline) {
    return currentGrant(this.ctx.storage.sql, generation, deadline, Date.now());
  }

  invitation(op, _daily, _budget, generation, deadline) {
    return this.ctx.storage.transactionSync(() =>
      transition(this.ctx.storage.sql, op, Date.now(), generation, deadline));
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

// Option B is an exact byte sequence, not a JSON value to normalize.
const issueDeclaration = new TextEncoder().encode('{"client_protocol":2}');

async function compatibleIssueRequest(request) {
  const length = request.headers.get("content-length");
  if (!request.body) return false;
  const reader = request.body.getReader();
  let offset = 0;
  try {
    if (request.headers.get("content-type")?.toLowerCase() !== "application/json" ||
        request.headers.has("content-encoding") ||
        (length !== null && length !== String(issueDeclaration.length))) {
      await reader.cancel();
      return false;
    }
    for (;;) {
      const { done, value } = await reader.read();
      if (done) return offset === issueDeclaration.length;
      if (value.length > issueDeclaration.length - offset ||
          !value.every((byte, index) => byte === issueDeclaration[offset + index])) {
        await reader.cancel();
        return false;
      }
      offset += value.length;
    }
  } catch {
    return false;
  }
}

async function writer(env) {
  if (env.MODE === "qualification" && env.WRITER) return env.WRITER;
  if (env.MODE !== "beta" || !env.DROPBOX_APP_KEY || !env.DROPBOX_REFRESH_TOKEN) {
    throw new Error("Missing app-folder authorization");
  }
  const auth = await dropboxJson("https://api.dropboxapi.com/oauth2/token", {
    method: "POST",
    body: new URLSearchParams({
      grant_type: "refresh_token", client_id: env.DROPBOX_APP_KEY,
      refresh_token: env.DROPBOX_REFRESH_TOKEN,
    }),
  });
  if (!auth.access_token) throw new Error("Missing access token");
  return auth.access_token;
}

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    const match = /^\/v1\/issues\/([1-9][0-9]{0,9})\/uploads$/.exec(url.pathname);
    const action = /^\/v1\/invitations\/(create|status|revoke|redeem)$/.exec(url.pathname)?.[1];
    if ((!match && !action) || url.search || url.origin !== "https://support.wsprrypi.net") return reply(404, "Unknown route");
    if (request.method !== "POST") return reply(405, "POST required");
    const test = env.MODE === "qualification";
    // Readback and revocation may continue during shutdown with the dedicated
    // bindings. Neither action can reserve a slot or reach Dropbox.
    const maintenance = env.MODE === "disabled" && ["status","revoke"].includes(action);
    if (!test && env.MODE !== "beta" && !maintenance) return reply(403, "Closed");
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
      const daily = test ? Number(env.DAILY_LIMIT) : undefined;
      if (test && (!Number.isSafeInteger(daily) || daily < 1 || daily > 1000)) return reply(503,"Invalid quota");
      const quotas = env.INBOX.get(env.INBOX.idFromName(test ? "direct-qualification" : "direct-beta"));
      const upgraded = !test;
      if (upgraded && !configured(env)) return reply(503,"Policy unavailable");
      const generation = Number(env.POLICY_GENERATION);
      const deadline = Number(env.POLICY_EXPIRES);
      if (upgraded && !maintenance && deadline <= Date.now()) return reply(403,"Closed");
      if (upgraded && !maintenance && (!env.DROPBOX_APP_KEY || !env.DROPBOX_REFRESH_TOKEN))
        return reply(503,"Unavailable");
      let stem, expires;
      if (action) {
        if (!upgraded || origin !== null) return reply(403,"Closed");
        const input = await operation(request, env, action);
        if (!input) return reply(403,"Denied");
        const {pin, ...op} = input;
        const result = await quotas.invitation(op, undefined, undefined, generation, deadline);
        if (result.status >= 400) return reply(result.status,"Denied");
        if (action !== "redeem") {
          return Response.json({...result.data, pin}, {status:result.status,headers:{"Cache-Control":"no-store"}});
        }
        stem = "anonymous-" + result.stem;
        expires = result.expires;
      } else {
        if (!await compatibleIssueRequest(request)) return reply(400, "Issue protocol 2 required");
        const issue = match[1];
        const policy = env.OPEN_ISSUES?.[issue];
        expires = Date.parse(policy?.expires);
        if (!Number.isFinite(expires) || expires <= Date.now()) return reply(403,"Issue closed");
        if (!Number.isSafeInteger(policy.limit) || policy.limit < 1 || policy.limit > 1000)
          return reply(503,"Invalid quota");
        if (!await quotas.reserve(issue, policy.limit, daily, test ? undefined : true, generation, deadline)) return reply(429,"Upload allowance exhausted");
        stem = issue + "-" + crypto.randomUUID();
      }
      // Both provider operations can span a deadline or a signed policy change.
      // After consumption, leave the charge intact and report uncertainty.
      const cutoff = test ? expires : Math.min(deadline, expires);
      const current = async () => (test || await quotas.current(generation, cutoff)) && Date.now() < cutoff;
      const token = await writer(env);
      if (!await current()) return reply(503, "Issuer unavailable");
      const folder = test ? "/_Qualification/Incoming/" : "/Incoming/";
      const prefix = folder + stem;
      const [bundle, receipt] = await Promise.all([
        uploadLink(token, prefix + ".tar.gz.age"),
        uploadLink(token, prefix + ".receipt.json"),
      ]);
      if (bundle === receipt || !await current()) return reply(503, "Issuer unavailable");
      const headers = new Headers({ "Cache-Control": "no-store", Vary: "Origin" });
      if (origin !== null) headers.set("Access-Control-Allow-Origin", origin);
      return Response.json({ bundle, receipt }, { headers });
    } catch {
      return reply(503, "Issuer unavailable. Contact the maintainer.");
    }
  },
};
