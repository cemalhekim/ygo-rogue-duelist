// Controller attack aim (handheld fork, 2026-11-24). Dragging a monster onto its target (attack-drag.js) has no
// controller equivalent, so in console mode, while you choose what to attack, an arrow springs from your attacker to the
// selected target and follows the selection as it moves. Direct attacks point at the opponent's portrait.
// api: {state() -> null | {from: Element, to: Element|null}}: the attacker zone and, for a direct attack prompt, the
// opponent's portrait; otherwise the arrow points at whatever the controller has selected.
import {pageZoom} from './ui-zoom.js';

export function installPadAim(api){
 let arrow=null,source=null,raf=0,shown=false;
 function make(){
  arrow=document.createElement('div');arrow.className='pad-aim';arrow.setAttribute('aria-hidden','true');
  arrow.innerHTML='<i class="pad-aim-trail"></i><b class="pad-aim-head"></b>';
  document.body.append(arrow);
 }
 function hide(){
  if(shown){arrow.classList.remove('on');shown=false}
  source?.classList.remove('pad-aim-source');source=null;
 }
 function frame(){
  raf=requestAnimationFrame(frame);
  const s=api.state();
  const to=s&&(s.to||document.querySelector('.duel [data-pad-focus]'));
  if(!s||!s.from?.isConnected||!to?.isConnected||to===s.from||!document.documentElement.classList.contains('pad-active')){hide();return}
  if(!arrow)make();
  if(source!==s.from){source?.classList.remove('pad-aim-source');source=s.from;source.classList.add('pad-aim-source')}
  const z=pageZoom()||1,a=s.from.getBoundingClientRect(),b=to.getBoundingClientRect();
  const x0=(a.left+a.width/2)/z,y0=(a.top+a.height/2)/z,x1=(b.left+b.width/2)/z,y1=(b.top+b.height/2)/z;
  // Stop short of the target's centre so the head sits on its edge.
  const dx=x1-x0,dy=y1-y0,len=Math.max(0,Math.hypot(dx,dy)-Math.min(b.width,b.height)/z*.35);
  arrow.style.left=x0+'px';arrow.style.top=y0+'px';
  arrow.style.setProperty('--aim-angle',Math.atan2(dy,dx)+'rad');arrow.style.setProperty('--aim-length',len+'px');
  arrow.classList.toggle('on-enemy',!!to.closest?.('[data-zone^="1,"],.field-character:not(.own),.life.enemy'));
  if(!shown){arrow.classList.remove('on');void arrow.offsetWidth;arrow.classList.add('on');shown=true}
 }
 raf=requestAnimationFrame(frame);
 return ()=>{cancelAnimationFrame(raf);hide();arrow?.remove();arrow=null};
}
