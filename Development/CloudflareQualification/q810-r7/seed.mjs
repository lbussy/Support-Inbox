// Loaded by the offline configuration only. Use the old Screen implementation
// to construct real predecessor tables and exercise the old stop operation.
import {Screen as Previous} from "./previous.mjs";
export function seed(ctx,env){
 const old=new Previous(ctx,{...env,PHASE:"E",START:"1797784723000"});
 old.add("E",3);
 old.sql.exec("INSERT INTO screen VALUES('start',1797784723000)");
 old.halt("E");
 return old;
}
