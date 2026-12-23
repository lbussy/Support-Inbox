// One propagation allowance after route enablement. No network polling.
// Check the supervisor's stop signal and phase deadline throughout.
export async function settle(guard,delay){
 for(let i=0;i<10;i++){guard();await delay(1000)}
 guard();
}
