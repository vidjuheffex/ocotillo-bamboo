/** Explicit page adapter. Callbacks must enter Scheme through callScheme.
 * The page transfers application cleanup to close; no global host is discovered.
 * Never await dispose() from inside a callback: it waits for that callback.
 */
export function startBrowserDriver({ requestFrame, cancelFrame, document, step, resetClock, close, resize = () => true }) {
  for (const callback of [requestFrame, cancelFrame, step, resetClock, close, resize]) {
    if (typeof callback !== 'function') throw new TypeError('Expected lifecycle callbacks');
  }
  let pending = null, busy = false, disposed = false, closing = false;
  let suspended = Boolean(document.hidden), reset = true;
  const failures = [];
  let resolveFinished, rejectFinished;
  const finished = new Promise((resolve, reject) => { resolveFinished = resolve; rejectFinished = reject; });
  // The page can observe failures through finished even when disposal is implicit.
  finished.catch(() => {});
  function attempt(fn) { try { fn(); } catch (error) { failures.push(error); } }
  function cancel() {
    const old = pending;
    pending = null; // Invalidate before cancellation: even synchronous stale delivery is inert.
    if (old) attempt(() => cancelFrame(old.id));
  }
  function finish() {
    if (!disposed || busy || closing) return;
    closing = true;
    Promise.resolve().then(close).catch(error => failures.push(error)).then(() => {
      if (failures.length === 1) rejectFinished(failures[0]);
      else if (failures.length) rejectFinished(new AggregateError(failures, `Browser driver cleanup failed: ${failures.map(error => error?.message || String(error)).join('; ')}`));
      else resolveFinished();
    });
  }
  function dispose() {
    if (!disposed) {
      disposed = true;
      cancel();
      attempt(() => document.removeEventListener('visibilitychange', visibility));
    }
    finish();
    return finished;
  }
  function schedule() {
    if (disposed || suspended || busy || pending) return;
    const token = {};
    pending = token;
    try { token.id = requestFrame(() => deliver(token)); }
    catch (error) { failures.push(error); dispose(); }
  }
  async function deliver(token) {
    if (disposed || suspended || busy || pending !== token) return;
    pending = null;
    busy = true;
    try {
      if (reset) {
        reset = false;
        await resetClock();
      }
      // Every asynchronous boundary must recheck lifecycle invalidation.
      if (!disposed && !suspended && !reset) {
        const ready = await resize();
        if (ready === false) reset = true;
        if (!disposed && !suspended && !reset) await step();
      }
    } catch (error) {
      failures.push(error);
      dispose();
    } finally {
      busy = false;
      if (disposed) finish();
      else schedule();
    }
  }
  function suspend() {
    if (disposed) return;
    suspended = true;
    reset = true;
    cancel();
  }
  function resume() {
    if (disposed || document.hidden) return;
    suspended = false;
    schedule();
  }
  function visibility() { if (document.hidden) suspend(); else resume(); }
  try {
    document.addEventListener('visibilitychange', visibility);
    schedule();
  } catch (error) { failures.push(error); dispose(); }
  return { suspend, resume, dispose, finished };
}

/** Measure an untransformed, borderless canvas CSS box. The page explicitly
 * owns native synchronization in resize(size), returning false until ready.
 * Current Panda WebGL policy is one framebuffer pixel per whole CSS pixel.
 * This adapter never writes canvas attributes, lenses or render targets.
 */
export function createCanvasResize({ canvas, devicePixelRatio = () => globalThis.devicePixelRatio, resize }) {
  if (typeof canvas?.getBoundingClientRect !== 'function' ||
      typeof devicePixelRatio !== 'function' || typeof resize !== 'function') {
    throw new TypeError('Expected canvas measurement and resize callbacks');
  }
  let committed = null, disposed = false, busy = false;
  async function measure() {
    if (disposed) return false;
    if (busy) throw new Error('Concurrent canvas resize');
    const { width: cssWidth, height: cssHeight } = canvas.getBoundingClientRect();
    // Panda window dimensions are signed native integers.
    if (![cssWidth, cssHeight].every(n => typeof n === 'number' && Number.isFinite(n) && n >= 0 && n < 2147483648)) {
      throw new RangeError('Invalid canvas dimensions');
    }
    const dpr = devicePixelRatio();
    if (typeof dpr !== 'number' || !Number.isFinite(dpr) || dpr <= 0) throw new RangeError('Invalid device pixel ratio');
    const width = Math.floor(cssWidth), height = Math.floor(cssHeight);
    if (!width || !height) { committed = null; return false; }
    const size = { cssWidth, cssHeight, width, height, devicePixelRatio: dpr, pixelRatio: 1, aspect: width / height };
    const key = JSON.stringify(size);
    if (key === committed) return true;
    busy = true;
    try {
      const ready = await resize(size);
      if (disposed) return false;
      if (ready === false) return false;
      committed = key;
      return true;
    } finally { busy = false; }
  }
  measure.dispose = () => { disposed = true; committed = null; };
  return measure;
}
