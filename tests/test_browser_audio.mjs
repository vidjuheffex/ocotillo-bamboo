import test from 'node:test';
import assert from 'node:assert/strict';
import { createBrowserAudio } from '../tools/browser-audio.mjs';

const deferred = () => { let resolve, reject; const promise = new Promise((a,b) => {resolve=a; reject=b;}); return {promise,resolve,reject}; };
const flush = async () => { for (let i=0;i<8;i++) await Promise.resolve(); };
function fixture(initial = 'suspended') {
  const contexts = [], events = [], target = {isConnected:true};
  const document = {hidden:false, defaultView:{navigator:{userActivation:{isActive:true}}}};
  target.ownerDocument = document;
  class AudioContext {
    constructor() { this.state=initial; this.destination={context:this}; this.nodes=[]; this.listeners=new Set(); this.resumeJob=deferred(); this.closeJob=deferred(); contexts.push(this); }
    addEventListener(name, fn) { assert.equal(name,'statechange'); this.listeners.add(fn); }
    removeEventListener(name, fn) { this.listeners.delete(fn); }
    change(state) {this.state=state; for (const fn of this.listeners) fn();}
    resume() { events.push('resume'); if(this.resumeError) throw this.resumeError; return this.resumeJob.promise; }
    close() {events.push('close'); if(this.closeError) throw this.closeError; return this.closeJob.promise.then(()=>{if(!this.unconfirmedClose)this.change('closed');});}
    createGain() { const n={context:this,gain:{value:1},connect:to=>{n.to=to;events.push('connect');},disconnect:()=>{n.disconnected=true;events.push('disconnect');}}; this.nodes.push(n);return n; }
    createBufferSource() { const n={context:this,loop:false,connect:to=>{n.to=to;events.push('source-connect');},disconnect:()=>{n.disconnected=true;events.push('source-disconnect');},start:()=>{events.push('start');n.started=true;},stop:()=>{events.push('stop'); n.stops=(n.stops||0)+1; if(n.stopError) throw n.stopError;}};this.nodes.push(n);return n; }
    createBuffer(channels,length,sampleRate) {return {numberOfChannels:channels,length,sampleRate,duration:length/sampleRate,getChannelData:()=>new Float32Array(length)};}
    decodeAudioData(data) {events.push('decode');this.decodedData=data;return this.decodeJob.promise;}
  }
  const backend=createBrowserAudio({AudioContext,document,gestureTarget:target});
  const gesture=(type='click')=>({type,isTrusted:true,currentTarget:target});
  const buffer={numberOfChannels:1,length:64,sampleRate:8000,getChannelData:()=>new Float32Array(64)};
  const ready=async()=>{assert.equal(backend.activate(gesture()),true);backend.context.change('running');backend.context.resumeJob.resolve();await flush();};
  const finish=async()=>{const p=backend.dispose();backend.context?.closeJob.resolve();await p;};
  return {backend,get context(){return backend.context;},contexts,document,target,events,gesture,buffer,ready,finish};
}

test('construction and observations allocate nothing; first gesture acquires exact playback context', async()=>{
  const f=fixture('running'); assert.equal(f.contexts.length,0);assert.equal(f.backend.context,null);
  assert.equal(f.backend.active,false);assert.equal(f.backend.state,'uninitialized');assert.equal(f.backend.pending,false);assert.deepEqual(f.events,[]);
  assert.equal(f.backend.activate(f.gesture()),true);assert.equal(f.contexts.length,1);assert.equal(f.backend.context,f.contexts[0]);
  assert.equal(f.context.nodes[0].to,f.context.destination);assert.equal(f.events.includes('start'),false);
  await f.finish();
});
test('preactivation voice/decode/load reject without allocation or loader calls',async()=>{
  const f=fixture();let loaded=false;
  assert.throws(()=>f.backend.createVoice(f.buffer),/activat/i);
  await assert.rejects(f.backend.decode(new ArrayBuffer(8)),/activat/i);
  await assert.rejects(f.backend.load(()=>{loaded=true;}),/activat/i);
  assert.equal(loaded,false);assert.equal(f.contexts.length,0);
  const p=f.backend.dispose();assert.equal(f.backend.dispose(),p);await p;
  assert.equal(f.backend.state,'disposed');assert.equal(f.backend.context,null);assert.equal(f.backend.activate(f.gesture()),false);assert.deepEqual(f.events,[]);
});
test('only explicit trusted current-target gesture submits resume synchronously', async()=>{
  const f=fixture();for(const e of [undefined,{...f.gesture(),isTrusted:false},{...f.gesture(),currentTarget:{}},f.gesture('mousemove')]) assert.equal(f.backend.activate(e),false);
  f.document.hidden=true;assert.equal(f.backend.activate(f.gesture()),false);f.document.hidden=false;
  f.document.defaultView.navigator.userActivation.isActive=false;assert.equal(f.backend.activate(f.gesture()),false);f.document.defaultView.navigator.userActivation.isActive=true;
  f.target.isConnected=false;assert.equal(f.backend.activate(f.gesture()),false);f.target.isConnected=true;
  assert.equal(f.contexts.length,0);assert.equal(f.events.includes('resume'),false);assert.equal(f.backend.activate(f.gesture()),true);assert.equal(f.events.at(-1),'resume');assert.equal(f.backend.pending,true);assert.equal(f.backend.activate(f.gesture()),false);await f.finish();
});
test('fulfillment is not running; state-before-promise is actual confirmation; retry is explicit',async()=>{
  const f=fixture();f.backend.activate(f.gesture());f.context.resumeJob.resolve();await flush();assert.equal(f.backend.active,false);assert.equal(f.backend.state,'suspended');
  f.context.resumeJob=deferred();f.backend.activate(f.gesture());f.context.change('running');assert.equal(f.backend.active,true);assert.equal(f.backend.pending,true);
  f.context.resumeJob.resolve();await flush();assert.equal(f.backend.pending,false);await f.finish();
});
test('denial and throwing resume are honest and permit later gesture retry',async()=>{
  const f=fixture();const denied=new Error('denied');f.backend.activate(f.gesture());f.context.resumeJob.reject(denied);await flush();assert.equal(f.backend.error,denied);assert.equal(f.backend.active,false);
  f.context.resumeError=new Error('throw');assert.equal(f.backend.activate(f.gesture()),false);assert.equal(f.backend.pending,false);
  f.context.resumeError=null;f.context.resumeJob=deferred();await f.ready();assert.equal(f.backend.error,null);await f.finish();
});
test('sources use exact context graph, replay creates source and old ended cannot kill new source',async()=>{
  const f=fixture();await f.ready();const v=f.backend.createVoice(f.buffer,{gain:0.25,loop:true});assert.equal(f.events.includes('start'),false);
  v.play();let sources=f.context.nodes.filter(n=>n.started);const first=sources[0],oldEnd=first.onended;
  assert.equal(first.context,f.context);assert.equal(first.buffer,f.buffer);assert.equal(first.loop,true);assert.equal(first.to.to,f.context.nodes[0]);
  v.setGain(0.5);v.setLoop(false);assert.equal(first.to.gain.value,0.5);assert.equal(first.loop,false);
  v.play();sources=f.context.nodes.filter(n=>n.started);assert.equal(sources.length,2);assert.equal(first.stops,1);oldEnd();assert.equal(v.playing,true);
  sources[1].onended();assert.equal(v.playing,false);v.stop();v.stop();v.play();v.dispose();v.dispose();assert.equal(v.disposed,true);assert.throws(()=>v.play(),/disposed/);await f.finish();
});
test('gain and loop validation precede mutation or acquisition',async()=>{
  const f=fixture();await f.ready();const v=f.backend.createVoice(f.buffer);v.play();const before=f.context.nodes.length;
  for(const gain of [-1,1.1,NaN,Infinity,'0',true]){assert.throws(()=>v.setGain(gain),/gain/);assert.throws(()=>f.backend.createVoice(f.buffer,{gain}),/gain/);}
  assert.throws(()=>v.setLoop(1),/loop/);assert.throws(()=>f.backend.createVoice(f.buffer,{loop:1}),/loop/);assert.equal(f.context.nodes.length,before);assert.equal(v.gain,1);assert.equal(v.loop,false);await f.finish();
});
test('loss silences and retires sources, never replays or reactivates on state recovery',async()=>{
  const f=fixture();await f.ready();const v=f.backend.createVoice(f.buffer);v.play();const source=f.context.nodes.find(n=>n.started);
  f.context.change('interrupted');assert.equal(f.backend.active,false);assert.equal(v.playing,false);assert.equal(source.stops,1);assert.equal(f.context.nodes[0].gain.value,0);
  f.context.change('running');assert.equal(f.backend.active,false);assert.throws(()=>v.play(),/activat/i);assert.equal(f.events.filter(e=>e==='resume').length,1);
  f.context.resumeJob=deferred();await f.ready();assert.equal(v.playing,false);assert.equal(f.events.filter(e=>e==='start').length,1);await f.finish();
});
test('old resume fulfillment cannot reactivate after observed loss',async()=>{
  const f=fixture();f.backend.activate(f.gesture());f.context.change('running');f.context.change('suspended');f.context.resumeJob.resolve();await flush();f.context.change('running');assert.equal(f.backend.active,false);assert.equal(f.context.nodes[0].gain.value,0);await f.finish();
});
test('disposal invalidates pending activation, stops/disconnects before close and is one promise',async()=>{
  const f=fixture();await f.ready();const v=f.backend.createVoice(f.buffer);v.play();f.context.change('suspended');f.context.resumeJob=deferred();f.backend.activate(f.gesture());
  const p=f.backend.dispose();assert.equal(f.backend.dispose(),p);assert.equal(f.backend.finished,p);assert.equal(v.disposed,true);assert.equal(f.context.nodes[0].disconnected,true);assert.equal(f.events.at(-1),'close');
  f.context.change('running');f.context.resumeJob.resolve();await flush();assert.equal(f.backend.active,false);assert.equal(f.backend.activate(f.gesture()),false);
  f.context.change('closed');f.context.closeJob.resolve();await p;assert.equal(f.context.listeners.size,0);assert.equal(f.events.filter(e=>e==='close').length,1);
});
test('close rejection and synchronous throw reject stable finished promise without false success',async()=>{
  for(const sync of [false,true]){const f=fixture();f.backend.activate(f.gesture());const failure=new Error('close failed');if(sync)f.context.closeError=failure;const p=f.backend.dispose();if(!sync)f.context.closeJob.reject(failure);await assert.rejects(p,/close failed/);assert.equal(f.backend.error,failure);assert.equal(f.backend.dispose(),p);assert.equal(f.backend.disposed,true);}
});
test('external close invalidates voices and refuses retries',async()=>{
  const f=fixture();await f.ready();const v=f.backend.createVoice(f.buffer);v.play();f.context.change('closed');assert.equal(v.disposed,true);assert.equal(f.backend.active,false);assert.equal(f.backend.activate(f.gesture()),false);assert.throws(()=>f.backend.createVoice(f.buffer),/closed|disposed/);await f.backend.dispose();assert.equal(f.events.includes('close'),false);
});
test('decode uses owned context, never plays, explicit loader and late disposal cannot resurrect',async()=>{
  const f=fixture();await f.ready();f.context.decodeJob=deferred();const bytes=new ArrayBuffer(8);const p=f.backend.decode(bytes);assert.equal(f.context.decodedData,bytes);f.context.decodeJob.resolve(f.buffer);assert.equal(await p,f.buffer);assert.equal(f.events.includes('start'),false);
  const load=deferred();const late=f.backend.load(()=>load.promise);const closing=f.backend.dispose();load.resolve(new ArrayBuffer(8));await assert.rejects(late,/disposed/);assert.equal(f.events.filter(e=>e==='decode').length,1);f.context.closeJob.resolve();await closing;
});
test('late decode and loader/decode failures propagate without graph changes',async()=>{
  const f=fixture();await f.ready();await assert.rejects(f.backend.load(()=>Promise.reject(new Error('fetch failed'))),/fetch failed/);
  f.context.decodeJob=deferred();const p=f.backend.decode(new ArrayBuffer(2));const closing=f.backend.dispose();f.context.decodeJob.resolve(f.buffer);await assert.rejects(p,/disposed/);f.context.closeJob.resolve();await closing;
  const g=fixture();await g.ready();g.context.decodeJob=deferred();const rejected=g.backend.decode(new ArrayBuffer(2));g.context.decodeJob.reject(new Error('decode failed'));await assert.rejects(rejected,/decode failed/);await g.finish();
});
test('independent backends do not change sibling graph or context',async()=>{
  const a=fixture(), b=fixture();await a.ready();await b.ready();const av=a.backend.createVoice(a.buffer),bv=b.backend.createVoice(b.buffer);av.play();bv.play();await a.finish();assert.equal(bv.playing,true);assert.equal(b.context.state,'running');assert.equal(b.events.includes('close'),false);await b.finish();
});
test('cleanup failures still disconnect graph, close context and reject finished',async()=>{
  const f=fixture();await f.ready();const v=f.backend.createVoice(f.buffer);v.play();const source=f.context.nodes.find(n=>n.started);source.stopError=new Error('stop failed');const p=f.backend.dispose();assert.equal(source.disconnected,true);assert.equal(f.context.nodes[0].disconnected,true);assert.equal(f.events.at(-1),'close');f.context.closeJob.resolve();await assert.rejects(p,/cleanup/);assert.equal(v.disposed,true);
});

test('late resume denial retires started sources and explicit retry never replays them',async()=>{
  const f=fixture();f.backend.activate(f.gesture());f.context.change('running');const v=f.backend.createVoice(f.buffer);v.play();f.context.resumeJob.reject(new Error('late denial'));await flush();assert.equal(v.playing,false);assert.equal(f.backend.active,false);f.context.resumeJob=deferred();await f.ready();assert.equal(v.playing,false);await f.finish();
});
test('close fulfillment without actual closed state is unconfirmed failure',async()=>{
  const f=fixture();f.backend.activate(f.gesture());f.context.unconfirmedClose=true;const p=f.backend.dispose();f.context.closeJob.resolve();await assert.rejects(p,/closed/);assert.equal(f.backend.disposed,true);
});

test('explicit retry from interrupted may become running without automatic retry',async()=>{
  const f=fixture('interrupted');assert.equal(f.backend.activate(f.gesture()),true);f.context.change('running');assert.equal(f.backend.active,true);f.context.resumeJob.resolve();await flush();await f.finish();
});

test('constructor failure is reported without context and retry requires a new gesture',async()=>{
  const f=fixture();let calls=0;
  const audio=createBrowserAudio({document:f.document,gestureTarget:f.target,AudioContext:class {
    constructor(){calls++;if(calls===1)throw new Error('constructor denied');return new f.context.constructor();}
  }});
  // Use a separate exclusively owned constructor after the first deliberate failure.
  assert.equal(audio.activate(f.gesture()),false);assert.match(audio.error.message,/constructor denied/);
  assert.equal(audio.context,null);assert.equal(audio.active,false);assert.equal(audio.pending,false);
  await f.ready();assert.equal(audio.activate(f.gesture()),true);assert.notEqual(audio.context,f.context);
  audio.context.resumeJob.resolve();await flush();const closing=audio.dispose();audio.context.closeJob.resolve();await closing;await f.finish();
});
test('failed lazy graph acquisition invalidates backend and closes partial owned context',async()=>{
  const f=fixture();await f.ready();const context=new f.context.constructor();
  const failure=new Error('connect failed');context.createGain=()=>({gain:{value:1},connect(){throw failure;},disconnect(){context.disconnected=true;}});
  const audio=createBrowserAudio({document:f.document,gestureTarget:f.target,AudioContext:class {constructor(){return context;}}});
  assert.equal(audio.activate(f.gesture()),false);assert.equal(audio.disposed,true);assert.equal(audio.error,failure);
  assert.equal(context.disconnected,true);assert.equal(f.events.at(-1),'close');context.closeJob.resolve();await audio.finished;await f.finish();
});
test('owned context reuse is refused without closing another backend',async()=>{
  const f=fixture();await f.ready();
  const audio=createBrowserAudio({document:f.document,gestureTarget:f.target,AudioContext:class {constructor(){return f.context;}}});
  assert.equal(audio.activate(f.gesture()),false);assert.match(audio.error.message,/already owned/);assert.equal(audio.context,null);
  await audio.dispose();assert.equal(f.backend.active,true);assert.equal(f.events.includes('close'),false);await f.finish();
});
test('decode and stopped voice creation after acquisition need no automatic resume',async()=>{
  const f=fixture();f.backend.activate(f.gesture());f.context.resumeJob.resolve();await flush();
  f.context.decodeJob=deferred();const decoded=f.backend.decode(new ArrayBuffer(4));f.context.decodeJob.resolve(f.buffer);await decoded;
  const voice=f.backend.createVoice(f.buffer);assert.equal(voice.playing,false);assert.throws(()=>voice.play(),/activat/i);
  assert.equal(f.events.filter(e=>e==='resume').length,1);await f.finish();
});
