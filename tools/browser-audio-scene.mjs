/** Real Pyodide/Ocotillo scene transport; no AudioContext or input operations. */
export async function openAudioScene({manifest = '/audio-scene.json', packages = []} = {}) {
  const { wheel, files, source } = await (await fetch(manifest)).json();
  const { startPython, installGame, callScheme } = await import('/runtime.js');
  const py = await startPython();
  await py.loadPackage([new URL(wheel, location.href).href, ...packages]);
  await installGame(py, ['python']);
  py.FS.mkdirTree('/game/.scheme-build');
  for (const [name, data] of Object.entries(files)) py.FS.writeFile('/game/.scheme-build/' + name, data);
  py.FS.writeFile('/game/browser-audio.scm', source);
  const loader = py.pyimport('ocotillo');
  const session = await callScheme(loader.load, '/game/browser-audio.scm');
  loader.destroy();
  const procedures = new Map();
  const call = async (name, ...args) => {
    if (!procedures.has(name)) procedures.set(name, session.get(name));
    return callScheme(procedures.get(name), ...args);
  };
  return { call, release() {
    for (const procedure of procedures.values()) procedure.destroy();
    session.destroy();
  } };
}
