/** Run the browser probe from local files without starting a server or the game. */
import { readFile, readdir } from 'node:fs/promises';
import { createRequire } from 'node:module';
import { resolve, join } from 'node:path';

const web = resolve(process.env.WALK_WEST || '../walk-west', 'web');
const { chromium } = createRequire(join(web, 'package.json'))('playwright-core');
const dist = join(web, 'dist');
const wheel = (await readdir(dist)).find(name => /^panda3d-.*\.whl$/.test(name));
if (!wheel) throw new Error('Build Walk West web/dist first');
const browser = await chromium.launch({
  channel: 'chromium',
  args: ['--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--enable-gpu', '--ignore-gpu-blocklist'],
});
try {
  const page = await browser.newPage();
  page.on('console', message => console.log(message.text()));
  await page.route('**/*', async route => {
    const { pathname } = new URL(route.request().url());
    if (pathname === '/') {
      return route.fulfill({ contentType: 'text/html', body: '<canvas id="canvas" width="64" height="64"></canvas>' });
    }
    if (!['/runtime.js', '/python.zip', '/' + wheel].includes(pathname) && !pathname.startsWith('/pyodide/')) {
      return route.abort();
    }
    return route.fulfill({ path: join(dist, pathname) });
  });
  await page.goto('http://localhost/');
  const files = {};
  const build = 'dist/browser';
  for (const name of await readdir(build)) {
    if (name.endsWith('.py')) files[name] = await readFile(join(build, name), 'utf8');
  }
  const source = await readFile('tests/browser.scm', 'utf8');
  await page.evaluate(async ({ wheel, files, source }) => {
    const { startPython, installGame, callScheme } = await import('/runtime.js');
    const py = await startPython();
    window.pyodide = py;
    await py.loadPackage([new URL(wheel, location.href).href, 'pillow']);
    await installGame(py, ['python']);
    py.FS.mkdirTree('/game/.scheme-build');
    for (const [name, data] of Object.entries(files)) py.FS.writeFile('/game/.scheme-build/' + name, data);
    py.FS.writeFile('/game/browser.scm', source);
    await callScheme(py.pyimport('ocotillo').run, '/game/browser.scm');
    if (!document.querySelector('canvas').getContext('webgl2')) throw new Error('No WebGL2 context');
  }, { wheel, files, source });
} finally {
  await browser.close();
}
