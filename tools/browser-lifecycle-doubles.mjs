/** Recording protocol doubles only. Never wrap/mutate a real document or issue
 * browser permission/device requests. Shared by deterministic and transport tests. */
export const deferred=()=>{let resolve,reject;const promise=new Promise((a,b)=>{resolve=a;reject=b;});return {promise,resolve,reject};};
export function target(extra={}) {
  const listeners=new Map();
  return {...extra,listeners,addEventListener(n,f){if(!listeners.has(n))listeners.set(n,new Set());listeners.get(n).add(f);},
    removeEventListener(n,f){listeners.get(n)?.delete(f);},
    emit(n,e={}){for(const f of [...listeners.get(n)||[]])f(e);},
    count(){return [...listeners.values()].reduce((n,s)=>n+s.size,0);}};
}
export function protocolDoubles() {
  const events=[],view=target({navigator:{userActivation:{isActive:true}}});
  const decodeJob=deferred();
  let pointerJob=deferred(),fullscreenJob=deferred(),resumeJob=deferred();
  const document=target({hidden:false,defaultView:view,hasFocus:()=>true,fullscreenEnabled:true,pointerLockElement:null,fullscreenElement:null});
  const element={ownerDocument:document,isConnected:true,getRootNode:()=>document,requestFullscreen(){events.push('fullscreen-request');return fullscreenJob.promise;}};
  const canvas={ownerDocument:document,isConnected:true,requestPointerLock(){events.push('pointer-request');return pointerJob.promise;}};
  const control={ownerDocument:document,isConnected:true};
  document.exitPointerLock=()=>{events.push('pointer-exit');document.pointerLockElement=null;document.emit('pointerlockchange');};
  document.exitFullscreen=()=>{events.push('fullscreen-exit');document.fullscreenElement=null;document.emit('fullscreenchange');return Promise.resolve();};
  const buffer={numberOfChannels:1,length:64,sampleRate:8000,getChannelData:()=>new Float32Array(64)};
  class AudioContext {
    constructor(){this.state='suspended';this.destination={};this.listeners=new Set();this.sources=[];events.push('context');}
    addEventListener(n,f){this.listeners.add(f);} removeEventListener(n,f){this.listeners.delete(f);}
    change(state){this.state=state;for(const f of this.listeners)f();}
    resume(){events.push('resume');return resumeJob.promise;}
    close(){events.push('audio-close');this.change('closed');return Promise.resolve();}
    createGain(){return {gain:{value:0},connect(){},disconnect(){events.push('gain-disconnect');}};}
    createBufferSource(){const s={connect(){},disconnect(){events.push('source-disconnect');},start(){events.push('play');},stop(){events.push('stop');}};this.sources.push(s);return s;}
    decodeAudioData(){events.push('decode');return decodeJob.promise;}
  }
  const gesture=currentTarget=>({isTrusted:true,type:'click',currentTarget});
  return {events,view,document,canvas,element,control,AudioContext,buffer,gesture,decodeJob,
    get pointerJob(){return pointerJob;},get fullscreenJob(){return fullscreenJob;},
    newPermissions(){pointerJob=deferred();fullscreenJob=deferred();},
    get resumeJob(){return resumeJob;},newResume(){resumeJob=deferred();return resumeJob;},
    lock(){document.pointerLockElement=canvas;document.emit('pointerlockchange');pointerJob.resolve();},
    full(){document.fullscreenElement=element;document.emit('fullscreenchange');fullscreenJob.resolve();}};
}
