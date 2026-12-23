/** Protocol fake only. Never reference the browser's AudioContext or dispatch input. */
import { createBrowserAudio } from './browser-audio.mjs';
import { openAudioScene } from './browser-audio-scene.mjs';
const check = (condition, message) => { if (!condition) throw new Error(message); };
const gate = () => { let resolve; const promise = new Promise(r => {resolve=r;}); return {promise,resolve}; };
export async function probeAudioScene() {
  const scene = await openAudioScene();
  const contexts = [];
  class ProtocolContext {
    constructor() { this.state='suspended'; this.destination={}; this.nodes=[]; this.listeners=new Set(); this.resumes=[]; this.decodes=[]; this.closes=0; contexts.push(this); }
    node(source=false) {
      const node={gain:{value:1},connections:[],stops:0,starts:0,disconnects:0,
        connect(target) {this.connections.push(target);}, disconnect() {this.disconnects++; this.connections=[];},
        start() {this.starts++;}, stop() {this.stops++;}};
      node.source=source; this.nodes.push(node); return node;
    }
    createGain() {return this.node();}
    createBufferSource() {return this.node(true);}
    addEventListener(_, fn) {this.listeners.add(fn);}
    removeEventListener(_, fn) {this.listeners.delete(fn);}
    resume() {const pending=gate(); this.resumes.push(pending); return pending.promise;}
    decodeAudioData() {const pending=gate(); this.decodes.push(pending); return pending.promise;}
    close() {
      check(this.nodes.every(node=>node.connections.length===0 && (!node.source || node.stops===1)), 'close preceded graph retirement');
      this.closes++; this.state='closed'; return Promise.resolve();
    }
    running() {this.state='running'; for (const fn of this.listeners) fn();}
  }
  // A trusted protocol token for an injected fake, NOT a DOM event/user gesture.
  const doc={hidden:false}, target={ownerDocument:doc,isConnected:true};
  const token={isTrusted:true,type:'click',currentTarget:target};
  const make=()=>createBrowserAudio({AudioContext:ProtocolContext,document:doc,gestureTarget:target});
  const audio=make(), sibling=make();
  let late;
  try {
    check(await scene.call('probe-bind!',audio), 'backend registration acknowledgement');
    check(await scene.call('probe-bind-sibling!',sibling), 'sibling registration acknowledgement');
    check(contexts.length===0, 'Scheme binding must not allocate context');
    check(audio.activate(token) && sibling.activate(token), 'fake activation submission');
    const [context, other]=contexts;
    context.running(); other.running();
    context.resumes[0].resolve(); other.resumes[0].resolve();
    await Promise.resolve();
    const buffer={length:8,numberOfChannels:1,sampleRate:8000,getChannelData:()=>new Float32Array(8)};
    const voice=audio.createVoice(buffer), otherVoice=sibling.createVoice(buffer);
    voice.play(); otherVoice.play();
    const source=context.nodes.find(node=>node.source);
    late=audio.decode(new ArrayBuffer(8)).then(()=>{throw new Error('late decode accepted');},()=>true);
    check(audio.activate(token), 'pending fake reactivation submission');
    await scene.call('probe-dispose!');
    check(audio.disposed && voice.disposed && !voice.playing, 'scene did not invalidate voices');
    check(source.stops===1 && source.disconnects===1 && context.nodes.every(node=>node.connections.length===0), 'scene did not stop/disconnect graph synchronously');
    check(context.closes===1 && context.listeners.size===0, 'scene did not close owned context/remove observer');
    check(!sibling.disposed && otherVoice.playing && other.closes===0, 'sibling resources damaged');
    await scene.call('probe-roots!');
    context.decodes[0].resolve(buffer);
    context.resumes[1].resolve();
    await late; await audio.finished;
    check(!audio.active && !voice.playing && source.starts===1, 'late work resurrected disposed audio');
    check(!audio.activate(token), 'disposed backend accepted activation');
    let rejected=false; try {voice.play();} catch {rejected=true;}
    check(rejected, 'disposed voice accepted playback');
    await scene.call('probe-dispose!'); await audio.dispose();
    check(context.closes===1 && source.stops===1, 'repeated cleanup was not harmless');
    await scene.call('probe-sibling-dispose!'); await sibling.finished;
    check(other.closes===1 && otherVoice.disposed, 'sibling independent cleanup failed');
    return `Panda ${await scene.call('probe-version')}: real JS -> Pyodide JsProxy -> Ocotillo -> Bamboo scenes; stop/disconnect/close, late decode/activation, repeat cleanup and sibling/host isolation passed (protocol fake; no audio device)`;
  } finally {
    try {await scene.call('probe-dispose!'); await scene.call('probe-sibling-dispose!');}
    finally {await Promise.allSettled([audio.dispose(),sibling.dispose()]); scene.release();}
  }
}
