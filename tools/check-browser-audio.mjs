/** Local runtime server + headless CDP probe. No driver installs or game startup.
 * --serve is opt-in manual mode: prints URL, never opens a browser.
 */
import { readFile, readdir, mkdtemp, rm } from 'node:fs/promises';
import { createServer } from 'node:http';
import { spawn } from 'node:child_process';
import { resolve, join } from 'node:path';
import { homedir, tmpdir } from 'node:os';
const example=process.argv.includes('--example');
const combined=process.argv.includes('--lifecycle');
const fixture=example?'browser-example':combined?'browser-lifecycle':'browser-audio';
const dist=resolve(process.env.WALK_WEST || '../walk-west','web/dist');
const wheels=(await readdir(dist)).filter(name=>/^panda3d-.*\.whl$/.test(name));
if (wheels.length!==1) throw new Error('Expected exactly one host-provided Panda wheel');
const wheel=wheels[0], files={};
for (const name of await readdir('dist/'+fixture)) if (name.endsWith('.py')) files[name]=await readFile(join('dist',fixture,name),'utf8');
let source=await readFile(example?'examples/browser/app.scm':'tests/'+fixture+'.scm','utf8');
if(example && !process.argv.includes('--serve')) source+='\n'+await readFile('tests/browser-example-checks.scm','utf8');
const sources=example?{'policy.scm':await readFile('examples/browser/policy.scm','utf8')}:{};
const server=createServer(async (request,response)=>{
  try {
    const pathname=new URL(request.url,'http://localhost').pathname;
    if (pathname==='/audio-scene.json') {
      response.setHeader('Content-Type','application/json'); return response.end(JSON.stringify({wheel,files,source,sources}));
    }
    let path;
    if (pathname==='/') path=example?'examples/browser/index.html':'tools/'+fixture+'.html';
    else if (example && /^\/example\/(?:app|visibility)\.mjs$/.test(pathname)) path='examples/browser/'+pathname.split('/').pop();
    else if (/^\/browser-(?:driver|pointer|fullscreen|audio|lifecycle)\.mjs$/.test(pathname)) path='src/ocotillo_bamboo/browser'+pathname;
    else if (/^\/browser-(?:audio(?:-scene|-probe)|lifecycle(?:-probe|-doubles)|example-probe)\.mjs$/.test(pathname)) path='tools'+pathname;
    else if (['/runtime.js','/python.zip','/'+wheel].includes(pathname) || /^\/pyodide\/[\w.\/-]+$/.test(pathname) && !pathname.includes('..')) path=join(dist,pathname);
    else {response.writeHead(404); return response.end();}
    response.setHeader('Content-Type',path.endsWith('.html')?'text/html':/\.(mjs|js)$/.test(path)?'text/javascript':path.endsWith('.wasm')?'application/wasm':'application/octet-stream');
    response.end(await readFile(path));
  } catch(error) {response.writeHead(500); response.end(String(error));}
});
await new Promise(resolve=>server.listen(0,'127.0.0.1',resolve));
const url=`http://127.0.0.1:${server.address().port}`;
if (process.argv.includes('--serve')) {
  console.log(`Manual ${fixture} probe: ${url}/?scene=1 (open yourself; no automatic activation). Ctrl-C to stop.`);
} else {
  let browser, profile, socket, failRun;
  const failed=new Promise((_,reject)=>{failRun=reject;});
  const timeout=setTimeout(()=>failRun(new Error('Browser audio transport timeout')),150000);
  try {
    await Promise.race([failed,(async()=>{
    let executable=process.env.BAMBOO_CHROMIUM;
    if (!executable) {
      const cache=join(homedir(),'Library/Caches/ms-playwright');
      const builds=(await readdir(cache)).filter(name=>/^chromium-\d+$/.test(name)).sort((a,b)=>Number(b.split('-')[1])-Number(a.split('-')[1]));
      if (!builds.length) throw new Error('Set BAMBOO_CHROMIUM to an existing Chromium executable');
      executable=join(cache,builds[0],'chrome-mac-arm64/Google Chrome for Testing.app/Contents/MacOS/Google Chrome for Testing');
    }
    profile=await mkdtemp(join(tmpdir(),'bamboo-audio-cdp-'));
    browser=spawn(executable,['--headless=new','--use-angle=swiftshader','--enable-unsafe-swiftshader','--enable-gpu','--ignore-gpu-blocklist','--force-device-scale-factor=2','--no-first-run','--no-default-browser-check','--disable-background-networking','--autoplay-policy=user-gesture-required','--remote-debugging-port=0',`--user-data-dir=${profile}`,'about:blank'],{stdio:['ignore','ignore','pipe']});
    const endpoint=await new Promise((resolve,reject)=>{
      let output=''; browser.stderr.on('data',chunk=>{output+=chunk; const match=output.match(/DevTools listening on (ws:\/\/[^\s]+)/); if(match) resolve(match[1]);});
      browser.once('error',reject); browser.once('exit',code=>reject(new Error(`Chromium exited ${code}: ${output}`)));
    });
    socket=new WebSocket(endpoint);
    await new Promise((resolve,reject)=>{socket.addEventListener('open',resolve,{once:true});socket.addEventListener('error',reject,{once:true});});
    let sequence=0; const pending=new Map(), events=new Map();
    const disconnected=()=>{
      const error=new Error('Chromium CDP disconnected');
      for (const task of pending.values()) task.reject(error);
      pending.clear();
    };
    socket.addEventListener('close',disconnected);
    socket.addEventListener('error',disconnected);
    socket.addEventListener('message',event=>{
      const message=JSON.parse(event.data);
      if (!message.id) { events.get(message.method)?.(message); return; }
      const task=pending.get(message.id); if (!task) return;
      pending.delete(message.id); message.error?task.reject(new Error(JSON.stringify(message.error))):task.resolve(message.result);
    });
    const send=(method,params={},sessionId)=>new Promise((resolve,reject)=>{const id=++sequence; pending.set(id,{resolve,reject});socket.send(JSON.stringify({id,method,params,sessionId}));});
    console.log('Browser engine:',(await send('Browser.getVersion')).product,'(headless; protocol fake only)');
    const {targetId}=await send('Target.createTarget',{url:'about:blank'});
    const {sessionId}=await send('Target.attachToTarget',{targetId,flatten:true});
    await send('Page.enable',{},sessionId);
    const loaded=new Promise(resolve=>events.set('Page.loadEventFired',message=>{if(message.sessionId===sessionId) resolve();}));
    await send('Page.navigate',{url},sessionId);
    await loaded; // do not evaluate in the old about:blank execution context
    const expression=example ? `import('/browser-example-probe.mjs').then(module=>module.probeExample())` : combined ? `import('/browser-lifecycle-probe.mjs').then(module=>module.probeLifecycle())` : `import('/browser-audio-probe.mjs').then(module=>module.probeAudioScene())`;
    const result=await send('Runtime.evaluate',{expression,awaitPromise:true,returnByValue:true,timeout:120000},sessionId);
    if (result.exceptionDetails) throw new Error(JSON.stringify(result.exceptionDetails));
    console.log(result.result.value);
    await send('Browser.close');
    })()]);
  } finally {
    clearTimeout(timeout); socket?.close();
    if (browser && browser.exitCode===null) {
      browser.kill('SIGTERM');
      await new Promise(resolve=>{browser.once('exit',resolve);setTimeout(()=>{browser.kill('SIGKILL');resolve();},2000).unref();});
    }
    server.closeAllConnections(); await new Promise(resolve=>server.close(resolve));
    if(profile) await rm(profile,{recursive:true,force:true,maxRetries:5,retryDelay:100});
  }
}
