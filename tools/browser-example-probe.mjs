import {openAudioScene} from './browser-audio-scene.mjs';
import {startBrowserLifecycle} from './browser-lifecycle.mjs';
import {createBrowserPointer} from './browser-pointer.mjs';
import {createBrowserFullscreen} from './browser-fullscreen.mjs';
import {createBrowserAudio} from './browser-audio.mjs';
import {protocolDoubles} from './browser-lifecycle-doubles.mjs';
const check=(v,message)=>{if(!v)throw new Error(message);};
export async function probeExample(){
  // Load the real example module passively; never invoke its DOM event handlers.
  await import('/example/app.mjs');
  const scene=await openAudioScene({packages:['pillow']}),f=protocolDoubles(),canvas=document.querySelector('canvas');
  const pointer=createBrowserPointer({document:f.document,canvas:f.canvas});
  const fullscreen=createBrowserFullscreen({document:f.document,element:f.element,gestureTarget:f.control});
  const audio=createBrowserAudio({document:f.document,gestureTarget:f.control,AudioContext:f.AudioContext});
  let task,sequence=0,frames=0,active=0,maximum=0;const sizes=[];
  const app=await startBrowserLifecycle({scene:{async call(...args){maximum=Math.max(maximum,++active);try{return await scene.call(...args);}finally{active--; }},release:()=>scene.release()},
    document:f.document,canvas,pointer,fullscreen,audio,devicePixelRatio:()=>devicePixelRatio,
    requestFrame:fn=>{task={id:++sequence,fn};return sequence;},cancelFrame:()=>{task=null;},
    onFrame:()=>{frames++;},onResize:size=>{check(canvas.width===size.width&&canvas.height===size.height,'native/backing mismatch');sizes.push(size);}});
  const tick=async()=>{const next=task;check(next,'missing frame');task=null;await next.fn();await new Promise(resolve=>requestAnimationFrame(resolve));};
  const until=async count=>{for(let i=0;i<180&&frames<count;i++)await tick();check(frames>=count,'example frame timeout');};
  try{
    await until(3);const initial=JSON.parse(await app.inspect());check(initial.width===480&&initial.height===320,'initial size');
    app.suspend();const before=frames;check(!task,'pause retained frame');app.resume();await until(before+1);
    canvas.style.width='360px';canvas.style.height='240px';await until(before+2);
    canvas.style.width='0px';const zero=frames;await tick();await tick();check(frames===zero,'zero size stepped');
    canvas.style.width='320px';canvas.style.height='240px';await until(zero+1);
    f.document.hidden=true;f.document.emit('visibilitychange');check(!task,'hidden schedule');
    f.document.hidden=false;f.document.emit('visibilitychange');await until(zero+2);
    const status=JSON.parse(await app.inspect());check(status.resets>=4,'pause/zero/tab reset missing');
    check(Math.abs(status.aspect-4/3)<0.0001,'explicit world projection lens');
    check(audio.context===null&&f.events.length===0,'passive example requested permission/audio');
    await app.dispose();check(app.bridgeCleanup,'example scene audio ownership missing');check(maximum===1,'Scheme overlap');
    return {example:'world-space Bamboo triangle; real screenshot/RGB assertions',...status,sizes,maximumConcurrentSchemeEntries:maximum,bridgeCleanup:app.bridgeCleanup,
      manual:'NOT RUN: new example controls, real permission/device operations, audible output'};
  }finally{await app.dispose();}
}
