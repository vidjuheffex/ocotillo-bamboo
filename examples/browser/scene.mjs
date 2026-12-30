/** Real Pyodide/Ocotillo transport, with explicitly retained scene proxies. */
import {startPython,callScheme} from './bootstrap.mjs';

/**
 * Stage the server's scene bundle in the browser filesystem and load
 * app.scm once. The returned object keeps the session alive across frames.
 */
export async function openAudioScene({manifest=new URL('./audio-scene.json',import.meta.url)}={}){
 const response=await fetch(manifest);if(!response.ok)throw new Error(`Scene manifest: ${response.status}`);
 const {files,source,sources={},diagnosticsFont}=await response.json();
 const py=await startPython();
 if(diagnosticsFont){
  const font=await fetch(new URL("./LexendDeca.ttf",response.url));
  if(!font.ok)throw new Error("Missing Bamboo diagnostics font");
  py.FS.writeFile("/bamboo/LexendDeca.ttf",new Uint8Array(await font.arrayBuffer()));
 }
 for(const [name,data] of Object.entries(files))py.FS.writeFile('/bamboo/.scheme-build/'+name,data);
 for(const [name,data] of Object.entries(sources))py.FS.writeFile('/bamboo/'+name,data);
 py.FS.writeFile('/bamboo/app.scm',source);
 const loader=py.pyimport('ocotillo');let session;
 try{session=await callScheme(loader.load,'/bamboo/app.scm');}finally{loader.destroy();}
 /**
  * Cache one callable proxy per Scheme procedure. Release the cached
  * proxies before the session, attempting every cleanup even after an error.
  */
 const procedures=new Map();let released=false;
 return {call:async(name,...args)=>{
  if(!procedures.has(name))procedures.set(name,session.get(name));
  return callScheme(procedures.get(name),...args);
 },release(){if(released)return;released=true;const errors=[];
 for(const procedure of procedures.values())try{procedure.destroy();}catch(error){errors.push(error);}
 procedures.clear();try{session.destroy();}catch(error){errors.push(error);}
 if(errors.length)throw new AggregateError(errors,'Scene proxy release failed');
 }};
}
