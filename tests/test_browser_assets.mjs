import test from 'node:test';
import assert from 'node:assert/strict';
import {readFile, readdir} from 'node:fs/promises';
import {pathToFileURL} from 'node:url';
import {resolve} from 'node:path';
const base=process.env.BAMBOO_BROWSER_ASSETS
  ? pathToFileURL(resolve(process.env.BAMBOO_BROWSER_ASSETS)+'/')
  : new URL('../src/ocotillo_bamboo/browser/',import.meta.url);
const exportsByFile={
  'browser-driver.mjs':['createCanvasResize','startBrowserDriver'],
  'browser-pointer.mjs':['createBrowserPointer'],
  'browser-fullscreen.mjs':['createBrowserFullscreen'],
  'browser-audio.mjs':['createBrowserAudio'],
  'browser-lifecycle.mjs':['startBrowserLifecycle'],
};
test('distributed browser assets have a complete local-only production import closure',async()=>{
  assert.deepEqual((await readdir(base)).sort(),Object.keys(exportsByFile).sort());
  for(const [name,names] of Object.entries(exportsByFile)){
    const url=new URL(name,base),source=await readFile(url,'utf8');
    const module=await import(url);
    assert.deepEqual(Object.keys(module).sort(),names.sort());
    for(const [,dependency] of source.matchAll(/from\s+['"]([^'"]+)['"]/g)){
      assert.ok(Object.hasOwn(exportsByFile,dependency.replace(/^\.\//,'')),dependency);
      assert.ok(dependency.startsWith('./'));
      await import(new URL(dependency,url));
    }
    assert.doesNotMatch(source,/runtime\.js|tools\/|tests\//);
    if(!process.env.BAMBOO_BROWSER_ASSETS){
      const compatibility=await import(new URL('../tools/'+name,import.meta.url));
      for(const symbol of names)assert.equal(compatibility[symbol],module[symbol]);
    }
  }
});
