/** Portable Node host for the sdist example + installed wheel assets. No compiler/downloads. */
import {readFile,readdir,realpath} from 'node:fs/promises';
import {createServer} from 'node:http';
import {resolve,join,relative,sep} from 'node:path';
import {fileURLToPath,pathToFileURL} from 'node:url';
import {loadRuntime,runtimeAsset} from './runtime.mjs';
const here=fileURLToPath(new URL('./',import.meta.url));

/**
 * Build a loopback server from three inputs. The runtime supplies Pyodide
 * and Panda, the installed wheel supplies browser adapters, and the compiled
 * build supplies Scheme libraries. scene.mjs fetches the application source
 * and compiled files together from /audio-scene.json.
 */
export async function createExampleServer({directory=process.env.BAMBOO_BROWSER_RUNTIME,assets=process.env.BAMBOO_BROWSER_ASSETS,build=process.env.BAMBOO_BROWSER_BUILD,source=join(here,'app.scm'),sources={'policy.scm':join(here,'policy.scm')},extraSource='',routes={},index=join(here,'index.html')}={}){
 const runtime=await loadRuntime(directory);
 // Local provenance may contain private artifact paths; expose only the contract.
 const {provenance,...publicManifest}=runtime.manifest;
 if(!assets||!build)throw new Error('Set BAMBOO_BROWSER_ASSETS (installed wheel browser directory) and BAMBOO_BROWSER_BUILD (compiled .py directory)');
 const files={};for(const name of await readdir(build))if(/^[\w.-]+\.py$/.test(name))files[name]=await readFile(join(build,name),'utf8');
 if(!Object.keys(files).length)throw new Error('BAMBOO_BROWSER_BUILD has no compiled Scheme .py files');
 const sourceText=await readFile(source,'utf8')+extraSource,sourceFiles={};
 for(const [name,path]of Object.entries(sources))sourceFiles[name]=await readFile(path,'utf8');
 const diagnosticsFont=source===join(here,'app.scm');
 const staticFiles={'/':index,'/bootstrap.mjs':join(here,'bootstrap.mjs'),'/scene.mjs':join(here,'scene.mjs'),'/browser-audio-scene.mjs':join(here,'scene.mjs'),'/example/app.mjs':join(here,'app.mjs'),'/example/visibility.mjs':join(here,'visibility.mjs'),...routes};
 for(const name of ['driver','pointer','fullscreen','audio','lifecycle']){
 const root=await realpath(assets),path=await realpath(join(root,`browser-${name}.mjs`));
 const rel=relative(root,path);if(rel.startsWith('..'+sep)||rel==='..')throw new Error('Adapter asset escape');
 staticFiles[`/browser-${name}.mjs`]=path;
 }
 if(diagnosticsFont)staticFiles['/LexendDeca.ttf']=join(assets,'../fonts/LexendDeca.ttf');
 const server=createServer(async(request,response)=>{try{
 // Inspect raw URL before URL normalization; reject even encoded traversal.
 if(request.method!=='GET'||!request.url.startsWith('/')||request.url.startsWith('//')||/[\\%]/.test(request.url)||request.url.split(/[/?]/).some(p=>p==='..'||p==='.')){response.writeHead(404);return response.end();}
 const pathname=new URL(request.url,'http://localhost').pathname;
 let body,path;
 if(pathname==='/audio-scene.json')body=JSON.stringify({files,source:sourceText,sources:sourceFiles,diagnosticsFont});
 else if(pathname==='/runtime/bamboo-runtime.json')body=JSON.stringify(publicManifest);
 else if(pathname.startsWith('/runtime/'))path=await runtimeAsset(runtime,pathname.slice('/runtime/'.length));
 else path=Object.hasOwn(staticFiles,pathname)?staticFiles[pathname]:null;
 if(body===undefined&&!path){response.writeHead(404);return response.end();}
 response.setHeader('Content-Type',body!==undefined?'application/json':path.endsWith('.html')?'text/html':/\.(mjs|js)$/.test(path)?'text/javascript':path.endsWith('.wasm')?'application/wasm':'application/octet-stream');
 response.end(body??await readFile(path));
 }catch{response.writeHead(500);response.end('Bamboo asset unavailable');}});
 await new Promise((ok,fail)=>{server.once('error',fail);server.listen(0,'127.0.0.1',ok);});
 return {server,url:`http://127.0.0.1:${server.address().port}`,runtime};
}
if(process.argv[1]&&import.meta.url===pathToFileURL(await realpath(resolve(process.argv[1]))).href){
 const {url}=await createExampleServer();console.log(`Bamboo example: ${url}/ (open yourself; no automatic browser/activation). Ctrl-C to stop.`);
}
