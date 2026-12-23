// Provider prose cannot prove success. Never forward it into a report.
export const noticeStages = Object.freeze([
  "query.noticeCount","query.noticeRecord","query.noticeFields","query.noticeCode",
  "query.noticeType","query.noticeMessage","query.noticeSize","query.noticePrivacy",
  "query.noticeWarning"
]);

export function validateNotices(list, mark, privacy, codeTokens) {
  function requireAt(stage, ok) {
    mark(stage);
    if (!ok) throw Error(stage);
  }
  requireAt("query.noticeCount",list.length<=8);
  for (const item of list) {
    requireAt("query.noticeRecord",item!==null && typeof item==="object" && !Array.isArray(item));
    requireAt("query.noticeFields",Object.keys(item).every(k=>["message","code","type"].includes(k)));
    requireAt("query.noticeCode",!Object.hasOwn(item,"code") ||
      Number.isSafeInteger(item.code) && item.code>=0 && codeTokens.get(item)===String(item.code));
    requireAt("query.noticeType",!Object.hasOwn(item,"type") || item.type==="info");
    requireAt("query.noticeMessage",typeof item.message==="string" && item.message.replace(/[\p{Cc}\p{Cf}]/gu,"").trim().length>0);
    requireAt("query.noticeSize",item.message.length<=256);
    mark("query.noticePrivacy");
    privacy(item.message);
    const normalized=item.message.normalize("NFKC").replace(/\p{Cf}/gu,"");
    if(normalized!==item.message) privacy(normalized);
    requireAt("query.noticePrivacy",!/\bcfat_|(?:^|\s)(?:pin|password|secret|token|credentials?|diagnostics?|payload)\s*[:=]/i.test(normalized));
    // Keep explicit warnings as a veto. Never require an English success phrase.
    const text=normalized.toLowerCase();
    requireAt("query.noticeWarning",!/\b(?:warning|error|failed|failure|partial|incomplete|sampled|truncated|timeout|timed out|rate limited)\b/.test(text));
  }
}
