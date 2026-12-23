import test from 'node:test';
import assert from 'node:assert/strict';
import { startBrowserLifecycle } from '../tools/browser-lifecycle.mjs';
import { createBrowserPointer } from '../tools/browser-pointer.mjs';
import { createBrowserFullscreen } from '../tools/browser-fullscreen.mjs';
import { createBrowserAudio } from '../tools/browser-audio.mjs';
import { protocolDoubles } from '../tools/browser-lifecycle-doubles.mjs';

const deferred = () => { let resolve, reject; const promise = new Promise((a,b)=>{resolve=a;reject=b;}); return {promise,resolve,reject}; };
const flush = async () => { for(let i=0;i<40;i++) await Promise.resolve(); };
function fixture({gateName, closeError=false}={}) {
  const events=[], listeners=new Map(), frames=new Map(); let id=0, active=0, maximum=0;
  const gate=deferred(), drains={pointer:deferred(),fullscreen:deferred(),audio:deferred()};
  const document={hidden:false,addEventListener(n,f){listeners.set(n,f);},removeEventListener(n){listeners.delete(n);}};
  const canvas={getBoundingClientRect:()=>({width:canvas.width,height:48}),width:64};
  const adapter=name=>({finished:drains[name].promise,dispose(){events.push(name+'-invalidate');return this.finished;},capture(){events.push('capture');return true;},request(){events.push('fullscreen-request');return true;},activate(){events.push('activate');return true;},consumeMotion(){return [1,2];}});
  const pointer=adapter('pointer'), fullscreen=adapter('fullscreen'), audio=adapter('audio');
  const scene={async call(name,...args){active++;maximum=Math.max(maximum,active);events.push(name);try {if(name===gateName) await gate.promise;if(name==='probe-close!'){audio.dispose();if(closeError)throw new Error('close failed');}return name==='probe-own-audio!'?args[0]:true;}finally{active--;}},release(){events.push('release');}};
  return {events,document,canvas,pointer,fullscreen,audio,scene,gate,drains,frames,
    get maximum(){return maximum;},
    async start(){this.app=await startBrowserLifecycle({scene,document,canvas,pointer,fullscreen,audio,devicePixelRatio:()=>2,requestFrame:f=>{frames.set(++id,f);return id;},cancelFrame:i=>frames.delete(i)});return this.app;},
    async tick(){const [id,fn]=frames.entries().next().value;frames.delete(id);fn();await flush();},
    settle(){for(const d of Object.values(drains)) d.resolve();},
    hide(hidden){document.hidden=hidden;listeners.get('visibilitychange')?.();},
  };
}
test('combined startup transfers real ownership before scheduling; no implicit permissions',async()=>{
  const f=fixture(),app=await f.start();assert.deepEqual(f.events,['probe-own-audio!']);
  await f.tick();assert.deepEqual(f.events.slice(1),['probe-reset!','probe-resize!','probe-step!']);
  assert.equal(f.maximum,1);assert.equal(app.capture({}),true);assert.equal(app.fullscreen({}),true);assert.equal(app.activate({}),true);
  const done=app.dispose();f.settle();await done;assert.equal(f.events.at(-1),'release');
  assert.equal(app.capture({}),false);assert.equal(app.activate({}),false);assert.equal(app.fullscreen({}),false);
});
test('hidden/zero recovery resets, serializes pending status and close, and invalidates stale delivery',async()=>{
  const f=fixture({gateName:'probe-resize!'}),app=await f.start();
  await f.tick();const status=app.inspect();f.hide(true);f.hide(false);assert.equal(f.frames.size,0);
  const done=app.dispose();assert.equal(app.dispose(),done);assert.equal(f.events.includes('probe-close!'),false);
  f.gate.resolve();await flush();assert.equal(await status,undefined);assert.equal(f.events.includes('probe-step!'),false);
  assert.equal(f.maximum,1);assert.equal(f.events.includes('release'),false);f.settle();await done;
  assert.equal(f.events.filter(e=>e==='probe-close!').length,1);
});
test('zero canvas does not step; restoration and visibility each reset actual clock before step',async()=>{
  const f=fixture(),app=await f.start();f.canvas.width=0;await f.tick();assert.equal(f.events.includes('probe-step!'),false);
  f.canvas.width=96;await f.tick();assert.equal(f.events.filter(e=>e==='probe-reset!').length,2);
  f.hide(true);assert.equal(f.frames.size,0);f.hide(false);await f.tick();assert.equal(f.events.filter(e=>e==='probe-reset!').length,3);
  assert.equal(f.events.includes('activate'),false);assert.equal(f.events.includes('capture'),false);
  const done=app.dispose();f.settle();await done;
});
for(const name of ['probe-reset!','probe-resize!','probe-step!']) test(`teardown during ${name} drains before proxy release; cleanup error continues`,async()=>{
  const f=fixture({gateName:name,closeError:true}),app=await f.start();await f.tick();
  const done=app.dispose();const rejected=assert.rejects(done,/cleanup/);assert.equal(f.events.includes('release'),false);
  f.gate.resolve();await flush();assert.ok(f.events.includes('audio-invalidate'));assert.equal(f.events.includes('release'),false);
  f.settle();await rejected;assert.equal(f.maximum,1);assert.equal(f.events.at(-1),'release');assert.equal(f.frames.size,0);
});
test('ownership registration failure still disposes every adapter and retains proxies until drains',async()=>{
  const f=fixture();f.scene.call=async()=>{throw new Error('bind failed');};
  const starting=f.start();const rejected=assert.rejects(starting,/cleanup/);await flush();assert.equal(f.events.includes('release'),false);
  f.settle();await rejected;assert.equal(f.events.at(-1),'release');
});

test('real independent adapters: loss no reacquire/replay; pending permission/resume/decode scene teardown guards',async()=>{
  const f=protocolDoubles(),canvas={getBoundingClientRect:()=>({width:64,height:64})};
  const pointer=createBrowserPointer({document:f.document,canvas:f.canvas});
  const fullscreen=createBrowserFullscreen({document:f.document,element:f.element,gestureTarget:f.control});
  const audio=createBrowserAudio({document:f.document,gestureTarget:f.control,AudioContext:f.AudioContext});
  const unrelated=createBrowserAudio({document:f.document,gestureTarget:f.control,AudioContext:f.AudioContext});
  const untouched=()=>{};f.document.addEventListener('pointerlockchange',untouched);
  let released=false,scheduled=null;
  const scene={async call(name,...args){if(name==='probe-own-audio!')return args[0];if(name==='probe-close!'){audio.dispose();return;}return true;},release(){released=true;}};
  const app=await startBrowserLifecycle({scene,canvas,document:f.document,pointer,fullscreen,audio,devicePixelRatio:()=>2,
    requestFrame:fn=>{scheduled=fn;return 1;},cancelFrame:()=>{scheduled=null;}});
  assert.deepEqual(f.events,[]);app.capture(f.gesture(f.canvas));f.lock();await flush();
  f.document.emit('mousemove',{movementX:9,movementY:8});f.view.emit('blur');assert.deepEqual(pointer.consumeMotion(),[0,0]);
  app.fullscreen(f.gesture(f.control));f.full();await flush();fullscreen.release();await flush();
  app.activate(f.gesture(f.control));f.resumeJob.resolve();await flush();assert.equal(audio.active,false);
  audio.context.change('running');assert.equal(audio.active,false);app.activate(f.gesture(f.control));await flush();const voice=audio.createVoice(f.buffer);voice.play();
  audio.context.change('interrupted');audio.context.change('running');assert.equal(audio.active,false);assert.equal(voice.playing,false);
  assert.equal(f.events.filter(x=>x==='play').length,1);assert.equal(f.events.filter(x=>x==='pointer-request').length,1);
  const late=assert.rejects(audio.decode(new ArrayBuffer(8)),/disposed/);
  f.newPermissions();app.capture(f.gesture(f.canvas));app.fullscreen(f.gesture(f.control));f.newResume();app.activate(f.gesture(f.control));
  const done=app.dispose();await flush();assert.equal(released,false);assert.equal(audio.disposed,true);assert.equal(unrelated.disposed,false);
  f.lock();f.full();f.decodeJob.resolve(f.buffer);f.resumeJob.resolve();await late;await done;
  assert.equal(app.bridgeCleanup,true);assert.equal(released,true);assert.equal(scheduled,null);
  assert.equal(f.document.count(),1);assert.equal(f.view.count(),0);assert.equal(f.document.listeners.get('pointerlockchange').has(untouched),true);
  await unrelated.dispose();
});

test('automatic driver failure invalidates independent adapters before cleanup; stale RAF inert',async()=>{
  const f=fixture();const original=f.scene.call;
  f.scene.call=async(name,...args)=>{if(name==='probe-step!')throw new Error('step failure');return original(name,...args);};
  const app=await f.start();const stale=f.frames.values().next().value;
  const rejected=assert.rejects(app.finished,/step failure/);await f.tick();await flush();
  assert.equal(app.disposed,true);assert.equal(app.capture({}),false);f.settle();await rejected;
  const count=f.events.length;stale();await flush();assert.equal(f.events.length,count);
});

test('rejected owned audio close still waits other permission drains and releases proxies',async()=>{
  const f=fixture(),app=await f.start();const done=app.dispose();const rejected=assert.rejects(done,/cleanup/);
  await flush();f.drains.audio.reject(new Error('device close rejected'));await flush();assert.equal(f.events.includes('release'),false);
  f.drains.pointer.resolve();f.drains.fullscreen.resolve();await rejected;assert.equal(f.events.at(-1),'release');
});
