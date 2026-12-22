import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createBrowserFullscreen } from '../tools/browser-fullscreen.mjs';

function target(extra = {}) {
  const listeners = new Map();
  return { ...extra, listeners,
    addEventListener(n, fn) { if (!listeners.has(n)) listeners.set(n, new Set()); listeners.get(n).add(fn); },
    removeEventListener(n, fn) { listeners.get(n)?.delete(fn); },
    emit(n, event = {}) { for (const fn of [...(listeners.get(n) || [])]) fn(event); },
    count() { return [...listeners.values()].reduce((n, s) => n + s.size, 0); },
  };
}
function deferred() { let resolve, reject; const promise = new Promise((a, b) => { resolve = a; reject = b; }); return { promise, resolve, reject }; }
const flush = async () => { await Promise.resolve(); await Promise.resolve(); };
function fixture() {
  const entry = deferred(), exit = deferred(), calls = [];
  const document = target({ fullscreenElement: null, fullscreenEnabled: true, hidden: false,
    defaultView: { navigator: { userActivation: { isActive: true } } },
    exitFullscreen() { calls.push('exit'); return exit.promise; } });
  const element = { ownerDocument: document, isConnected: true, getRootNode: () => document,
    requestFullscreen() { calls.push('request'); return entry.promise; } };
  const control = { ownerDocument: document, isConnected: true };
  const options = { document, element, gestureTarget: control };
  const fullscreen = createBrowserFullscreen(options);
  return { document, element, control, options, fullscreen, entry, exit, calls,
    gesture: () => ({ isTrusted: true, type: 'click', currentTarget: control }),
    actual(value, notify = true) { document.fullscreenElement = value; if (notify) document.emit('fullscreenchange', { target: value || document }); },
    async leave() { this.actual(null); exit.resolve(); await flush(); await fullscreen.dispose(); },
  };
}

test('headless import and synchronous explicit trusted gesture only; no automatic entry', async () => {
  const f = fixture();
  for (const e of [undefined, {}, { ...f.gesture(), isTrusted: false }, { ...f.gesture(), type: 'mousemove' }, { ...f.gesture(), currentTarget: f.element }]) assert.equal(f.fullscreen.request(e), false);
  f.document.defaultView.navigator.userActivation.isActive = false;
  assert.equal(f.fullscreen.request(f.gesture()), false);
  assert.deepEqual(f.calls, []);
  f.document.defaultView.navigator.userActivation.isActive = true;
  assert.equal(f.fullscreen.request(f.gesture()), true); assert.deepEqual(f.calls, ['request']);
  assert.equal(f.fullscreen.requested, true); assert.equal(f.fullscreen.active, false);
  assert.equal(f.fullscreen.request(f.gesture()), false);
  f.entry.reject(new Error('denied')); await flush(); await f.fullscreen.dispose();
});

test('fulfillment alone is not confirmation and needs no subsequent event', async () => {
  const f = fixture(); f.fullscreen.request(f.gesture()); f.entry.resolve(); await flush();
  assert.equal(f.fullscreen.active, false); assert.equal(f.fullscreen.pending, false);
  assert.equal(f.fullscreen.requested, false); await f.fullscreen.dispose();
});

for (const eventFirst of [true, false]) test(`success snapshots confirm with either event ordering (${eventFirst})`, async () => {
  const f = fixture(); f.fullscreen.request(f.gesture()); f.actual(f.element, eventFirst);
  if (eventFirst) assert.equal(f.fullscreen.active, true);
  f.entry.resolve(); await flush();
  assert.equal(f.fullscreen.active, true); assert.equal(f.fullscreen.pending, false);
  f.document.emit('fullscreenchange', { target: f.element });
  f.fullscreen.release(); assert.deepEqual(f.calls, ['request', 'exit']);
  assert.equal(f.fullscreen.requested, false); assert.equal(f.fullscreen.active, true);
  await f.leave();
});

for (const eventFirst of [true, false]) test(`rejection/error bubbling order (${eventFirst}); errors never settle requests`, async () => {
  const f = fixture(); f.fullscreen.request(f.gesture());
  if (eventFirst) f.document.emit('fullscreenerror', { target: f.element });
  assert.equal(f.fullscreen.pending, true);
  f.entry.reject(new Error('denial')); await flush();
  assert.equal(f.fullscreen.pending, false); assert.equal(f.fullscreen.state, 'denied');
  assert.match(f.fullscreen.error.message, /denial/);
  // A queued old element-originated error cannot deny this newer operation.
  const next = deferred(); f.element.requestFullscreen = () => next.promise;
  assert.equal(f.fullscreen.request(f.gesture()), true);
  f.document.emit('fullscreenerror', { target: f.element });
  assert.equal(f.fullscreen.requested, true);
  next.reject(new Error('new denial')); await flush(); await f.fullscreen.dispose();
  assert.equal(f.document.count(), 0);
});

test('actual state wins stale rejection; Escape/loss never reenters', async () => {
  const f = fixture(); f.fullscreen.request(f.gesture()); f.actual(f.element, false);
  f.entry.reject(new Error('inconsistent stale rejection')); await flush();
  assert.equal(f.fullscreen.active, true); assert.equal(f.fullscreen.requested, true);
  f.actual(null); assert.equal(f.fullscreen.active, false); assert.equal(f.fullscreen.requested, false);
  f.document.emit('fullscreenchange'); assert.deepEqual(f.calls, ['request']); await f.fullscreen.dispose();
});

for (const disposing of [false, true]) test(`pending ${disposing ? 'dispose' : 'release'} compensates late acquisition, drains exit Promise`, async () => {
  const f = fixture(); f.fullscreen.request(f.gesture());
  const done = disposing ? f.fullscreen.dispose() : (f.fullscreen.release(), null);
  assert.equal(f.fullscreen.requested, false);
  assert.throws(() => createBrowserFullscreen(f.options), /owner/);
  f.actual(f.element); assert.deepEqual(f.calls, ['request', 'exit']);
  assert.equal(f.fullscreen.active, true); // Actual, even during compensation/disposal.
  f.actual(null); f.entry.resolve(); await flush();
  assert.throws(() => createBrowserFullscreen(f.options), /owner/);
  f.exit.resolve(); await flush(); await (done || f.fullscreen.dispose());
  assert.equal(f.document.count(), 0);
  const replacement = createBrowserFullscreen(f.options); await replacement.dispose();
});

test('foreign preexisting fullscreen rejected; nested foreign top is never exited or assumed removed', async () => {
  const f = fixture(), foreign = {};
  f.actual(foreign); assert.equal(f.fullscreen.request(f.gesture()), false);
  f.fullscreen.release(); assert.deepEqual(f.calls, []);
  f.actual(null); f.fullscreen.request(f.gesture()); f.actual(f.element); f.entry.resolve(); await flush();
  f.actual(foreign); assert.equal(f.fullscreen.active, false); assert.equal(f.fullscreen.requested, false);
  const done = f.fullscreen.dispose(); let finished = false; done.then(() => { finished = true; }); await flush();
  assert.equal(finished, false); assert.deepEqual(f.calls, ['request']);
  // Foreign overlay pops: the still-owned element resurfaces; only now exit.
  f.actual(f.element); assert.deepEqual(f.calls, ['request', 'exit']);
  f.actual(foreign); f.exit.resolve(); await flush(); assert.equal(finished, false);
  f.actual(null); await done; assert.equal(f.document.count(), 0);
  f.actual(foreign); assert.throws(() => createBrowserFullscreen(f.options), /fullscreen/);
});

test('foreign transition while pending cannot cancel request or trigger foreign exit', async () => {
  const f = fixture(); f.fullscreen.request(f.gesture()); f.fullscreen.release();
  const foreign = {}; f.actual(foreign); const done = f.fullscreen.dispose();
  assert.deepEqual(f.calls, ['request']);
  f.entry.reject(new Error('failed')); await done;
  assert.equal(f.document.fullscreenElement, foreign); assert.equal(f.document.count(), 0);
});

test('throws and rejection without error event drain; failed exit retries explicitly, no unhandled rejection', async () => {
  const f = fixture(); f.element.requestFullscreen = () => { throw new Error('sync'); };
  assert.equal(f.fullscreen.request(f.gesture()), false); assert.equal(f.fullscreen.state, 'denied');
  f.element.requestFullscreen = () => f.entry.promise;
  f.fullscreen.request(f.gesture()); f.actual(f.element); f.entry.resolve(); await flush();
  let attempts = 0;
  f.document.exitFullscreen = () => { attempts++; return Promise.reject(new Error('exit denied')); };
  f.fullscreen.release(); await flush(); assert.equal(attempts, 1);
  assert.equal(f.fullscreen.active, true); assert.match(f.fullscreen.error.message, /exit denied/);
  f.fullscreen.release(); await flush(); assert.equal(attempts, 2);
  f.document.exitFullscreen = () => { throw new Error('exit throw'); };
  f.fullscreen.release(); assert.match(f.fullscreen.error.message, /exit throw/);
  f.actual(null); await f.fullscreen.dispose();
});

test('unsupported/hidden/disconnected/shadow elements are predictable and side-effect free', async () => {
  const f = fixture();
  f.document.fullscreenEnabled = false; assert.equal(f.fullscreen.supported, false); assert.equal(f.fullscreen.request(f.gesture()), false);
  f.document.fullscreenEnabled = true; f.document.hidden = true; assert.equal(f.fullscreen.request(f.gesture()), false);
  f.document.hidden = false; f.element.isConnected = false; assert.equal(f.fullscreen.request(f.gesture()), false);
  f.element.isConnected = true; f.element.getRootNode = () => ({}); assert.equal(f.fullscreen.request(f.gesture()), false);
  f.element.getRootNode = () => f.document; f.element.requestFullscreen = undefined;
  assert.equal(f.fullscreen.supported, false); assert.equal(f.fullscreen.request(f.gesture()), false);
  assert.deepEqual(f.calls, []); await f.fullscreen.dispose();
});

test('non-Promise outcome is unsupported and retains only compensation guard until observed acquisition', async () => {
  const f = fixture(); f.element.requestFullscreen = () => undefined;
  assert.equal(f.fullscreen.request(f.gesture()), false); assert.equal(f.fullscreen.requested, false);
  assert.equal(f.fullscreen.pending, true); const done = f.fullscreen.dispose();
  f.document.emit('fullscreenerror', { target: f.element }); assert.equal(f.fullscreen.pending, true);
  f.actual(f.element); assert.deepEqual(f.calls, ['exit']); f.actual(null); f.exit.resolve(); await done;
});

test('idempotent idle cleanup preserves host listeners and constructor rollback releases reservation', async () => {
  const f = fixture(); const host = () => {}; f.document.addEventListener('fullscreenchange', host);
  const done = f.fullscreen.dispose(); assert.equal(f.fullscreen.dispose(), done); await done;
  assert.equal(f.document.count(), 1); assert.ok(f.document.listeners.get('fullscreenchange').has(host));
  const add = f.document.addEventListener;
  f.document.addEventListener = function(n, fn) { add.call(this, n, fn); throw new Error('registration failed'); };
  assert.throws(() => createBrowserFullscreen(f.options), /registration failed/);
  assert.equal(f.document.count(), 1);
  f.document.addEventListener = add;
  const replacement = createBrowserFullscreen(f.options); await replacement.dispose(); assert.equal(f.document.count(), 1);
});

test('fulfilled request obscured before first observation retains stack compensation authority', async () => {
  const f = fixture(), foreign = {};
  f.fullscreen.request(f.gesture()); f.actual(foreign, false);
  f.entry.resolve(); await flush();
  assert.equal(f.fullscreen.requested, false); assert.equal(f.fullscreen.active, false);
  const done = f.fullscreen.dispose();
  assert.throws(() => createBrowserFullscreen(f.options), /owner/);
  assert.deepEqual(f.calls, ['request']);
  f.actual(f.element); assert.deepEqual(f.calls, ['request', 'exit']); await f.leave(); await done;
});

test('unsolicited own acquisition is not adopted as intent and only own top is compensated', async () => {
  const f = fixture(); f.actual(f.element);
  assert.equal(f.fullscreen.requested, false); assert.equal(f.fullscreen.active, true);
  assert.deepEqual(f.calls, ['exit']); await f.leave();
});
