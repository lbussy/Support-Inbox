import {ops,check,id} from "./plan.mjs";

export async function exercise(screen,op,send,number,env,paths,github){
 const issue=()=>send("issues/"+number+"/uploads",'{"client_protocol":2}');
 const invite=(action,data,key)=>send("invitations/"+action,JSON.stringify(data),key);
 let response,invitation=null;
 if(op==="race"){
  const pair=await Promise.all([issue(),issue()]);
  check(pair.map(r=>r.status).sort().join()==="200,429");
  response=pair.find(r=>r.ok);
 }else if(["closed","pr","repeat"].includes(op)){
  response=await issue();
  check(github());
 }else if(op==="create1"||op==="create2"){
  const n=op==="create1"?1:2;
  response=await invite("create",{id:id(n)},env.PIN_ADMIN);
  check(response.status===201);
  const data=await response.json();
  check(data.id===id(n)&&/^\d{6}$/.test(data.pin));
  await screen.seal(n,data.pin);
 }else{
  check(["followup","replay","private"].includes(op));
  const n=op==="private"?2:1;
  const case_id="ABCD-0123-456"+n,artifact_id=String(n).repeat(32);
  response=await invite("redeem",{pin:await screen.seal(n),case_id,artifact_id});
  invitation=id(n);
  const row=screen.sql.exec("SELECT state,case_id,artifact_id FROM invitations WHERE id=?",invitation).one();
  check(row.state==="consumed"&&row.case_id===case_id&&row.artifact_id===artifact_id);
 }
 check(response.status===ops[op]);
 const granted=["race","followup","private"].includes(op);
 check(paths.length===(granted?2:0));
 if(granted){
  const row=invitation
    ?screen.sql.exec("SELECT g.stem FROM grants g JOIN invitations i ON g.invitation=i.id WHERE i.id=? AND g.github IS NULL AND g.stem='anonymous-'||i.stem",invitation).one()
    :screen.sql.exec("SELECT stem FROM grants WHERE github=? AND invitation IS NULL",github()).one();
  if(!invitation)check(row.stem.startsWith(number+"-"));
  const linkFor=suffix=>{
   const path="/Incoming/"+row.stem+suffix;
   check(paths.includes(path));
   return "https://content.dropboxapi.com/apitul/dummy-"+encodeURIComponent(path);
  };
  const data=await response.json();
  check(Object.keys(data).sort().join()==="bundle,receipt"&&
    data.bundle===linkFor(".tar.gz.age")&&data.receipt===linkFor(".receipt.json"));
 }
}
