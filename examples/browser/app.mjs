import {openAudioScene} from '/browser-audio-scene.mjs';
import {startBrowserLifecycle} from '/browser-lifecycle.mjs';
import {createBrowserPointer} from '/browser-pointer.mjs';
import {createBrowserFullscreen} from '/browser-fullscreen.mjs';
import {createBrowserAudio} from '/browser-audio.mjs';
import {createExampleVisibility} from './visibility.mjs';

/**
 * Start with the Start button handler below. scene.mjs opens the Scheme
 * application, then the lifecycle adapter drives its frames. This file
 * connects the page controls to those adapters.
 */
const visibility=createExampleVisibility(document);
const $=id=>document.getElementById(id), canvas=$('canvas');
let app,audio,pointer,fullscreen,voice,starting=false,leaving=false,paused=false;
const log=value=>{$('log').textContent=typeof value==='string'?value:JSON.stringify(value,null,2);};
const report=error=>log('ERROR: '+(error.stack||error));
function disable(){for(const control of document.querySelectorAll('button,input'))control.disabled=true;}

/**
 * Disable new input immediately. Wait for the lifecycle to finish cleanup
 * before telling the user it is safe to leave the page.
 */
async function dispose(){
  disable();log('Disposal pending: draining callbacks and browser requests...');
  if(app){await app.dispose();log({status:'Disposed',schemeAudioCleanup:app.bridgeCleanup});}
}
$('start').onclick=async()=>{
  if(starting)return;starting=true;$('start').disabled=true;log('Loading host-provided runtime...');
  let scene,transferred=false;
  try{
    scene=await openAudioScene({packages:['pillow']});
    pointer=createBrowserPointer({document,canvas});
    fullscreen=createBrowserFullscreen({document,element:$('stage'),gestureTarget:$('full')});
    audio=createBrowserAudio({AudioContext:window.AudioContext,document,gestureTarget:$('activate')});
    /**
     * From here the lifecycle owns cleanup, including failed startup.
     * The catch block below handles resources created before this handoff.
     */
    transferred=true;
    app=await startBrowserLifecycle({scene,document:visibility.document,canvas,pointer,fullscreen,audio,
      devicePixelRatio:()=>devicePixelRatio,requestFrame:fn=>requestAnimationFrame(fn),cancelFrame:id=>cancelAnimationFrame(id)});
    app.finished.catch(error=>{disable();report(error);});
    if(leaving){await dispose();return;}
    for(const control of document.querySelectorAll('button,input'))if(control.id!=='start')control.disabled=false;
    log('Running. Click canvas to turn the triangle. No permission or audio request has been made.');
  }catch(error){
    if(!transferred&&scene){
      try{await scene.call('probe-close!');}catch{}
      await Promise.allSettled([pointer?.dispose(),fullscreen?.dispose(),audio?.dispose()]);scene.release();
    }
    disable();report(error);
  }
};

/**
 * Keep each permission request in its own click handler. Pass the original
 * event through so the adapter can check which control received the gesture.
 */
canvas.onclick=event=>{if(app&&!paused)log({pointerSubmitted:app.capture(event)});};
$('full').onclick=event=>log({fullscreenSubmitted:app.fullscreen(event)});
$('activate').onclick=event=>log({audioSubmitted:app.activate(event),state:audio.state,active:audio.active});
$('release').onclick=()=>{pointer.release();fullscreen.release();};

/**
 * Remember a manual pause across tab changes. Resume restarts frames
 * and leaves pointer capture and playback up to the user.
 */
$('pause').onclick=()=>{
  paused=!paused;visibility.paused=paused;pointer.release();voice?.stop();
  if(paused)app.suspend();else app.resume();
  $('pause').textContent=paused?'Resume':'Pause';log(paused?'Paused. Resume explicitly.':'Resumed with clock reset; no automatic capture/playback.');
};
$('audible').onchange=()=>voice?.stop();

/**
 * Activation prepares the audio context. This separate action creates a
 * half-second buffer. The user must opt in before it carries audible samples.
 */
$('play').onclick=()=>{
  try{
    if(!audio.active)throw new Error('Activate audio explicitly and wait for actual running state first.');
    voice?.dispose();
    const buffer=audio.context.createBuffer(1,4000,8000);
    if($('audible').checked){const samples=buffer.getChannelData(0);for(let i=0;i<samples.length;i++)samples[i]=Math.sin(2*Math.PI*220*i/8000);}
    voice=audio.createVoice(buffer,{gain:$('audible').checked?0.03:0});voice.play();
    log($('audible').checked?'Explicit quiet half-second tone requested.':'Explicit half-second zero-gain silence requested.');
  }catch(error){report(error);}
};
$('stop').onclick=()=>voice?.stop();
$('status').onclick=async()=>{try{const native=await app.inspect();if(native!==undefined)log({native:JSON.parse(native),paused,pointer:pointer.state,fullscreen:fullscreen.state,audio:audio.state,audioActive:audio.active,hasAudioContext:audio.context!==null,playing:voice?.playing??false,devicePixelRatio,pixelRatio:1});}catch(error){report(error);}};
$('dispose').onclick=()=>{void dispose().catch(report);};
addEventListener('pagehide',()=>{leaving=true;if(app)void dispose().catch(()=>{});},{once:true});
