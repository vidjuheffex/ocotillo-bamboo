import { openAudioScene } from './browser-audio-scene.mjs';
import { startBrowserLifecycle } from './browser-lifecycle.mjs';
import { createBrowserPointer } from './browser-pointer.mjs';
import { createBrowserFullscreen } from './browser-fullscreen.mjs';
import { createBrowserAudio } from './browser-audio.mjs';
import { protocolDoubles } from './browser-lifecycle-doubles.mjs';
const check=(value,message)=>{if(!value)throw new Error(message);};
const flush=async()=>{for(let i=0;i<20;i++)await Promise.resolve();};
export async function probeLifecycle() {
  const scene=await openAudioScene({packages:['pillow']});
  const f=protocolDoubles(),canvas=document.querySelector('canvas');
  // Permissions only touch isolated protocol objects, NEVER the actual DOM.
  const pointer=createBrowserPointer({document:f.document,canvas:f.canvas});
  const fullscreen=createBrowserFullscreen({document:f.document,element:f.element,gestureTarget:f.control});
  const audio=createBrowserAudio({document:f.document,gestureTarget:f.control,AudioContext:f.AudioContext});
  const unrelated=createBrowserAudio({document:f.document,gestureTarget:f.control,AudioContext:f.AudioContext});
  unrelated.activate(f.gesture(f.control));unrelated.context.change('running');f.resumeJob.resolve();await flush();
  const unrelatedVoice=unrelated.createVoice(f.buffer);unrelatedVoice.play();
  let running=0,maximum=0,rendered=0;const sizes=[];
  const transport={async call(...args){running++;maximum=Math.max(maximum,running);try{return await scene.call(...args);}finally{running--; }},release:()=>scene.release()};
  let scheduled=null,sequence=0;
  const app=await startBrowserLifecycle({scene:transport,document:f.document,canvas,pointer,fullscreen,audio,
    devicePixelRatio:()=>window.devicePixelRatio,
    requestFrame:fn=>{check(scheduled===null,'multiple queued deliveries');scheduled={id:++sequence,fn};return sequence;},
    cancelFrame:id=>{if(scheduled?.id===id)scheduled=null;},
    onFrame:()=>{rendered++;},onResize:size=>{check(canvas.width===size.width&&canvas.height===size.height,'backing/native mismatch');sizes.push(size);}});
  const dispatch=async()=>{
    const task=scheduled;check(task,'missing delivery');scheduled=null;await task.fn();
    await new Promise(resolve=>requestAnimationFrame(resolve));
  };
  const until=async predicate=>{for(let i=0;i<180&&!predicate();i++)await dispatch();check(predicate(),'native readiness/frame timeout');};
  try {
    check(audio.context===null,'startup activated audio');check(f.events.filter(x=>x==='pointer-request'||x==='fullscreen-request').length===0,'automatic request');
    await until(()=>rendered>=2);
    const first=JSON.parse(await app.inspect());check(first.width===64&&first.height===64&&first.pixels>=2,'initial framebuffer');
    canvas.style.width='0px';const before=rendered;await dispatch();await dispatch();check(rendered===before,'zero-size stepped');
    canvas.style.width='96px';canvas.style.height='48px';await until(()=>rendered>before);
    f.document.hidden=true;f.document.emit('visibilitychange');check(scheduled===null,'hidden callback');
    f.document.hidden=false;f.document.emit('visibilitychange');await until(()=>rendered>before+1);
    app.capture(f.gesture(f.canvas));f.lock();await flush();f.document.emit('mousemove',{movementX:7,movementY:-3});
    await dispatch();const motion=JSON.parse(await app.inspect());check(motion.motionX===7&&motion.motionY===-3,'pointer motion not consumed by Scheme');
    f.document.emit('mousemove',{movementX:99,movementY:99});f.view.emit('blur');
    check(pointer.consumeMotion().every(x=>x===0),'motion survived loss');
    app.fullscreen(f.gesture(f.control));f.full();await flush();check(fullscreen.active,'fake actual fullscreen not acknowledged');fullscreen.release();await flush();
    app.activate(f.gesture(f.control));await flush();check(!audio.active,'resume promise alone activated');
    audio.context.change('running');check(!audio.active,'restoration authorized without gesture');
    app.activate(f.gesture(f.control));await flush();check(audio.active,'explicit running activation missing');
    const voice=audio.createVoice(f.buffer);voice.play();const playCount=f.events.filter(x=>x==='play').length;
    audio.context.change('interrupted');audio.context.change('running');
    check(!voice.playing&&!audio.active,'loss restored audio authorization/playback');
    check(f.events.filter(x=>x==='play').length===playCount,'automatic replay');
    check(f.events.filter(x=>x==='pointer-request').length===1,'automatic recapture');
    const status=JSON.parse(await app.inspect());check(status.resets>=3,'missing recovery resets');check(maximum===1,'Scheme entry overlap');
    // Both uncancellable permission requests and decode/activation still pending
    // when real application/scene cleanup begins. No work may resurrect it.
    const lateDecode=audio.decode(new ArrayBuffer(8));const rejectedDecode=lateDecode.then(()=>{throw new Error('stale decode accepted');},()=>{});
    f.newPermissions();app.capture(f.gesture(f.canvas));app.fullscreen(f.gesture(f.control));f.newResume();app.activate(f.gesture(f.control));
    let finished=false;const done=app.dispose().then(()=>{finished=true;});await flush();
    check(!finished,'released session before pending permission drain');
    for(let i=0;i<180&&!audio.disposed;i++)await new Promise(resolve=>requestAnimationFrame(resolve));
    check(audio.disposed,'real scene did not invalidate audio');
    f.lock();f.full();f.decodeJob.resolve(f.buffer);f.resumeJob.resolve();await rejectedDecode;await done;
    check(app.bridgeCleanup,'Scheme bridge not responsible for audio cleanup');
    check(unrelated.active&&unrelatedVoice.playing,'unrelated context affected');
    check(f.events.indexOf('stop')<f.events.indexOf('audio-close'),'close before source stop');
    const closedFrames=rendered;canvas.style.width='128px';await new Promise(resolve=>requestAnimationFrame(resolve));check(rendered===closedFrames&&scheduled===null,'work after cleanup');
    check(f.document.count()===0&&f.view.count()===0,'adapter listeners retained after drains');
    return {mode:'real owned Bamboo application / Pyodide / Panda WebGL2; isolated protocol permission/audio doubles ONLY',...status,
      devicePixelRatio:window.devicePixelRatio,pixelRatio:1,sizes,maximumConcurrentSchemeEntries:maximum,bridgeCleanup:app.bridgeCleanup,
      evidence:'actual screenshot dimensions + RGB per step; explicit lens; zero/hidden reset; loss/no recapture/replay; late permission/decode cleanup; unrelated audio survives',
      manual:'NOT RUN: real fullscreen, pointer lock, AudioContext, devices or audible output'};
  } finally {
    // Settle protocol operations even after an assertion so cleanup cannot hang.
    if(pointer.pending)f.lock();if(fullscreen.pending)f.full();
    f.decodeJob.resolve(f.buffer);f.resumeJob.resolve();
    try {await app.dispose();} finally {await unrelated.dispose();}
  }
}
