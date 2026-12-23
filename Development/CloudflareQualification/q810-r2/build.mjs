import {readFileSync as read,writeFileSync as write} from "node:fs";
import {createHash} from "node:crypto";
import assert from "node:assert/strict";
const digest=path=>createHash("sha256").update(read(path)).digest("hex");
assert.equal(digest("direct.mjs"),"3438631999900e4b9384c14b4aa18543bde4aecd4ed22b6d4410808744e38667");
assert.equal(digest("invitations.mjs"),"8f299c2aca304814505594195ef1018b0f8ecf0da7412804fe5b07e2cc655255");
const raw=read("direct.mjs","utf8");
assert.equal(raw.match(/\bfetch\(/g).length,3);
write("fixture.mjs",raw.replace("export class Inbox","export function factory(fetch){\nclass Inbox")
 .replace("export default {","const handler = {")+"\nreturn {handler,Inbox};\n}\n");

