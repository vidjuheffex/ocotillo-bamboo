/** Example-local pause policy: tab restoration must not override manual pause. */
export function createExampleVisibility(document){
  let paused=false;
  return {get paused(){return paused;},set paused(value){paused=Boolean(value);},document:{
    get hidden(){return paused||document.hidden;},
    addEventListener:(...args)=>document.addEventListener(...args),
    removeEventListener:(...args)=>document.removeEventListener(...args),
  }};
}
