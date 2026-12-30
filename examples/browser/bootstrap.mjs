/** Bamboo-owned generic Pyodide bootstrap (MIT); no game loader or archives. */

/**
 * Use the promise bridge when WebAssembly can suspend a call. Otherwise
 * invoke the procedure directly and let this async wrapper return its result.
 */
export async function callScheme(procedure,...args){
 return typeof WebAssembly.Suspending==='function'&&typeof WebAssembly.promising==='function'
  ? procedure.callPromising(...args) : procedure(...args);
}

/**
 * Resolve runtime files relative to the manifest so the page can be served
 * from a different directory. Set up the paths scene.mjs will populate
 * with compiled libraries and the Scheme application.
 */
export async function startPython(manifestURL=new URL('./runtime/bamboo-runtime.json',import.meta.url)){
 const response=await fetch(manifestURL);if(!response.ok)throw new Error(`Runtime manifest: ${response.status}`);
 const manifest=await response.json(),base=new URL('./',response.url);
 const {loadPyodide}=await import(new URL('pyodide/pyodide.mjs',base));
 const py=await loadPyodide({indexURL:new URL('pyodide/',base).href,packageBaseUrl:new URL('pyodide/',base).href});
 await py.loadPackage([new URL(manifest.pandaWheel,base).href,'pillow']);
 const archive=await fetch(new URL(manifest.ocotilloArchive,base));if(!archive.ok)throw new Error(`Ocotillo archive: ${archive.status}`);
 const site=py.pyimport('site');let paths;
 try{const proxy=site.getsitepackages();try{paths=proxy.toJs();}finally{proxy.destroy();}}finally{site.destroy();}
 py.unpackArchive(await archive.arrayBuffer(),'zip',{extractDir:paths[0]});
 py.FS.mkdirTree('/bamboo/.scheme-build');py.FS.chdir('/bamboo');
 const os=py.pyimport('os');try{const env=os.environ;try{env.set('OCOTILLO_PREBUILT','/bamboo/.scheme-build');env.set('OCOTILLO_LIBRARY_PATH','/bamboo/src');}finally{env.destroy();}}finally{os.destroy();}
 return py;
}
