// Local policy models only. No network, browser, credentials, or real posting.
import { createHash, randomBytes } from "node:crypto";

const digest = s => createHash("sha256").update(s).digest("hex");
const nonce = () => randomBytes(32).toString("hex");
const issue = /^https:\/\/github\.com\/WsprryPi\/WsprryPi\/issues\/[1-9]\d{0,9}$/;

// One short-lived exchange per synthetic SSH submission. The phone gets only
// the public pairing reference. Polling requires the independent client secret.
export function pairing(descriptor, now=Date.now) {
  const reference=nonce(), secret=nonce(), owner=digest(secret);
  const expires=now()+300000, binding=digest(reference+digest(descriptor));
  let next=now(), polls=0, ready=false, ended=false;
  const live=()=>!ended && now()<expires;
  return {
    reference,secret,binding,
    verify(result) {
      if(!live() || ready || result.success!==true || result.action!=="intake" ||
         result.hostname!=="lab.invalid" || result.cdata!==binding ||
         !(result.at<=now() && result.at>=expires-300000)) return false;
      ready=true;
      return true;
    },
    poll(key) {
      if(digest(key)!==owner || !live() || now()<next || polls>=30) return "refused";
      next=now()+5000;
      polls++;
      if(!ready) return "pending";
      ended=true;
      return "verified";
    },
    cancel(key) { if(digest(key)===owner) ended=true; }
  };
}

export function correlation(caseId, existing=null) {
  if(!/^[0-9A-HJKMNP-TV-Z]{4}(-[0-9A-HJKMNP-TV-Z]{4}){2}$/.test(caseId) ||
     (existing!==null && !issue.test(existing))) throw Error("Invalid context");
  const note="Support case "+caseId;
  let target=existing, checks=0, state="pending", sent=false;
  return {
    // The caller models a durable transfer record, never a client assertion.
    review(verified,kind) {
      if(!verified) return null;
      if(kind==="private") {state="private";return {state};}
      if(kind==="new" && !target) return {url:"https://github.com/WsprryPi/WsprryPi/issues/new?body="+encodeURIComponent(note)};
      return kind==="existing" && target ? {target,note}:null;
    },
    observe(verified,record) {
      if(!verified || state==="private" || ++checks>4) return "refused";
      if(!record || !issue.test(record.url) || (target && record.url!==target) ||
         !record.open || record.pull_request || record.text!==note) return state="pending";
      target=record.url;
      return state="observed";
    },
    notify(verified,mock) {
      if(!verified || !target || state!=="pending" || sent) return false;
      sent=true; // reconcile an unknown outcome before considering any repost
      mock(target,note);
      return true;
    }
  };
}
