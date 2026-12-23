export async function propagate(guard,delay){
  for(let i=0;i<3;i++){
    guard();
    await delay(1000);
  }
  guard();
}
