/** Node-only, explicit local runtime contract. No discovery or network access. */
import {readFile,realpath,stat} from 'node:fs/promises';
import {resolve,relative,sep} from 'node:path';
import {createHash} from 'node:crypto';
export const supportedRuntime=Object.freeze({
 schema:1,pyodide:'314.1.0.dev0',pyodideBuild:'30373fb51ecf',python:'3.14.2',abi:'2026_0',
 platform:'emscripten_5_0_3',ocotillo:'0.17.3',panda:'1.11.0',
 pandaWheel:'panda3d-1.11.0-cp314-cp314-pyemscripten_2026_0_wasm32.whl',
 ocotilloArchive:'ocotillo-runtime.zip',
 features:['webgl2','css-pixel-framebuffer','cooperative-scheme','null-panda-audio'],
});
export const runtimeFiles=[
 'pyodide/pyodide.mjs','pyodide/pyodide.asm.mjs','pyodide/pyodide.asm.wasm',
 'pyodide/python_stdlib.zip','pyodide/pyodide-lock.json',
 'pyodide/pillow-13.0.0-cp314-cp314-pyemscripten_2026_0_wasm32.whl',
 supportedRuntime.pandaWheel,supportedRuntime.ocotilloArchive,
];
function safe(name){return typeof name==='string'&&/^[A-Za-z0-9_.-]+(?:\/[A-Za-z0-9_.-]+)*$/.test(name)&&!name.split('/').some(p=>p==='.'||p==='..');}

/**
 * Resolve only a listed file. Check its real location as well as its name
 * because a symbolic link can point outside the runtime directory.
 */
export async function runtimeAsset(runtime,name){
 if(!safe(name)||!Object.hasOwn(runtime.manifest.files,name))return null;
 const root=await realpath(runtime.directory),path=await realpath(resolve(root,name));
 const rel=relative(root,path);
 if(rel==='..'||rel.startsWith('..'+sep)||!rel)throw new Error('Runtime asset escape');
 if(!(await stat(path)).isFile())throw new Error('Runtime asset is not a file');
 return path;
}

/**
 * Both the offline assembler and the server use this check. Validate the
 * declared versions, the files on disk and Pyodide's own package lock
 * before handing the runtime to a caller.
 */
export async function loadRuntime(directory){
 if(!directory)throw new Error('Set BAMBOO_BROWSER_RUNTIME to an explicit local runtime directory (bamboo-runtime.json required); no downloads or sibling defaults');
 const manifest=JSON.parse(await readFile(resolve(directory,'bamboo-runtime.json'),'utf8'));
 for(const [key,value] of Object.entries(supportedRuntime))if(JSON.stringify(manifest[key])!==JSON.stringify(value))throw new Error(`Unsupported runtime ${key}: expected ${JSON.stringify(value)}`);
 if(!manifest.provenance||typeof manifest.provenance!=='object')throw new Error('Invalid runtime provenance');
 if(JSON.stringify(Object.keys(manifest.files||{}).sort())!==JSON.stringify([...runtimeFiles].sort()))throw new Error('Invalid runtime file allowlist');
 const runtime={directory:resolve(directory),manifest};
 for(const name of runtimeFiles){
 const path=await runtimeAsset(runtime,name),digest=createHash('sha256').update(await readFile(path)).digest('hex');
 if(manifest.files[name]!==digest)throw new Error(`Invalid runtime SHA256: ${name}`);
 }
 const lock=JSON.parse(await readFile(resolve(directory,'pyodide/pyodide-lock.json'),'utf8'));
 if(lock.info.python!==manifest.python||lock.info.abi_version!==manifest.abi||lock.info.platform!==manifest.platform)throw new Error('Unsupported runtime lock ABI');
 const pillow=lock.packages?.pillow;
 if(!pillow||pillow.version!=='13.0.0'||pillow.file_name!=='pillow-13.0.0-cp314-cp314-pyemscripten_2026_0_wasm32.whl'||pillow.depends.length)throw new Error('Unsupported runtime Pillow closure');
 return runtime;
}
