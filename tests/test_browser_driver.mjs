import { test } from 'node:test';
import assert from 'node:assert/strict';
import { startBrowserDriver } from '../tools/browser-driver.mjs';

function fixture(overrides = {}) {
  let next = 0;
  const queued = new Map(), listeners = new Set(), events = [];
  const document = {
    hidden: false,
    addEventListener(name, fn) { assert.equal(name, 'visibilitychange'); listeners.add(fn); },
    removeEventListener(name, fn) { listeners.delete(fn); },
  };
  const driver = startBrowserDriver({
    requestFrame(fn) { queued.set(++next, fn); return next; },
    cancelFrame(id) { queued.delete(id); }, document,
    resetClock() { events.push('reset'); },
    step() { events.push('step'); }, close() { events.push('close'); },
    ...overrides,
  });
  return { driver, queued, events, listeners, document,
    async tick() { const [id, fn] = queued.entries().next().value; queued.delete(id); await fn(42); },
    visibility(hidden) { document.hidden = hidden; for (const fn of listeners) fn(); },
  };
}
function deferred() { let resolve; const promise = new Promise(r => { resolve = r; }); return { promise, resolve }; }

test('returns promptly, retains callbacks, one step per RAF, idempotent cleanup', async () => {
  const f = fixture();
  assert.deepEqual(f.events, []);
  assert.equal(f.queued.size, 1);
  f.driver.resume();
  assert.equal(f.queued.size, 1);
  await f.tick(); await f.tick();
  assert.deepEqual(f.events, ['reset', 'step', 'step']);
  assert.equal(f.queued.size, 1);
  const stale = [...f.queued.values()][0];
  const closing = f.driver.dispose();
  assert.equal(f.driver.dispose(), closing);
  await closing; await f.driver.finished;
  await stale(); f.driver.resume();
  assert.deepEqual(f.events, ['reset', 'step', 'step', 'close']);
  assert.equal(f.queued.size, 0); assert.equal(f.listeners.size, 0);
});

test('visibility cancels, ignores stale delivery, resets once on resume', async () => {
  const f = fixture(); await f.tick();
  const stale = [...f.queued.values()][0];
  f.visibility(true); assert.equal(f.queued.size, 0);
  await stale(); f.visibility(false); f.visibility(false);
  assert.equal(f.queued.size, 1);
  await f.tick();
  assert.deepEqual(f.events, ['reset', 'step', 'reset', 'step']);
  await f.driver.dispose();
});

test('initially hidden never schedules until visible', async () => {
  const document = new EventTarget(); document.hidden = true;
  const f = fixture({ document });
  assert.equal(f.queued.size, 0);
  document.hidden = false; document.dispatchEvent(new Event('visibilitychange'));
  await f.tick(); assert.deepEqual(f.events, ['reset', 'step']);
  await f.driver.dispose();
});

test('async dispatch cannot overlap, duplicate delivery ignored, resume while busy', async () => {
  const gate = deferred(); let calls = 0;
  const f = fixture({ step: async () => { calls++; await gate.promise; } });
  const [id, fn] = f.queued.entries().next().value; f.queued.delete(id);
  const running = fn(); await Promise.resolve(); await Promise.resolve();
  assert.equal(calls, 1); assert.equal(f.queued.size, 0);
  await fn(); assert.equal(calls, 1);
  f.driver.suspend(); f.driver.resume(); assert.equal(f.queued.size, 0);
  gate.resolve(); await running;
  assert.equal(f.queued.size, 1);
  await f.tick(); assert.equal(calls, 2);
  assert.deepEqual(f.events, ['reset', 'reset']);
  await f.driver.dispose();
});

test('dispose during callback defers close until dispatch settles', async () => {
  const gate = deferred(); let disposal; let f;
  f = fixture({ step: async () => { disposal = f.driver.dispose(); await gate.promise; } });
  const running = f.tick(); await Promise.resolve(); await Promise.resolve();
  assert.equal(f.listeners.size, 0); assert.equal(f.queued.size, 0);
  assert.deepEqual(f.events, ['reset']);
  gate.resolve(); await running; await disposal;
  assert.deepEqual(f.events, ['reset', 'close']);
});

test('suspend during async reset prevents step; resume resets actual callback again', async () => {
  const gate = deferred(); let resets = 0;
  const f = fixture({ resetClock: async () => { resets++; await gate.promise; } });
  const running = f.tick(); f.driver.suspend(); f.driver.resume();
  gate.resolve(); await running;
  assert.deepEqual(f.events, []);
  await f.tick(); assert.equal(resets, 2); assert.deepEqual(f.events, ['step']);
  await f.driver.dispose();
});

test('callback failure closes once and rejects finished', async () => {
  const error = new Error('frame failed');
  const f = fixture({ step() { throw error; } });
  await f.tick();
  await assert.rejects(f.driver.finished, e => e === error);
  await assert.rejects(f.driver.dispose(), e => e === error);
  assert.deepEqual(f.events, ['reset', 'close']);
  assert.equal(f.listeners.size, 0); assert.equal(f.queued.size, 0);
});

test('cleanup failure rejects but remains terminal', async () => {
  let closes = 0;
  const f = fixture({ close() { closes++; throw new Error('close failed'); } });
  await assert.rejects(f.driver.dispose(), /close failed/);
  await assert.rejects(f.driver.dispose(), /close failed/);
  assert.equal(closes, 1); assert.equal(f.listeners.size, 0);
});

test('disposal invalidates stale delivery even when cancellation and listener cleanup fail', async () => {
  let calls = 0, stale;
  const driver = startBrowserDriver({
    document: { hidden: false, addEventListener() {}, removeEventListener() { throw new Error('listener'); } },
    requestFrame(fn) { stale = fn; return 1; },
    cancelFrame() { throw new Error('cancel'); },
    resetClock() {}, step() { calls++; }, close() { calls += 10; },
  });
  await assert.rejects(driver.dispose(), AggregateError);
  await stale();
  assert.equal(calls, 10);
});

test('dispose during asynchronous clock reset never steps', async () => {
  const gate = deferred();
  const f = fixture({ resetClock: () => gate.promise });
  const running = f.tick(); const closing = f.driver.dispose();
  gate.resolve(); await running; await closing;
  assert.deepEqual(f.events, ['close']);
});

test('reset failure never steps and still closes', async () => {
  const f = fixture({ resetClock() { throw new Error('reset failed'); } });
  await f.tick();
  await assert.rejects(f.driver.finished, /reset failed/);
  assert.deepEqual(f.events, ['close']);
});

test('request failure cleans listener and closes without a frame', async () => {
  const f = fixture({ requestFrame() { throw new Error('request failed'); } });
  await assert.rejects(f.driver.finished, /request failed/);
  assert.deepEqual(f.events, ['close']);
  assert.equal(f.listeners.size, 0);
});

// Resize is page-owned: the adapter measures only; Panda's CSS observer owns
// native/backing synchronization. No borrowed canvas/target/lens is mutated.
test('canvas measurements validate DPR, distinguish logical/backing size and avoid redundant callbacks', async () => {
  const { createCanvasResize } = await import('../tools/browser-driver.mjs');
  let width = 120.9, height = 60.8, dpr = 2; const sizes = [];
  const canvas = { getBoundingClientRect: () => ({ width, height }), width: 7, height: 9 };
  const resize = createCanvasResize({ canvas, devicePixelRatio: () => dpr,
    resize: size => sizes.push(size) });
  assert.equal(await resize(), true); assert.equal(await resize(), true);
  assert.equal(sizes.length, 1);
  assert.deepEqual(sizes[0], { cssWidth: 120.9, cssHeight: 60.8, width: 120, height: 60,
    devicePixelRatio: 2, pixelRatio: 1, aspect: 2 });
  dpr = 3; await resize(); assert.equal(sizes.length, 2);
  assert.equal(sizes[1].width, 120); // Current native backend is explicitly DPR=1.
  width = 40; height = 80; await resize(); assert.equal(sizes[2].aspect, 0.5);
  assert.deepEqual([canvas.width, canvas.height], [7, 9]);
  resize.dispose(); assert.equal(await resize(), false); assert.equal(sizes.length, 3);
});

test('zero/subpixel/hidden size skips native requests and recovers; invalid measurements fail before callback', async () => {
  const { createCanvasResize } = await import('../tools/browser-driver.mjs');
  let width = 0, height = 50, dpr = 1, calls = 0;
  const resize = createCanvasResize({ canvas: { getBoundingClientRect: () => ({ width, height }) },
    devicePixelRatio: () => dpr, resize() { calls++; } });
  assert.equal(await resize(), false);
  width = 0.5; assert.equal(await resize(), false); assert.equal(calls, 0);
  width = 100; assert.equal(await resize(), true);
  width = 0; assert.equal(await resize(), false);
  width = 100; assert.equal(await resize(), true); assert.equal(calls, 2);
  for (const bad of [-1, NaN, Infinity, '100', 2147483648]) {
    width = bad; await assert.rejects(resize(), /dimensions/);
  }
  width = 100;
  for (const bad of [0, -1, NaN, Infinity, '2']) {
    dpr = bad; await assert.rejects(resize(), /pixel ratio/);
  }
  assert.equal(calls, 2);
});

test('native readiness retries without committing; rejected callback leaves previous committed size', async () => {
  const { createCanvasResize } = await import('../tools/browser-driver.mjs');
  let calls = 0;
  const resize = createCanvasResize({ canvas: { getBoundingClientRect: () => ({ width: 80, height: 40 }) },
    devicePixelRatio: () => 1, resize() { calls++; if (calls === 1) return false;
      if (calls === 2) throw new Error('candidate failed'); } });
  assert.equal(await resize(), false);
  await assert.rejects(resize(), /candidate failed/);
  assert.equal(await resize(), true); await resize(); assert.equal(calls, 3);
});

test('resize is serialized before step; hidden size resets clock on recovery and disposal waits', async () => {
  const gate = deferred(); let ready = false, calls = 0;
  const f = fixture({ resize: async () => { calls++; await gate.promise; return ready; } });
  const running = f.tick(); await Promise.resolve(); await Promise.resolve();
  assert.equal(calls, 1); assert.equal(f.queued.size, 0);
  gate.resolve(); await running; assert.deepEqual(f.events, ['reset']);
  ready = true; await f.tick(); assert.deepEqual(f.events, ['reset', 'reset', 'step']);
  await f.driver.dispose();
  const blocked = deferred(); let cleaned = false;
  const g = fixture({ resize: () => blocked.promise, close() { cleaned = true; } });
  const pending = g.tick(); await Promise.resolve(); await Promise.resolve();
  const closing = g.driver.dispose(); assert.equal(cleaned, false);
  blocked.resolve(true); await pending; await closing;
  assert.equal(cleaned, true); assert.deepEqual(g.events, ['reset']);
});

test('resize failure closes without step, while suspension during resize invalidates delivery', async () => {
  const f = fixture({ resize() { throw new Error('resize failed'); } });
  await f.tick(); await assert.rejects(f.driver.finished, /resize failed/);
  assert.deepEqual(f.events, ['reset', 'close']);
  const gate = deferred(); const g = fixture({ resize: () => gate.promise });
  const running = g.tick(); await Promise.resolve(); await Promise.resolve();
  g.driver.suspend(); g.driver.resume(); gate.resolve(true); await running;
  assert.deepEqual(g.events, ['reset']);
  await g.tick(); assert.deepEqual(g.events, ['reset', 'reset', 'step']);
  await g.driver.dispose();
});

test('async measurements coalesce to latest layout on next dispatch with no second draw', async () => {
  const { createCanvasResize } = await import('../tools/browser-driver.mjs');
  let width = 80; const sizes = [], gate = deferred();
  const resize = createCanvasResize({ canvas: { getBoundingClientRect: () => ({ width, height: 40 }) },
    devicePixelRatio: () => 1, resize: async size => { sizes.push(size.width); await gate.promise; } });
  const f = fixture({ resize }); const running = f.tick();
  await Promise.resolve(); await Promise.resolve(); width = 100; width = 160;
  gate.resolve(); await running; await f.tick();
  assert.deepEqual(sizes, [80, 160]); assert.deepEqual(f.events, ['reset', 'step', 'step']);
  await f.driver.dispose(); resize.dispose();
});

test('adapter disposal during native acknowledgement prevents commit and later work', async () => {
  const { createCanvasResize } = await import('../tools/browser-driver.mjs');
  const gate = deferred(); let calls = 0;
  const resize = createCanvasResize({ canvas: { getBoundingClientRect: () => ({ width: 80, height: 40 }) },
    devicePixelRatio: () => 1, resize: async () => { calls++; await gate.promise; } });
  const pending = resize();
  await assert.rejects(resize(), /Concurrent/);
  resize.dispose(); gate.resolve();
  assert.equal(await pending, false);
  assert.equal(await resize(), false);
  assert.equal(calls, 1);
});
