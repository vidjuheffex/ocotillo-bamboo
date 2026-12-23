import test from 'node:test';
import assert from 'node:assert/strict';
import {createExampleVisibility} from '../examples/browser/visibility.mjs';
test('manual pause survives hide/show and resumes only explicitly',()=>{
  const listeners=new Map(),document={hidden:false,addEventListener:(n,f)=>listeners.set(n,f),removeEventListener:n=>listeners.delete(n)};
  const visibility=createExampleVisibility(document);
  visibility.paused=true;document.hidden=true;document.hidden=false;
  assert.equal(visibility.document.hidden,true);
  visibility.paused=false;assert.equal(visibility.document.hidden,false);
  document.hidden=true;assert.equal(visibility.document.hidden,true);
  const callback=()=>{};visibility.document.addEventListener('visibilitychange',callback);
  assert.equal(listeners.get('visibilitychange'),callback);
  visibility.document.removeEventListener('visibilitychange',callback);assert.equal(listeners.size,0);
});
