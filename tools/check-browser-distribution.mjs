// Artifact membership test; uv builds the wheel from this source archive.
import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
const archive=process.argv[2];
const entries=execFileSync('tar',['-tf',archive],{encoding:'utf8'}).trim().split('\n').map(path=>path.split('/').slice(1).join('/')).filter(Boolean);
for(const name of ['app.scm','policy.scm','app.mjs','visibility.mjs','index.html','serve.mjs','runtime.mjs','bootstrap.mjs','scene.mjs','assemble-runtime.mjs'])
  assert.ok(entries.includes('examples/browser/'+name),'missing source example '+name);
const assets=entries.filter(path=>path.startsWith('src/ocotillo_bamboo/browser/')&&!path.endsWith('/'));
assert.equal(assets.length,5);
assert.ok(assets.every(path=>/browser-(driver|pointer|fullscreen|audio|lifecycle)\.mjs$/.test(path)));
assert.ok(!entries.some(path=>/^(tools|tests)\/.*(?:doubles|probe)|runtime\.js$|panda3d-.*\.whl$/.test(path)));
console.log('Source archive: complete five-adapter closure and example; no probe/runtime payload.');
