/** Opt-in installed wheel + sdist example check, outside both source repositories. */
import {mkdtemp,mkdir,cp,copyFile,writeFile} from 'node:fs/promises';
import {tmpdir} from 'node:os';
import {join,resolve,basename} from 'node:path';
import {fileURLToPath} from 'node:url';
import {execFile} from 'node:child_process';
import {promisify} from 'node:util';
import {loadRuntime} from '../examples/browser/runtime.mjs';
const run=promisify(execFile),[wheelArg,sdistArg]=process.argv.slice(2);
if(!wheelArg||!sdistArg)throw new Error('Usage: node tools/check-browser-installed.mjs WHEEL SDIST; requires BAMBOO_BROWSER_RUNTIME and existing Chromium');
await loadRuntime(process.env.BAMBOO_BROWSER_RUNTIME);
const root=fileURLToPath(new URL('../',import.meta.url)),wheel=resolve(wheelArg),sdist=resolve(sdistArg);
const consumer=await mkdtemp(join(tmpdir(),'bamboo-installed-browser-'));
await mkdir(join(consumer,'tools'));await mkdir(join(consumer,'tests'));
const consumerWheel=join(consumer,basename(wheel));await copyFile(wheel,consumerWheel);
await run('tar',['-xf',sdist,'--strip-components=1','-C',consumer]);
// The source archive has build inputs too; delete carrier so no source import can win.
const {rm}=await import('node:fs/promises');await rm(join(consumer,'src'),{recursive:true,force:true});await rm(join(consumer,'pyproject.toml'),{force:true});
await cp(process.env.BAMBOO_BROWSER_RUNTIME,join(consumer,'runtime'),{recursive:true,dereference:true});
for(const name of ['check-browser-audio.mjs','browser-audio-probe.mjs','browser-lifecycle-probe.mjs','browser-lifecycle-doubles.mjs','browser-example-probe.mjs','browser-audio.html','browser-lifecycle.html','browser-assets-path.scm'])await copyFile(join(root,'tools',name),join(consumer,'tools',name));
for(const name of ['browser-audio.scm','browser-lifecycle.scm','browser-example-checks.scm'])await copyFile(join(root,'tests',name),join(consumer,'tests',name));
const env={...process.env,UV_OFFLINE:'1',CI:'1',PYTHONPATH:'',OCOTILLO_LIBRARY_PATH:'',BAMBOO_BROWSER_RUNTIME:join(consumer,'runtime')};delete env.WALK_WEST;delete env.BAMBOO_BROWSER_BUILD;
const uv=['run','--isolated','--no-project','--with',`ocotillo-bamboo[desktop] @ ${consumerWheel}`,'ocotillo'];
const invoke=async(command,args)=>{const result=await run(command,args,{cwd:consumer,env,timeout:180000,maxBuffer:8*1024*1024});console.log(result.stdout);if(result.stderr)console.log(result.stderr);return result.stdout.trim();};
env.BAMBOO_BROWSER_ASSETS=await invoke('uv',[...uv,'tools/browser-assets-path.scm']);
if(env.BAMBOO_BROWSER_ASSETS.startsWith(root))throw new Error('Checkout asset fallback');
console.log(JSON.stringify({consumer,runtime:env.BAMBOO_BROWSER_RUNTIME,installedAssets:env.BAMBOO_BROWSER_ASSETS,example:join(consumer,'examples/browser'),sourceFallback:false,walkWestDiscovery:false}));
for(const [fixture,source,args]of [['browser-example','examples/browser/app.scm',['--example']],['browser-lifecycle','tests/browser-lifecycle.scm',['--lifecycle']],['browser-audio','tests/browser-audio.scm',[]]]){
 await invoke('uv',[...uv,'build','--library-path',resolve(env.BAMBOO_BROWSER_ASSETS,'../scheme'),'-o','dist/'+fixture,source]);
 await invoke(process.execPath,['--unhandled-rejections=strict','tools/check-browser-audio.mjs',...args]);
}
await writeFile(join(consumer,'validated.json'),JSON.stringify({assets:env.BAMBOO_BROWSER_ASSETS,runtime:env.BAMBOO_BROWSER_RUNTIME,manual:'NOT VALIDATED'},null,2));
console.log('Isolated installed-wheel browser checks passed; retained consumer: '+consumer);
