/** Opt-in page policy, independent of Panda and browser-driver. No globals are
 * read at import. One cooperating owner per explicit document, including while
 * uncancellable requests drain after release/disposal. Never auto-recapture.
 */
const owners = new WeakMap();
const gestures = new Set(['click', 'pointerdown', 'pointerup', 'mousedown', 'mouseup', 'keydown']);

export function createBrowserPointer({ document, canvas }) {
  const view = document?.defaultView;
  if (!document || canvas?.ownerDocument !== document || !view ||
      typeof document.addEventListener !== 'function' || typeof document.removeEventListener !== 'function' ||
      typeof view.addEventListener !== 'function' || typeof view.removeEventListener !== 'function' ||
      typeof document.exitPointerLock !== 'function' || typeof document.hasFocus !== 'function') {
    throw new TypeError('Expected explicit canvas, owner document and window');
  }
  if (owners.has(document)) throw new Error('Pointer document already has an owner');
  if (document.pointerLockElement) throw new Error('Pointer document is already locked');
  let requested = false, disposed = false, owned = false, request = null;
  let state = 'released', dx = 0, dy = 0, exitIssued = false, cleaned = false, error = null;
  let resolveFinished;
  const finished = new Promise(resolve => { resolveFinished = resolve; });
  const token = {};
  owners.set(document, token);
  const bindings = [];
  function reset() { dx = 0; dy = 0; }
  function cleanup() {
    if (!disposed || request || owned || cleaned) return;
    cleaned = true;
    for (const [target, name, fn] of bindings) target.removeEventListener(name, fn);
    if (owners.get(document) === token) owners.delete(document);
    resolveFinished();
  }
  function drain() {
    if (request?.eventDone && request.promiseDone) request = null;
    cleanup();
  }
  function exit() {
    // Never release a sibling/host lock, even during compensation.
    if (exitIssued || document.pointerLockElement !== canvas) return;
    exitIssued = true;
    try { document.exitPointerLock(); }
    catch (failure) { error = failure; exitIssued = false; }
  }
  function reconcile() {
    if (cleaned) return;
    const actual = document.pointerLockElement === canvas;
    if (actual && !owned) {
      owned = true;
      reset();
      if (request) request.eventDone = true;
      // An unsolicited lock is not adopted as intent.
      if (!requested) state = disposed ? 'disposed' : 'releasing';
      else state = 'captured';
    } else if (!actual && owned) {
      owned = false; exitIssued = false;
      requested = false; reset();
      state = disposed ? 'disposed' : 'lost';
    }
    if ((document.hidden || !document.hasFocus() || canvas.isConnected === false) && requested) {
      requested = false; reset(); state = disposed ? 'disposed' : 'lost';
    }
    if (actual && !requested) exit();
    drain();
  }
  function release(next = 'released') {
    requested = false; reset(); state = disposed ? 'disposed' : next;
    reconcile();
    // Retrying release also retries a previously throwing exitPointerLock.
    if (owned) exit();
  }
  function fail(current, failure, eventDone = false) {
    if (request !== current) return;
    // Read actual state before deciding whether an error invalidates intent.
    reconcile();
    if (request !== current) return;
    error = failure;
    if (eventDone) current.eventDone = true;
    // Promise rejection does not drain its separately queued document error.
    // Keep the owner reserved until both channels settle, preventing an old
    // pointerlockerror (which has no request ID) from denying a newer request.
    if (!owned) { requested = false; reset(); state = disposed ? 'disposed' : 'denied'; }
    reconcile();
  }
  function capture(event) {
    reconcile();
    // Call synchronously inside a trusted listener on exactly this canvas.
    // isTrusted is not a security boundary; the browser enforces activation.
    if (disposed || requested || request || owned || document.pointerLockElement ||
        document.hidden || !document.hasFocus() || canvas.isConnected === false ||
        !event?.isTrusted || event.currentTarget !== canvas || !gestures.has(event.type) ||
        view.navigator?.userActivation?.isActive === false || typeof canvas.requestPointerLock !== 'function') return false;
    requested = true; state = 'pending'; error = null; reset();
    const current = { eventDone: false, promiseDone: false };
    request = current;
    try {
      const result = canvas.requestPointerLock(); // Do not await/defer the gesture.
      if (result && typeof result.then === 'function') {
        // Install both handlers immediately. Resolution is NOT lock confirmation.
        Promise.resolve(result).then(() => {
          current.promiseDone = true;
          if (request === current) reconcile();
        }, failure => {
          current.promiseDone = true;
          fail(current, failure);
        });
      } else current.promiseDone = true; // Legacy void API: await the document event.
      reconcile();
      return true;
    } catch (failure) {
      current.promiseDone = true;
      fail(current, failure, true);
      return false;
    }
  }
  function change() { reconcile(); }
  function denied() { if (request) fail(request, new Error('Browser pointerlockerror'), true); }
  function blur() { release('lost'); }
  function visibility() { if (document.hidden) release('lost'); }
  function move(event) {
    reconcile();
    if (!requested || !owned || disposed) return;
    if (typeof event.movementX === 'number' && Number.isFinite(event.movementX) &&
        typeof event.movementY === 'number' && Number.isFinite(event.movementY)) {
      dx += event.movementX; dy += event.movementY;
    }
  }
  function bind(target, name, fn) { target.addEventListener(name, fn); bindings.push([target, name, fn]); }
  try {
    bind(document, 'pointerlockchange', change);
    bind(document, 'pointerlockerror', denied);
    bind(document, 'mousemove', move);
    bind(document, 'visibilitychange', visibility);
    bind(view, 'blur', blur);
  } catch (failure) {
    disposed = true; cleanup(); throw failure;
  }
  function dispose() {
    if (!disposed) {
      disposed = true;
      // Motion/focus listeners stop immediately; only compensation observers remain.
      for (const [target, name, fn] of bindings) {
        if (name !== 'pointerlockchange' && name !== 'pointerlockerror') target.removeEventListener(name, fn);
      }
      release();
    } else reconcile();
    cleanup();
    return finished;
  }
  return {
    capture, release: () => release(), dispose, finished,
    get requested() { reconcile(); return requested; },
    get captured() { reconcile(); return !disposed && requested && owned; },
    get pending() { reconcile(); return request !== null; },
    get state() { reconcile(); return state; },
    get error() { return error; },
    get disposed() { return disposed; },
    consumeMotion() { reconcile(); const result = [dx, dy]; reset(); return result; },
  };
}
