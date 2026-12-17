// Offline consistency check for the exact signed bytes produced by WsprryPi.
// Publication and the producer's SemVer/release checks remain separate.
import {verify} from "node:crypto";
import {requireThat} from "../src/contract.mjs";

function parse(bytes, limit, fields) {
  requireThat(Buffer.isBuffer(bytes) && bytes.length <= limit);
  const item = JSON.parse(bytes.toString("utf8"));
  // Match the publisher's indented ASCII JSON. This also rejects duplicate keys.
  const canonical = JSON.stringify(item, null, 2).replace(/[\u007f-\uffff]/g,
    c => "\\u" + c.charCodeAt(0).toString(16).padStart(4,"0")) + "\n";
  requireThat(Buffer.from(canonical).equals(bytes));
  requireThat(Object.keys(item).sort().join() === fields.sort().join() && item.schema_version === 1);
  return item;
}

export function policyBindings(raw, envelope, trust, now, previous) {
  const sig = parse(envelope,2048,["schema_version","algorithm","key_id","signature"]);
  requireThat(sig.algorithm === "Ed25519" && sig.key_id === trust.keyID &&
    trust.publicKey.type === "public" && trust.publicKey.asymmetricKeyType === "ed25519");
  const bytes = Buffer.from(sig.signature,"base64url");
  requireThat(bytes.length === 64 && bytes.toString("base64url") === sig.signature &&
    verify(null,raw,trust.publicKey,bytes));
  const active = trust.mode === "beta";
  requireThat(active || trust.mode === "disabled");
  const fields = ["schema_version","project_id","generation","published_at","expires_at","status",
    "minimum_client_protocol","minimum_upload_version","release_url","user_message","bundle_encryption_key_id"];
  if (active) fields.push("issue_upload_origin");
  const policy = parse(raw,16384,fields);
  requireThat(policy.project_id === "wsprrypi" && policy.bundle_encryption_key_id === trust.bundleID &&
    Number.isSafeInteger(previous) && previous >= 0 && Number.isSafeInteger(policy.generation) &&
    policy.generation > previous && policy.minimum_client_protocol === (active ? 2 : 1) &&
    policy.status === (active ? "active" : "disabled") &&
    (!active || policy.issue_upload_origin === "https://support.wsprrypi.net") &&
    typeof trust.baseline === "string" && trust.baseline.length > 0 && policy.minimum_upload_version === trust.baseline);
  const stamp = value => {
    const time = Date.parse(value);
    requireThat(new Date(time).toISOString().replace(".000Z","Z") === value);
    return time;
  };
  const expires = stamp(policy.expires_at);
  requireThat(stamp(policy.published_at) <= now && now < expires);
  return {MODE:trust.mode,CLIENT_PROTOCOL:"2",POLICY_GENERATION:String(policy.generation),
    POLICY_EXPIRES:String(expires)};
}
