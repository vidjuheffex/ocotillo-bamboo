import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createBrowserPointer } from '../tools/browser-pointer.mjs';

function target(extra = {}) {
  const listeners = new Map();
  return { ...extra, listeners,
    addEventListener(n, fn) { if (!listeners.has(n)) listeners.set(n, new Set()); listeners.get(n).add(fn); },
    removeEventListener(n, fn) { listeners.get(n)?.delete(fn); },
    emit(n, e = {}) { for (const fn of [...(listeners.get(n) || [])]) fn(e); },
    count() { return [...listeners.values()].reduce((n, s) => n + s.size, 0); },
  };
}
function deferred() { let resolve, reject; const promise = new Promise((a, b) => { resolve = a; reject = b; }); return { promise, resolve, reject }; }
const flush = async () => { await Promise.resolve(); await Promise.resolve(); };
function fixture(request = () => undefined) {
  const calls = [], window = target({ navigator: { userActivation: { isActive: true } } });
  const document = target({ defaultView: window, hidden: false, pointerLockElement: null, hasFocus: () => true,
    exitPointerLock() { calls.push('exit'); } });
  const canvas = { ownerDocument: document, isConnected: true, requestPointerLock() { calls.push('request'); return request(); } };
  const pointer = createBrowserPointer({ document, canvas });
  const gesture = () => ({ isTrusted: true, type: 'click', currentTarget: canvas });
  const lock = element => { document.pointerLockElement = element; document.emit('pointerlockchange'); };
  return { document, window, canvas, pointer, calls, gesture, lock,
    move(x, y) { document.emit('mousemove', { movementX: x, movementY: y }); } };
}

test('headless import; explicit synchronous gesture only, no automatic requests', async () => {
  const f = fixture(); assert.deepEqual(f.calls, []);
  for (const e of [undefined, {}, { ...f.gesture(), isTrusted: false }, { ...f.gesture(), type: 'mousemove' }, { ...f.gesture(), currentTarget: null }]) {
    assert.equal(f.pointer.capture(e), false);
  }
  f.window.navigator.userActivation.isActive = false;
  assert.equal(f.pointer.capture(f.gesture()), false);
  assert.deepEqual(f.calls, []); await f.pointer.dispose();
});

test('void request intent differs from confirmation; motion consumes and resets on loss/reacquisition', async () => {
  const f = fixture(); assert.equal(f.pointer.capture(f.gesture()), true);
  assert.equal(f.pointer.requested, true); assert.equal(f.pointer.captured, false);
  f.move(90, 80); assert.deepEqual(f.pointer.consumeMotion(), [0, 0]);
  assert.equal(f.pointer.capture(f.gesture()), false);
  f.lock(f.canvas); assert.equal(f.pointer.captured, true);
  assert.deepEqual(f.pointer.consumeMotion(), [0, 0]);
  f.move(3, -2); f.move(4, 1); assert.deepEqual(f.pointer.consumeMotion(), [7, -1]);
  assert.deepEqual(f.pointer.consumeMotion(), [0, 0]);
  f.move(8, 9); f.lock(null); assert.equal(f.pointer.requested, false);
  assert.deepEqual(f.pointer.consumeMotion(), [0, 0]);
  f.window.emit('focus'); assert.deepEqual(f.calls, ['request']);
  f.pointer.capture(f.gesture()); f.lock(f.canvas);
  assert.deepEqual(f.pointer.consumeMotion(), [0, 0]);
  const done = f.pointer.dispose(); f.lock(null); await done;
});

test('Promise fulfillment alone never confirms; release compensates late success', async () => {
  const gate = deferred(), f = fixture(() => gate.promise);
  f.pointer.capture(f.gesture()); gate.resolve(); await flush();
  assert.equal(f.pointer.pending, true); assert.equal(f.pointer.captured, false);
  f.pointer.release(); assert.equal(f.pointer.requested, false);
  assert.deepEqual(f.calls, ['request']);
  assert.equal(f.pointer.capture(f.gesture()), false);
  f.lock(f.canvas); assert.equal(f.pointer.captured, false);
  assert.deepEqual(f.calls, ['request', 'exit']);
  f.lock(null); await f.pointer.dispose();
});

test('dispose pending void request retains compensation observer/ownership until unlock', async () => {
  const f = fixture(); f.pointer.capture(f.gesture());
  const done = f.pointer.dispose(); assert.equal(f.pointer.dispose(), done);
  assert.equal(f.pointer.disposed, true); assert.equal(f.pointer.capture(f.gesture()), false);
  assert.throws(() => createBrowserPointer({ document: f.document, canvas: f.canvas }), /owner/);
  assert.equal(f.document.listeners.get('mousemove').size, 0);
  assert.ok(f.document.count() > 0);
  f.lock(f.canvas); assert.deepEqual(f.calls, ['request', 'exit']);
  f.lock(null); await done; assert.equal(f.document.count(), 0); assert.equal(f.window.count(), 0);
  const replacement = createBrowserPointer({ document: f.document, canvas: f.canvas }); await replacement.dispose();
});

test('denials, throws, error events and stale promise rejections are handled without clobbering state', async () => {
  let gate = deferred(); const f = fixture(() => gate.promise);
  f.pointer.capture(f.gesture()); gate.reject(new Error('denied')); await flush();
  assert.equal(f.pointer.requested, false); assert.equal(f.pointer.state, 'denied');
  assert.equal(f.pointer.capture(f.gesture()), false);
  f.document.emit('pointerlockerror');
  gate = deferred(); f.pointer.capture(f.gesture()); f.lock(f.canvas);
  gate.reject(new Error('stale rejection')); await flush();
  assert.equal(f.pointer.captured, true); assert.equal(f.pointer.requested, true);
  f.lock(null); gate = deferred(); f.pointer.capture(f.gesture());
  f.document.emit('pointerlockerror'); assert.equal(f.pointer.requested, false);
  assert.equal(f.pointer.capture(f.gesture()), false); // Promise still draining.
  gate.resolve(); await flush(); await f.pointer.dispose();
  const g = fixture(() => { throw new Error('sync denied'); });
  assert.equal(g.pointer.capture(g.gesture()), false); assert.equal(g.pointer.state, 'denied');
  await g.pointer.dispose();
});

test('focus/visibility loss clears intent and samples, compensates pending, never recaptures', async () => {
  for (const kind of ['blur', 'hidden']) {
    const f = fixture(); f.pointer.capture(f.gesture());
    if (kind === 'blur') f.window.emit('blur');
    else { f.document.hidden = true; f.document.emit('visibilitychange'); }
    assert.equal(f.pointer.requested, false);
    f.lock(f.canvas); assert.deepEqual(f.calls, ['request', 'exit']);
    f.lock(null); f.document.hidden = false; f.document.emit('visibilitychange'); f.window.emit('focus');
    assert.equal(f.pointer.requested, false); assert.equal(f.calls.length, 2);
    await f.pointer.dispose();
  }
  const f = fixture(); f.pointer.capture(f.gesture()); f.lock(f.canvas); f.move(2, 4);
  f.window.emit('blur'); assert.deepEqual(f.pointer.consumeMotion(), [0, 0]);
  f.lock(null); await f.pointer.dispose();
});

test('explicit ownership agreement, sibling/host lock isolation and no implicit adoption', async () => {
  const f = fixture(), sibling = { ownerDocument: f.document, isConnected: true, requestPointerLock() {} };
  assert.throws(() => createBrowserPointer({ document: f.document, canvas: sibling }), /owner/);
  f.lock(sibling); assert.equal(f.pointer.capture(f.gesture()), false);
  f.pointer.release(); assert.deepEqual(f.calls, []); await f.pointer.dispose();
  assert.throws(() => createBrowserPointer({ document: f.document, canvas: sibling }), /locked/);
  assert.throws(() => createBrowserPointer({ document: {}, canvas: sibling }), /document/);
});

test('late promises cannot erase newer intent, overlap blocked until event and promise settle', async () => {
  let gate = deferred(); const f = fixture(() => gate.promise);
  f.pointer.capture(f.gesture()); f.lock(f.canvas); f.lock(null);
  assert.equal(f.pointer.capture(f.gesture()), false);
  gate.resolve(); await flush(); gate = deferred(); f.pointer.capture(f.gesture());
  assert.equal(f.pointer.requested, true); assert.equal(f.calls.length, 2);
  const done = f.pointer.dispose(); gate.reject(new Error('after disposal')); await flush();
  f.document.emit('pointerlockerror'); await done;
  assert.equal(f.document.count(), 0);
});

test('foreign lock while request pending is never released; late own success still compensated', async () => {
  const f = fixture(); f.pointer.capture(f.gesture()); f.pointer.release();
  const host = {}; f.lock(host); assert.deepEqual(f.calls, ['request']);
  const done = f.pointer.dispose(); f.lock(f.canvas); assert.deepEqual(f.calls, ['request', 'exit']);
  f.lock(host); await done; assert.equal(f.document.pointerLockElement, host);
});

test('unsupported request, unfocused/disconnected canvas and invalid motion stay inert', async () => {
  const f = fixture(); f.canvas.requestPointerLock = undefined;
  assert.equal(f.pointer.capture(f.gesture()), false);
  f.canvas.requestPointerLock = () => f.calls.push('request');
  f.canvas.isConnected = false; assert.equal(f.pointer.capture(f.gesture()), false);
  f.canvas.isConnected = true; f.document.hasFocus = () => false;
  assert.equal(f.pointer.capture(f.gesture()), false);
  f.document.hasFocus = () => true; f.pointer.capture(f.gesture()); f.lock(f.canvas);
  f.move(NaN, 1); f.move(2, Infinity); f.move('2', 3);
  assert.deepEqual(f.pointer.consumeMotion(), [0, 0]);
  f.document.pointerLockElement = null; // Reads reconcile even before queued change event.
  assert.equal(f.pointer.captured, false); assert.equal(f.pointer.requested, false);
  await f.pointer.dispose();
});

test('actual snapshot precedes queued error; disposal waits for success Promise after unlock', async () => {
  const gate = deferred(), f = fixture(() => gate.promise);
  f.pointer.capture(f.gesture()); f.document.pointerLockElement = f.canvas;
  f.document.emit('pointerlockerror');
  assert.equal(f.pointer.captured, true); assert.deepEqual(f.calls, ['request']);
  const done = f.pointer.dispose(); f.lock(null);
  assert.throws(() => createBrowserPointer({ document: f.document, canvas: f.canvas }), /owner/);
  gate.resolve(); await done;
  assert.equal(f.document.count(), 0);
});

test('unsolicited own lock is compensated, failed exit can retry, foreign lock survives', async () => {
  const f = fixture(); let attempts = 0;
  f.document.exitPointerLock = () => { if (++attempts === 1) throw new Error('exit failed'); };
  f.lock(f.canvas);
  assert.equal(attempts, 1); assert.match(f.pointer.error.message, /exit failed/);
  f.pointer.release(); assert.equal(attempts, 2);
  f.lock({}); await f.pointer.dispose(); assert.equal(attempts, 2);
});

test('lost focus or detached canvas discovered by read discards buffered motion', async () => {
  for (const detached of [true, false]) {
    const f = fixture(); f.pointer.capture(f.gesture()); f.lock(f.canvas); f.move(4, 8);
    if (detached) f.canvas.isConnected = false; else f.document.hasFocus = () => false;
    assert.deepEqual(f.pointer.consumeMotion(), [0, 0]); assert.equal(f.pointer.requested, false);
    assert.deepEqual(f.calls, ['request', 'exit']); f.lock(null); await f.pointer.dispose();
  }
});

test('ambiguous missed transitions retain compensation guard instead of guessing completion', () => {
  const f = fixture(); f.pointer.capture(f.gesture());
  // The browser event has no historical target or request ID. Null could mean
  // a missed acquisition/loss OR an unrelated change while still pending.
  f.lock(null); f.lock(null); f.pointer.release();
  assert.equal(f.pointer.pending, true);
  f.lock(f.canvas); assert.deepEqual(f.calls, ['request', 'exit']);
  f.lock(null); return f.pointer.dispose();
});
