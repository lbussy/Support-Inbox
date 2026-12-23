let reads=0,other=0,released=false;
const repo="https://api.github.com/repos/WsprryPi/WsprryPi";
export default {async fetch(r){
 if(r.url==="https://counts.invalid/start"){return Response.json(reads===1)}
 if(r.url==="https://counts.invalid/resume"){released=true;return Response.json(true)}
 if(r.url==="https://counts.invalid/")return Response.json({reads,other});
 const number=Number(r.url.split("/").pop());
 if(r.method!=="GET"||![101,102,103].includes(number)||r.url!==repo+"/issues/"+number||r.headers.has("Authorization")){
   other++;return new Response(null,{status:403});
 }
 reads++;if(reads===1){for(let i=0;i<100&&!released;i++) await new Promise(r=>setTimeout(r,2));if(!released)other++;}
 return Response.json({number,id:number,url:r.url,repository_url:repo,state:number===102?"closed":"open",
   ...(number===103?{pull_request:{}}:{})});
}};
