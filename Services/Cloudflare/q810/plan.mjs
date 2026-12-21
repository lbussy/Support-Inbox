export const ops = {
  malformed:400, closed:403, pr:403, outage:503, stale:503, race:200, repeat:429,
  create1:201,create2:201,create3:201,create4:201,create5:201,create6:409,revoke:200,status:200,
  followup:200,replay:403,private:200,partial:503,spent:200,shutdown:503,recovery:201,
  history:200,next:200,wrongRole:403
};
export const check = x=>{if(!x)throw Error("Q810 rejected")};
export const repo="https://api.github.com/repos/WsprryPi/WsprryPi";
export const host=/^si-q810-r1\.[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.workers\.dev$/;
export const id=n=>"00000000-0000-4000-8000-00000000000"+n;
export function valid(e){
 const keys=[e.DRIVER,e.STOP,e.ADMIN,e.READER,e.KEY], ids=[e.OPEN,e.CLOSED,e.PR];
 return host.test(e.HOST) && ["E","F"].includes(e.PHASE) && /^\d{13}$/.test(e.START) &&
 keys.every(k=>typeof k==="string" && /^[0-9a-f]{64}$/.test(k)) && new Set(keys).size===5 &&
 ids.every(i=>/^[1-9]\d{0,9}$/.test(i)) && new Set(ids).size===3 &&
 Object.keys(e).every(k=>"SCREEN HOST PHASE START DRIVER STOP ADMIN READER KEY OPEN CLOSED PR".split(" ").includes(k));
}
export function within(e){
 const t=Date.now()-Number(e.START);
 return t>=0 && t<(e.PHASE==="E"?120:210)*60000;
}
