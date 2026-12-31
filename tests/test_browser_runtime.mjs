import test from 'node:test';
import assert from 'node:assert/strict';
import {mkdtemp,writeFile,mkdir,symlink,rm,realpath} from 'node:fs/promises';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {loadRuntime, runtimeAsset, supportedRuntime} from '../examples/browser/runtime.mjs';
async function fixture(fn){const dir=await mkdtemp(join(tmpdir(),'bamboo-runtime-test-'));try{await fn(dir);}finally{await rm(dir,{recursive:true,force:true});}}
test('runtime input is mandatory; no sibling or legacy fallback',async()=>{
 await assert.rejects(loadRuntime(undefined),/BAMBOO_BROWSER_RUNTIME/);
});
test('runtime contract rejects incompatible versions and capabilities',async()=>fixture(async dir=>{
 for(const change of [{schema:2},{python:'3.12'},{panda:'1.10.16'},{features:[]}]){
 await writeFile(join(dir,'bamboo-runtime.json'),JSON.stringify({...supportedRuntime,...change}));
 await assert.rejects(loadRuntime(dir),/Unsupported runtime/);
 }
}));
test('runtime rejects escaping, remote and ambiguous artifact paths before file access',async()=>fixture(async dir=>{
 for(const pandaWheel of ['../secret.whl','/secret.whl','https://host/a.whl','a%2fsecret.whl','other.whl']){
 await writeFile(join(dir,'bamboo-runtime.json'),JSON.stringify({...supportedRuntime,pandaWheel}));
 await assert.rejects(loadRuntime(dir),/Unsupported runtime|Invalid runtime/);
 }
}));
test('allowlist has no directory browsing, encoded traversal or symlink escape',async()=>fixture(async dir=>{
 await mkdir(join(dir,'pyodide'));
 await writeFile(join(dir,'pyodide','pyodide.mjs'),'ok');
 const runtime={directory:dir,manifest:{files:{'pyodide/pyodide.mjs':'unused'}}};
 assert.equal(await runtimeAsset(runtime,'pyodide/pyodide.mjs'),await realpath(join(dir,'pyodide','pyodide.mjs')));
 for(const name of ['','../secret','pyodide/../secret','pyodide/%2e%2e/secret','pyodide/','python.zip'])assert.equal(await runtimeAsset(runtime,name),null);
 await symlink('/etc/hosts',join(dir,'pyodide','escape.mjs'));
 runtime.manifest.files['pyodide/escape.mjs']='unused';
 await assert.rejects(runtimeAsset(runtime,'pyodide/escape.mjs'),/escape/);
}));

import {supportedRuntime as contract,runtimeFiles} from '../examples/browser/runtime.mjs';
import {createExampleServer} from '../examples/browser/serve.mjs';
import {createHash} from 'node:crypto';
async function completeRuntime(dir){
 await mkdir(join(dir,'pyodide'));
 const files={};for(const name of runtimeFiles){const data=name.endsWith('pyodide-lock.json')?JSON.stringify({info:{python:contract.python,abi_version:contract.abi,platform:contract.platform},packages:{pillow:{version:'13.0.0',file_name:'pillow-13.0.0-cp314-cp314-pyemscripten_2026_0_wasm32.whl',depends:[]}}}):'fixture';await writeFile(join(dir,name),data);files[name]=createHash('sha256').update(data).digest('hex');}
 await writeFile(join(dir,'bamboo-runtime.json'),JSON.stringify({...contract,files,provenance:{fixture:true}}));
}
test('complete runtime verifies exact artifacts and rejects digest mismatch',async()=>fixture(async dir=>{
 await completeRuntime(dir);await loadRuntime(dir);
 await writeFile(join(dir,'pyodide/pyodide.mjs'),'changed');await assert.rejects(loadRuntime(dir),/SHA256/);
}));
test('portable server outside checkout uses explicit assets/build and only enumerated routes',async()=>fixture(async dir=>{
 const runtime=join(dir,'runtime');await mkdir(runtime);await completeRuntime(runtime);
 const assets=join(dir,'installed-assets'),build=join(dir,'compiled');await mkdir(assets);await mkdir(build);
 for(const name of ['driver','pointer','fullscreen','audio','lifecycle'])await writeFile(join(assets,`browser-${name}.mjs`),`// installed ${name}`);
 await writeFile(join(build,'fixture.py'),'compiled fixture');await writeFile(join(dir,'app.scm'),'(import (scheme base))');
 const {server,url}=await createExampleServer({directory:runtime,assets,build,source:join(dir,'app.scm'),sources:{}});
 try{
 assert.equal(await(await fetch(url+'/browser-driver.mjs')).text(),'// installed driver');
 assert.equal((await(await fetch(url+'/audio-scene.json')).json()).files['fixture.py'],'compiled fixture');
 for(const path of ['/runtime/','/runtime/python.zip','/runtime/runtime.js','/runtime/pyodide/package.json','/runtime/%2e%2e/etc/passwd','/etc/passwd','//etc/passwd'])assert.equal((await fetch(url+path)).status,404,path);
 assert.equal((await fetch(url+'/runtime/pyodide/pyodide.mjs')).status,200);
 const publicManifest=await(await fetch(url+'/runtime/bamboo-runtime.json')).json();
 assert.equal(Object.hasOwn(publicManifest,'provenance'),false,'local provenance is not HTTP-served');
 assert.deepEqual(publicManifest.files,(await loadRuntime(runtime)).manifest.files);
 }finally{server.closeAllConnections();await new Promise(ok=>server.close(ok));}
}));
test("example serves its installed diagnostics font",async()=>fixture(async dir=>{
 const runtime=join(dir,"runtime"),assets=join(dir,"browser"),build=join(dir,"compiled");
 await mkdir(runtime);await completeRuntime(runtime);await mkdir(assets);await mkdir(build);
 for(const name of ["driver","pointer","fullscreen","audio","lifecycle"])await writeFile(join(assets,`browser-${name}.mjs`),"");
 await mkdir(join(dir,"fonts"));await writeFile(join(dir,"fonts/LexendDeca.ttf"),"installed font");
 await writeFile(join(build,"fixture.py"),"compiled fixture");
 const {server,url}=await createExampleServer({directory:runtime,assets,build});
 try{
  assert.equal((await(await fetch(url+"/audio-scene.json")).json()).diagnosticsFont,true);
  assert.equal(await(await fetch(url+"/LexendDeca.ttf")).text(),"installed font");
 }finally{server.closeAllConnections();await new Promise(ok=>server.close(ok));}
}));
test('bootstrap resolves runtime relative to its own module with local package fallback',async()=>{
 const {readFile}=await import('node:fs/promises');const text=await readFile(new URL('../examples/browser/bootstrap.mjs',import.meta.url),'utf8');
 assert.match(text,/new URL\('\.\/runtime\/bamboo-runtime.json',import.meta.url\)/);
 assert.match(text,/packageBaseUrl:new URL\('pyodide\/',base\)/);
 assert.doesNotMatch(text,/walk-west|installGame|python\.zip|https:/i);
});
test('assembly rejects output symlink into read-only input before touching artifacts',async()=>fixture(async dir=>{
 const source=join(dir,'source');await mkdir(source);await symlink(source,join(dir,'link'));
 const {promisify}=await import('node:util'),{execFile}=await import('node:child_process');
 await assert.rejects(promisify(execFile)(process.execPath,[new URL('../examples/browser/assemble-runtime.mjs',import.meta.url).pathname,source,join(dir,'link','output')],{timeout:5000}),/Output must be outside source/);
}));
test('portable CLI executes through a symlinked path rather than silently exiting',async()=>fixture(async dir=>{
 await symlink(new URL('../examples/browser',import.meta.url).pathname,join(dir,'linked'));
 const {promisify}=await import('node:util'),{execFile}=await import('node:child_process');
 const env={...process.env};delete env.BAMBOO_BROWSER_RUNTIME;
 await assert.rejects(promisify(execFile)(process.execPath,[join(dir,'linked','serve.mjs')],{env,timeout:5000}),/BAMBOO_BROWSER_RUNTIME/);
}));

test('the shared browser runtime matches the Scheme runtime used by Bamboo', async () => {
  const lock = await (await import('node:fs/promises')).readFile(new URL('../uv.lock', import.meta.url), 'utf8');
  const version = /name = "ocotillo-scheme"\nversion = "([^"]+)"/.exec(lock)[1];
  assert.equal(supportedRuntime.ocotillo, version);
});
