/** Explicit checkout page policy; no globals read on import. Standard unprefixed,
 * Promise-returning Fullscreen API only. One cooperative owner per document.
 * Fullscreen is independent of pointer lock, rendering and buffer sizes.
 */
const owners = new WeakMap();
const gestures = new Set(['click', 'pointerdown', 'pointerup', 'mousedown', 'mouseup', 'keydown']);

export function createBrowserFullscreen({ document, element, gestureTarget }) {
  if (!document || element?.ownerDocument !== document || gestureTarget?.ownerDocument !== document ||
      typeof element.getRootNode !== 'function' || element.getRootNode() !== document ||
      typeof document.addEventListener !== 'function' || typeof document.removeEventListener !== 'function') {
    throw new TypeError('Expected explicit light-DOM element, gestureTarget and owner document');
  }
  if (owners.has(document)) throw new Error('Fullscreen document already has an owner');
  if (document.fullscreenElement) throw new Error('Document is already fullscreen');
  let requested = false, disposed = false, request = null, exiting = null;
  let residual = false, previous = null, exitAttempted = false, cleaned = false;
  let state = 'released', error = null, resolveFinished;
  const finished = new Promise(resolve => { resolveFinished = resolve; });
  const token = {};
  owners.set(document, token);
  function supported() {
    return document.fullscreenEnabled === true && typeof element.requestFullscreen === 'function' &&
      typeof document.exitFullscreen === 'function';
  }
  function cleanup() {
    if (!disposed || request || exiting || residual || document.fullscreenElement === element || cleaned) return;
    cleaned = true;
    document.removeEventListener('fullscreenchange', change);
    if (owners.get(document) === token) owners.delete(document);
    resolveFinished();
  }
  function exit() {
    // The API can pop stacks/affect descendant documents. This identity check is
    // necessary, but safe restoration ALSO requires the cooperative contract.
    if (exiting || exitAttempted || document.fullscreenElement !== element) return;
    exitAttempted = true;
    const current = {};
    exiting = current;
    try {
      const result = document.exitFullscreen();
      if (!result || typeof result.then !== 'function') {
        error = new TypeError('Expected Promise-returning exitFullscreen');
        exiting = null;
        return;
      }
      Promise.resolve(result).then(() => settleExit(current), failure => settleExit(current, failure));
    } catch (failure) { error = failure; exiting = null; }
  }
  function settleExit(current, failure) {
    if (exiting !== current) return;
    exiting = null;
    if (failure) error = failure;
    reconcile(); // Fulfillment is not proof that own or foreign stacks are gone.
  }
  function reconcile() {
    if (cleaned) return;
    const actual = document.fullscreenElement;
    if (actual === element) {
      residual = true;
      if (previous !== element) exitAttempted = false;
      if (request?.unknown) request = null; // Unsupported void API: observation only.
      if (requested) state = 'active';
    } else {
      if (previous === element) {
        requested = false;
        if (!disposed) state = 'lost';
      }
      // Foreign topmost fullscreen may hide our still-flagged element. Only an
      // empty document proves that no own stack entry remains in this document.
      if (actual === null) residual = false;
    }
    previous = actual;
    if (actual === element && !requested) exit();
    cleanup();
  }
  function settleRequest(current, failure) {
    if (request !== current) return;
    reconcile();
    request = null;
    if (failure) error = failure;
    // State changes precede fulfillment. A foreign top now can conceal an own
    // acquisition that occurred between observations; do not discard its guard.
    if (!failure && document.fullscreenElement && document.fullscreenElement !== element) residual = true;
    if (document.fullscreenElement !== element) {
      requested = false;
      if (!disposed) state = failure ? 'denied' : 'unconfirmed';
    }
    reconcile();
  }
  function requestFullscreen(event) {
    reconcile();
    // Not a security boundary. Call only in the currently executing listener;
    // browser activation validation is authoritative (including consumed activation).
    if (disposed || requested || request || exiting || residual || document.fullscreenElement || !supported() ||
        document.hidden || element.isConnected === false || gestureTarget.isConnected === false ||
        element.getRootNode() !== document || !event?.isTrusted || event.currentTarget !== gestureTarget ||
        !gestures.has(event.type) || document.defaultView?.navigator?.userActivation?.isActive === false) return false;
    requested = true; state = 'pending'; error = null;
    const current = {};
    request = current;
    try {
      const result = element.requestFullscreen(); // Synchronous within explicit gesture.
      if (!result || typeof result.then !== 'function') {
        // Cancellation is unavailable. Do not guess that an unsupported legacy
        // implementation did nothing: retain a minimal late-acquisition guard.
        current.unknown = true;
        requested = false; state = 'unconfirmed';
        error = new TypeError('Expected Promise-returning requestFullscreen');
        reconcile();
        return false;
      }
      // Unlike Pointer Lock, rejection may have NO error event, while queued old
      // errors may arrive after a newer request. Never use fullscreenerror as an
      // operation completion signal. Native Promise handlers consume all failures.
      Promise.resolve(result).then(() => settleRequest(current), failure => settleRequest(current, failure));
      reconcile();
      return true;
    } catch (failure) { settleRequest(current, failure); return false; }
  }
  function release() {
    requested = false;
    state = disposed ? 'disposed' : 'released';
    if (!exiting) exitAttempted = false; // Explicit retry after throw/rejection.
    reconcile();
  }
  function change() { reconcile(); }
  try { document.addEventListener('fullscreenchange', change); }
  catch (failure) {
    // Also remove when a custom target installs the listener and then throws.
    try { document.removeEventListener('fullscreenchange', change); }
    finally { owners.delete(document); }
    throw failure;
  }
  function dispose() {
    if (!disposed) { disposed = true; release(); }
    else { if (!exiting) exitAttempted = false; reconcile(); }
    cleanup();
    return finished;
  }
  return {
    request: requestFullscreen, release, dispose, finished,
    get supported() { return supported(); },
    get requested() { reconcile(); return requested; },
    // Actual topmost identity, even while releasing or disposed. NOT intent.
    get active() { reconcile(); return document.fullscreenElement === element; },
    get pending() { reconcile(); return request !== null || exiting !== null; },
    get state() { reconcile(); return state; },
    get error() { return error; },
    get disposed() { return disposed; },
  };
}
