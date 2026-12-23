/** Run the browser probe from allowlisted local files on loopback, never the game. */
import { readFile, readdir } from 'node:fs/promises';
import { resolve, join } from 'node:path';
import {pathToFileURL} from 'node:url';
import {loadRuntime} from '../examples/browser/runtime.mjs';
import {createExampleServer} from '../examples/browser/serve.mjs';
await loadRuntime(process.env.BAMBOO_BROWSER_RUNTIME);
if(!process.env.BAMBOO_PLAYWRIGHT_MODULE)throw new Error('Set BAMBOO_PLAYWRIGHT_MODULE to an existing playwright-core/index.mjs; no dependency installation');
const {chromium}=await import(pathToFileURL(resolve(process.env.BAMBOO_PLAYWRIGHT_MODULE)));
const {server,url}=await createExampleServer({assets:process.env.BAMBOO_BROWSER_ASSETS||resolve('src/ocotillo_bamboo/browser'),build:resolve('dist/browser'),source:resolve('tests/browser.scm'),sources:{}});
let browser;
try {
browser = await chromium.launch({
  channel: 'chromium',
  headless: true,
  args: ['--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--enable-gpu', '--ignore-gpu-blocklist'],
});
  console.log('Browser engine:', browser.version(), '(headless Chromium / SwiftShader)');
  const page = await browser.newPage({ deviceScaleFactor: Number(process.env.BAMBOO_DPR || 2) });
  page.setDefaultTimeout(120000);
  page.on('console', message => console.log(message.text()));
  await page.route('**/*', async route => {
    const requested=new URL(route.request().url());
    if(requested.origin!==url)throw new Error('Unexpected external browser request: '+requested.href);
    const { pathname } = requested;
    if (pathname === '/') {
      return route.fulfill({ contentType: 'text/html', body: '<canvas id="canvas" width="64" height="64" style="width:64px;height:64px;display:block;border:0;padding:0"></canvas>' });
    }
    return route.continue();
  });
  await page.goto(url+'/');
  const files = {};
  const build = 'dist/browser';
  for (const name of await readdir(build)) {
    if (name.endsWith('.py')) files[name] = await readFile(join(build, name), 'utf8');
  }
  const source = await readFile('tests/browser.scm', 'utf8');
  await page.evaluate(async ({ files, source }) => {
    const { startPython, callScheme } = await import('/bootstrap.mjs');
    const py = await startPython();
    for (const [name, data] of Object.entries(files)) py.FS.writeFile('/bamboo/.scheme-build/' + name, data);
    py.FS.writeFile('/bamboo/browser.scm', source);
    const loader=py.pyimport('ocotillo');let session;
    try{session=await callScheme(loader.load,'/bamboo/browser.scm');}finally{loader.destroy();}
    const get = name => session.get(name);
    const frames = get('probe-frames'), closed = get('probe-closed?');
    const step = get('probe-step!'), reset = get('probe-reset!'), close = get('probe-close!');
    const gap = get('probe-gap!');
    const nativeResize = get('probe-resize!');
    const { startBrowserDriver, createCanvasResize } = await import('/browser-driver.mjs');
    const canvas = document.querySelector('canvas');
    let zeroSizeChecks = 0, resizeCalls = 0;
    const resize = createCanvasResize({ canvas, devicePixelRatio: () => window.devicePixelRatio,
      resize: async size => {
        const ready = await callScheme(nativeResize, size.width, size.height);
        if (ready && (canvas.width !== size.width || canvas.height !== size.height)) {
          throw new Error(`Native/backing disagreement: ${canvas.width}x${canvas.height}, expected ${size.width}x${size.height}`);
        }
        if (ready) console.log('Resize acknowledged:', JSON.stringify(size));
        return ready;
      },
    });
    const driver = startBrowserDriver({
      resize: async () => {
        resizeCalls++;
        const ready = await resize();
        if (canvas.getBoundingClientRect().width === 0) {
          zeroSizeChecks++;
          if (await callScheme(frames) !== 1) throw new Error('Zero-size canvas stepped');
        }
        return ready;
      },
      document,
      requestFrame: fn => requestAnimationFrame(fn),
      cancelFrame: id => cancelAnimationFrame(id),
      resetClock: () => callScheme(reset),
      close: () => callScheme(close),
      step: async () => {
        // Keep a real asynchronous dispatch in flight: the next RAF must wait.
        await new Promise(resolve => setTimeout(resolve, 5));
        await callScheme(step);
        const count = await callScheme(frames);
        if (count === 1) {
          driver.suspend();
          await callScheme(gap);
          canvas.style.width = '0px';
          driver.resume();
          setTimeout(() => {
            canvas.style.width = '96px';
            canvas.style.height = '48px';
          }, 80);
        }
        if (count === 3) void driver.dispose(); // close only after callback settles
      },
    });
    try {
      if (await callScheme(frames) !== 0 || await callScheme(closed)) {
        throw new Error('Startup did not return before frames with a retained live app');
      }
      await Promise.race([
        driver.finished,
        new Promise((_, reject) => setTimeout(() => reject(new Error('RAF lifecycle timeout')), 30000)),
      ]);
      await driver.dispose();
      await new Promise(resolve => requestAnimationFrame(() => requestAnimationFrame(resolve)));
      if (await callScheme(frames) !== 3 || !await callScheme(closed)) {
        throw new Error('Disposal did not close exactly once or a later frame stepped');
      }
      if (!canvas.getContext('webgl2')) throw new Error('No WebGL2 context');
      if (!zeroSizeChecks) throw new Error('Zero-size suspension was not exercised');
      const acknowledged = resizeCalls;
      canvas.style.width = '128px';
      await new Promise(resolve => requestAnimationFrame(resolve));
      if (resizeCalls !== acknowledged) throw new Error('Resize work after disposal');
      console.log(`WebGL2: CSS/native/backing 64x64 -> 96x48 at DPR=${window.devicePixelRatio}, explicit lens aspect, zero-size recovery, three RAF pixel checks, clock reset and disposal passed`);
    } finally {
      try { await driver.dispose(); }
      finally {
        resize.dispose();
        for (const procedure of [frames, closed, step, reset, close, gap, nativeResize]) procedure.destroy();
        session.destroy();
      }
    }
  }, { files, source });
} finally {
  try{await browser?.close();}
  finally{server.closeAllConnections();await new Promise(resolve=>server.close(resolve));}
}
