/** Example-local pause policy: tab restoration must not override manual pause. */

/**
 * Forward real browser events while combining manual pause and tab visibility
 * in the hidden property read by the lifecycle adapter.
 */
export function createExampleVisibility(document){
  let paused=false;
  return {get paused(){return paused;},set paused(value){paused=Boolean(value);},document:{
    get hidden(){return paused||document.hidden;},
    addEventListener:(...args)=>document.addEventListener(...args),
    removeEventListener:(...args)=>document.removeEventListener(...args),
  }};
}
