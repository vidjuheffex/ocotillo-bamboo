/** Real Pyodide/Ocotillo scene transport; no AudioContext or input operations. */
export async function openAudioScene({manifest = '/audio-scene.json', packages = []} = {}) {
  const { wheel, files, source, sources = {} } = await (await fetch(manifest)).json();
  const { startPython, installGame, callScheme } = await import('/runtime.js');
  const py = await startPython();
  await py.loadPackage([new URL(wheel, location.href).href, ...packages]);
  await installGame(py, ['python']);
  py.FS.mkdirTree('/game/.scheme-build');
  for (const [name, data] of Object.entries(files)) py.FS.writeFile('/game/.scheme-build/' + name, data);
  for (const [name, data] of Object.entries(sources)) py.FS.writeFile('/game/' + name, data);
  py.FS.writeFile('/game/browser-audio.scm', source);
  const loader = py.pyimport('ocotillo');
  let session;
  try { session = await callScheme(loader.load, '/game/browser-audio.scm'); }
  finally { loader.destroy(); }
  const procedures = new Map();
  const call = async (name, ...args) => {
    if (!procedures.has(name)) procedures.set(name, session.get(name));
    return callScheme(procedures.get(name), ...args);
  };
  let released=false;
  return { call, release() {
    if(released)return;released=true;
    const errors=[];
    for (const procedure of procedures.values()) try { procedure.destroy(); } catch(error) { errors.push(error); }
    procedures.clear();
    try { session.destroy(); } catch(error) { errors.push(error); }
    if(errors.length)throw new AggregateError(errors,'Scene proxy release failed');
  } };
}
