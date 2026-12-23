import { startBrowserDriver, createCanvasResize } from './browser-driver.mjs';

/** Checkout composition only. Explicit already-constructed adapters and a retained
 * Scheme transport. No input/device globals, auto capture, activation or playback.
 * All Scheme entry (including diagnostics) shares one queue. Never await dispose
 * from a Scheme/driver callback: it drains that callback before closing.
 */
export async function startBrowserLifecycle({scene, document, canvas, pointer, fullscreen, audio,
  requestFrame, cancelFrame, devicePixelRatio, onFrame = () => {}, onResize = () => {}}) {
  let disposed=false, driver, tail=Promise.resolve(), cleanup;
  let bridgeCleanup=false;
  const serial = (name,...args) => {
    const result=tail.then(()=>scene.call(name,...args));
    tail=result.catch(()=>{});
    return result;
  };
  const resize=createCanvasResize({canvas,devicePixelRatio,resize:async size=>{
    const ready=await serial('probe-resize!',size.width,size.height);
    if (!disposed && ready) onResize(size);
    return ready;
  }});
  function invalidate() {
    if(disposed) return;
    disposed=true;resize.dispose();
    // Browser operations cannot be canceled; their promises/guards remain owned.
    for(const adapter of [pointer,fullscreen]) {
      try { adapter.dispose(); } catch(error) { errors.push(error); }
    }
  }
  const errors=[];
  function close() {
    if(cleanup) return cleanup;
    invalidate();
    cleanup=(async()=>{
      try { await serial('probe-close!'); } catch(error) { errors.push(error); }
      bridgeCleanup=audio.disposed===true;
      // Only fallback on a failed/missing real scene cleanup; never claim this as
      // evidence that the Scheme ownership bridge ran.
      if(!audio.disposed) try { audio.dispose(); } catch(error) { errors.push(error); }
      const results=await Promise.allSettled([pointer.finished,fullscreen.finished,audio.finished]);
      for(const result of results) if(result.status==='rejected') errors.push(result.reason);
      try { scene.release(); } catch(error) { errors.push(error); }
      if(errors.length) throw new AggregateError(errors,'Combined browser cleanup failed');
    })();
    return cleanup;
  }
  try {
    const owned=await serial('probe-own-audio!',audio);
    if(owned!==audio) throw new Error('Scheme audio ownership acknowledgement mismatch');
    driver=startBrowserDriver({document,requestFrame,cancelFrame,resize,
      resetClock:()=>serial('probe-reset!'),
      step:async()=>{
        const [dx,dy]=pointer.consumeMotion();
        await serial('probe-step!',dx,dy);
        if(!disposed) onFrame();
      },close});
  } catch(error) {
    errors.push(error);
    await close();
    throw error;
  }
  function dispose() { invalidate(); return driver.dispose(); }
  return {dispose,finished:driver.finished,
    suspend:()=>driver.suspend(),resume:()=>driver.resume(),
    capture:event=>!disposed && pointer.capture(event),
    fullscreen:event=>!disposed && fullscreen.request(event),
    activate:event=>!disposed && audio.activate(event),
    inspect:async()=>{
      await tail;
      if(disposed) return undefined;
      const result=await serial('probe-status');
      return disposed ? undefined : result;
    },
    get disposed(){return disposed;},get bridgeCleanup(){return bridgeCleanup;},
  };
}
