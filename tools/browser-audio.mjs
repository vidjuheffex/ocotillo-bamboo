/** Explicit checkout Web Audio backend, independent of Panda AudioManager.
 * AudioContext is a constructor for a NEW exclusively owned context, never a
 * factory returning a game/borrowed context. Import has no browser side effects.
 */
const claimed = new WeakSet();
const gestures = new Set(['click', 'pointerdown', 'pointerup', 'mousedown', 'mouseup', 'keydown']);
const gainOK = value => typeof value === 'number' && Number.isFinite(value) && value >= 0 && value <= 1;
const attempt = (errors, fn) => { try { fn(); } catch (error) { errors.push(error); } };
const report = errors => { if (errors.length) throw new AggregateError(errors, 'Audio cleanup failed'); };
function bufferOK(buffer) {
  // Cross-realm preflight; source.buffer assignment remains the native brand check.
  if (!buffer || !Number.isSafeInteger(buffer.length) || buffer.length <= 0 ||
      !Number.isSafeInteger(buffer.numberOfChannels) || buffer.numberOfChannels <= 0 ||
      !Number.isFinite(buffer.sampleRate) || buffer.sampleRate <= 0 ||
      typeof buffer.getChannelData !== 'function') throw new TypeError('Expected AudioBuffer');
}

export function createBrowserAudio({ AudioContext, document, gestureTarget }) {
  if (typeof AudioContext !== 'function' || !document || gestureTarget?.ownerDocument !== document)
    throw new TypeError('Expected explicit AudioContext constructor, document and gestureTarget');
  let context = null, output = null, disposed = false, pending = null, authorized = false, wasRunning = false, error = null;
  let previousState = null;
  const voices = new Set();
  let resolveFinished, rejectFinished;
  const finished = new Promise((resolve, reject) => { resolveFinished=resolve; rejectFinished=reject; });
  // Cleanup from a synchronous Scheme scene cannot await. Preserve the rejected
  // Promise for explicit awaiters without an unhandled rejection in that bridge.
  finished.catch(failure => { error=failure; });
  function live() {
    if (disposed || context?.state === 'closed') throw new Error('Audio backend disposed or closed');
    if (!context) throw new Error('Explicit activation required to create playback context');
  }
  function reconcile() {
    if (disposed || !context || !output) return;
    if (context.state !== 'running') {
      if (wasRunning || (context.state !== previousState && (context.state === 'interrupted' || context.state === 'closed'))) {
        authorized=false;
        if (pending) pending.invalid=true;
        const errors=[];
        for (const voice of [...voices]) attempt(errors, () => context.state === 'closed' ? voice.dispose() : voice.stop());
        if (errors.length) error=new AggregateError(errors, 'Audio loss cleanup failed');
      }
      output.gain.value=0;
      wasRunning=false;
    } else {
      wasRunning=true;
      output.gain.value=authorized ? 1 : 0;
    }
    previousState=context.state;
  }
  function acquire() {
    if (context) return;
    // Called only from activate's accepted trusted listener, never observation.
    const candidate = new AudioContext();
    if (claimed.has(candidate)) throw new Error('AudioContext already owned');
    claimed.add(candidate);
    context=candidate;
    previousState=context.state;
    try {
      output=context.createGain();
      output.gain.value=0; // A context born running still starts unauthorized/muted.
      output.connect(context.destination);
      context.addEventListener('statechange', reconcile);
    } catch (failure) {
      dispose(); // Invalidate and close a partially acquired owned graph.
      throw failure;
    }
  }
  function activate(event) {
    reconcile();
    if (disposed || pending || context?.state === 'closed' || document.hidden || gestureTarget.isConnected === false ||
        !event?.isTrusted || event.currentTarget !== gestureTarget || !gestures.has(event.type) ||
        document.defaultView?.navigator?.userActivation?.isActive === false) return false;
    error=null;
    const token={invalid:false}; pending=token; authorized=true;
    function settle(failure) {
      if (pending !== token) return;
      pending=null;
      if (disposed) return;
      if (failure) {error=failure; authorized=false;}
      if (token.invalid || context?.state !== 'running') authorized=false;
      if (!authorized) {
        const errors=[];
        for (const voice of [...voices]) attempt(errors,()=>voice.stop());
        if (errors.length) error=new AggregateError([...(failure ? [failure] : []),...errors], 'Audio activation cleanup failed');
      }
      reconcile();
    }
    try {
      acquire();
      if (context.state === 'closed') throw new Error('Audio context closed');
      const result=context.resume(); // MUST remain synchronous in the trusted listener.
      if (!result || typeof result.then !== 'function') throw new TypeError('Expected Promise-returning resume');
      Promise.resolve(result).then(() => settle(), settle);
      reconcile();
      return true; // Submission only; actual context.state decides active.
    } catch (failure) { error=failure; settle(failure); return false; }
  }
  function createVoice(buffer, {gain=1,loop=false}={}) {
    live(); bufferOK(buffer);
    if (!gainOK(gain)) throw new TypeError('Expected finite gain in [0, 1]');
    if (typeof loop !== 'boolean') throw new TypeError('Expected boolean loop');
    let node=null, source=null, closed=false;
    function check() { if (closed) throw new Error('Audio voice disposed'); live(); }
    function retire(current, stop) {
      const errors=[];
      attempt(errors,()=>{current.onended=null;});
      if (stop) attempt(errors,()=>current.stop());
      attempt(errors,()=>current.disconnect());
      report(errors);
    }
    function stopSource() {
      const current=source; source=null;
      if (current) retire(current,true);
    }
    const voice={
      get disposed() { return closed; },
      get playing() { reconcile(); return !closed && source!==null; },
      get gain() { return gain; }, get loop() { return loop; },
      play() {
        check(); reconcile();
        if (!authorized || context.state !== 'running') throw new Error('Explicit activation required before playback');
        stopSource();
        let current;
        try {
          current=context.createBufferSource(); current.buffer=buffer; current.loop=loop;
          current.connect(node);
          current.onended=()=>{
            if (source !== current) return;
            source=null;
            try { retire(current,false); } catch (failure) { error=failure; }
          };
          source=current; current.start();
        } catch (failure) {
          source=null;
          if (current) try { retire(current,true); } catch { /* preserve start failure */ }
          throw failure;
        }
      },
      stop() { if (closed) return; stopSource(); },
      setGain(value) {
        check(); if (!gainOK(value)) throw new TypeError('Expected finite gain in [0, 1]');
        node.gain.value=value; gain=value;
      },
      setLoop(value) {
        check(); if (typeof value !== 'boolean') throw new TypeError('Expected boolean loop');
        if (source) source.loop=value; loop=value;
      },
      dispose() {
        if (closed) return;
        closed=true; voices.delete(voice);
        const errors=[];
        attempt(errors,stopSource); if (node) attempt(errors,()=>node.disconnect());
        buffer=null; node=null; report(errors);
      },
    };
    try {
      node=context.createGain(); node.gain.value=gain; node.connect(output); voices.add(voice); return voice;
    } catch (failure) { try { voice.dispose(); } catch { /* preserve construction error */ } throw failure; }
  }
  async function decode(bytes) {
    live();
    if (Object.prototype.toString.call(bytes) !== '[object ArrayBuffer]' || bytes.byteLength === 0)
      throw new TypeError('Expected nonempty encoded ArrayBuffer');
    const buffer=await context.decodeAudioData(bytes);
    live(); bufferOK(buffer); return buffer;
  }
  async function load(loadBytes) {
    live(); if (typeof loadBytes !== 'function') throw new TypeError('Expected explicit asset loader callback');
    const bytes=await loadBytes(); live(); return decode(bytes);
  }
  function dispose() {
    if (disposed) return finished;
    disposed=true; authorized=false; pending=null;
    const errors=[];
    if (output) attempt(errors,()=>{output.gain.value=0;});
    for (const voice of [...voices].reverse()) attempt(errors,()=>voice.dispose());
    if (output) attempt(errors,()=>output.disconnect());
    if (context) attempt(errors,()=>context.removeEventListener('statechange',reconcile));
    let closing;
    if (context && context.state !== 'closed') attempt(errors,()=>{
      closing=context.close();
      if (!closing || typeof closing.then !== 'function') throw new TypeError('Expected Promise-returning close');
    });
    Promise.resolve(closing).then(()=>{
      if (!errors.length && context && context.state !== 'closed') errors.push(new Error('Owned AudioContext close unconfirmed: actual state is not closed'));
      if (errors.length) {const failure=errors.length===1 ? errors[0] : new AggregateError(errors,'Audio cleanup failed'); error=failure; rejectFinished(failure);}
      else resolveFinished();
    },failure=>{errors.push(failure);error=errors.length===1 ? failure : new AggregateError(errors,'Audio cleanup failed');rejectFinished(error);});
    return finished;
  }
  return {activate,createVoice,decode,load,dispose,finished,
    get context() {return context;},
    get active() {reconcile();return !disposed && authorized && context?.state==='running';},
    get state() {reconcile();return disposed ? 'disposed' : context?.state ?? 'uninitialized';},
    get pending() {return !disposed && pending!==null;},
    get disposed() {return disposed;},get error() {return error;},
  };
}
