/** Explicit offline selection from an existing compatible build. Never edits input. */
import {mkdir,copyFile,readFile,writeFile,realpath} from 'node:fs/promises';
import {resolve,join,relative,sep,dirname,basename} from 'node:path';
import {execFile} from 'node:child_process';
import {promisify} from 'node:util';
import {createHash} from 'node:crypto';
import {supportedRuntime,runtimeFiles,loadRuntime} from './runtime.mjs';
const run=promisify(execFile),[input,output]=process.argv.slice(2);
if(!input||!output)throw new Error('Usage: node assemble-runtime.mjs EXISTING_DIST NEW_RUNTIME_DIR (offline, output must not exist)');
const source=await realpath(input),target=join(await realpath(dirname(resolve(output))),basename(output));
const rel=relative(source,target);if(!rel||(!rel.startsWith('..'+sep)&&rel!=='..'))throw new Error('Output must be outside source build');
const metadata=JSON.parse(await readFile(join(source,'pyodide/package.json'),'utf8'));
if(metadata.version!=='314.1.0-dev.20261220'||!metadata.description.includes(supportedRuntime.pyodideBuild))throw new Error('Unsupported Pyodide build');

/**
 * The input archive can contain an entire application. Select the Scheme
 * runtime and its dependencies by package path, then verify the copied list.
 */
const archive=join(source,'python.zip');
const patterns=['ocotillo/*','ocotillo_scheme.dist-info/*','urllib3/*','pywhatwgurl/*','idna/*'];
const {stdout:ocotilloMetadata}=await run('unzip',['-p',archive,'ocotillo_scheme.dist-info/METADATA']);
if (!ocotilloMetadata.split(/\r?\n/).includes("Version: " + supportedRuntime.ocotillo)) throw new Error("Unsupported Ocotillo archive version");
const dependencyChecks=[['urllib3/_version.py',/2\.8\.1/],['pywhatwgurl/_version.py',/0\.1\.2/],['idna/package_data.py',/3\.22/]];
for(const [name,version]of dependencyChecks){const {stdout}=await run('unzip',['-p',archive,name]);if(!version.test(stdout))throw new Error('Unsupported dependency '+name);}
const {stdout:pandaMetadata}=await run('unzip',['-p',join(source,supportedRuntime.pandaWheel),'panda3d-1.11.0.dist-info/METADATA']);
if(!/^Version: 1\.11\.0$/m.test(pandaMetadata))throw new Error('Unsupported Panda wheel metadata');
await mkdir(target);await mkdir(join(target,'pyodide'));
for(const name of runtimeFiles.filter(name=>name!=='ocotillo-runtime.zip'))await copyFile(join(source,name),join(target,name));
await run('zip',[archive,'--copy','--out',join(target,'ocotillo-runtime.zip'),...patterns]);
const {stdout:inventory}=await run('unzip',['-Z1',join(target,'ocotillo-runtime.zip')]);
const entries=inventory.trim().split('\n');
if(entries.some(name=>! /^(ocotillo|ocotillo_scheme\.dist-info|urllib3|pywhatwgurl|idna)\//.test(name)||name.split('/').includes('..')))throw new Error('Unexpected archive entry');
for(const prefix of patterns.map(p=>p.slice(0,-1)))if(!entries.some(name=>name.startsWith(prefix)))throw new Error('Missing archive tree '+prefix);
// Retain existing third-party notices alongside selected artifacts; not HTTP-served.
for(const name of ['LICENSE','LICENSE-Python','LICENSE-Pillow'])await copyFile(join(source,'pyodide',name),join(target,'pyodide',name));

/**
 * Record the bytes of the selected files. Run the same validation the
 * server uses before reporting that the output is ready.
 */
const digest=data=>createHash('sha256').update(data).digest('hex'),files={};
for(const name of runtimeFiles)files[name]=digest(await readFile(join(target,name)));
const manifest={...supportedRuntime,files,provenance:{sourceDirectory:source,pyodidePackage:metadata,sourcePythonZipSHA256:digest(await readFile(archive)),selection:patterns,archiveEntries:entries.length,dependencies:{urllib3:'2.8.1',pywhatwgurl:'0.1.2',idna:'3.22'},note:'Selected local build artifacts; no game code or game runtime.js copied. Native Panda remains separate.'}};
await writeFile(join(target,'bamboo-runtime.json'),JSON.stringify(manifest,null,2)+'\n');
await loadRuntime(target);console.log(`Offline runtime assembled: ${target}; ${entries.length} selected archive entries; exact manifest SHA256 allowlist. No downloads.`);
