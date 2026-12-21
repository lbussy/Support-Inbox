// Loaded by the offline configuration only. Use the old Screen implementation
// to construct real predecessor tables and exercise the old stop operation.
import {Screen as Previous} from "./previous.mjs";
import {Screen as R10} from "./r10.mjs";
export function seed(ctx,env){
 const old=new Previous(ctx,{...env,PHASE:"E",START:"1797784723000"});
 old.add("E",3);
 old.sql.exec("INSERT INTO screen VALUES('start',1797784723000)");
 old.halt("E");
 const next=new R10(ctx,{...env,PHASE:"E",START:"1797792113000"});
 next.sql.exec("INSERT INTO screen VALUES('r7.start',1797792113000)");
 next.add("E",1);
 next.halt("E");
 return next;
}
