// Handheld console mode (handheld fork, 2026-11-24): the game is played with a controller only, like a console game.
// The handheld build adds class="console" to <html>; `?console` or localStorage "ygo-console"="1" turns it on elsewhere.
// In console mode no mouse, touch or wheel input reaches the game, nothing scrolls on its own, and every list follows
// the controller selection with an eased scroll instead of jumping.
import {pageZoom} from './ui-zoom.js';

export const CONSOLE=(()=>{try{return document.documentElement.classList.contains('console')||new URLSearchParams(location.search).has('console')||localStorage.getItem('ygo-console')==='1'}catch{return document.documentElement.classList.contains('console')}})();

// Trusted (real) pointer, touch and wheel input is swallowed before any game listener sees it. The controller layer
// replays its own synthetic events, which are not trusted, so they still arrive.
const BLOCKED=['pointerdown','pointerup','pointermove','pointerover','pointerout','pointerenter','pointerleave','pointercancel','mousedown','mouseup','mousemove','mouseover','mouseout','click','auxclick','dblclick','contextmenu','wheel','touchstart','touchmove','touchend','touchcancel','dragstart','selectstart','gesturestart'];
export function installConsoleMode(){
 if(!CONSOLE)return false;
 document.documentElement.classList.add('console');
 const swallow=e=>{if(e.isTrusted){if(e.cancelable)e.preventDefault();e.stopImmediatePropagation()}};
 for(const type of BLOCKED)window.addEventListener(type,swallow,{capture:true,passive:false});
 // Tab and the browser's own arrow/space/page scrolling would move the page under the controller selection.
 window.addEventListener('keydown',e=>{if(e.isTrusted&&['Tab',' ','PageUp','PageDown','Home','End','ArrowUp','ArrowDown','ArrowLeft','ArrowRight'].includes(e.key)&&!e.target.closest?.('input,textarea'))e.preventDefault()},{capture:true});
 return true;
}

const SCROLLS=/auto|scroll|overlay/;
const easeOut=t=>1-Math.pow(1-t,3);
const running=new WeakMap();
// Animates one scroller's offsets to (left, top); a newer target restarts from wherever the old animation got to.
function glide(box,left,top,ms){
 const prev=running.get(box);if(prev)cancelAnimationFrame(prev.raf);
 const x0=box.scrollLeft,y0=box.scrollTop,dx=left-x0,dy=top-y0;
 if(Math.abs(dx)<1&&Math.abs(dy)<1){running.delete(box);return Promise.resolve()}
 if(matchMedia('(prefers-reduced-motion: reduce)').matches||ms<=0){box.scrollLeft=left;box.scrollTop=top;running.delete(box);return Promise.resolve()}
 return new Promise(done=>{
  const t0=performance.now(),job={raf:0};running.set(box,job);
  const step=now=>{const k=Math.min(1,(now-t0)/ms),e=easeOut(k);box.scrollLeft=x0+dx*e;box.scrollTop=y0+dy*e;if(k<1)job.raf=requestAnimationFrame(step);else{running.delete(box);done()}};
  job.raf=requestAnimationFrame(step);
 });
}
const scrollerOf=(el,vertical)=>{
 const cs=getComputedStyle(el);
 return vertical?el.scrollHeight>el.clientHeight+2&&SCROLLS.test(cs.overflowY):el.scrollWidth>el.clientWidth+2&&SCROLLS.test(cs.overflowX);
};
// Brings `el` into view in every scrolling ancestor, keeping a margin of context around it (part of the next row or
// column), the way a console menu keeps its selection away from the edge. Resolves once every glide has finished.
export function reveal(el,{ms=200}={}){
 if(!el?.isConnected)return Promise.resolve();
 const jobs=[],z=pageZoom()||1;
 for(let box=el.parentElement;box;box=box.parentElement){
  const root=box===document.body||box===document.documentElement;
  const target=root?document.scrollingElement:box;
  const v=root?target.scrollHeight>innerHeight+2:scrollerOf(box,true),h=root?target.scrollWidth>innerWidth+2:scrollerOf(box,false);
  if(!v&&!h){if(root)break;continue}
  const r=el.getBoundingClientRect(),c=root?{top:0,left:0,bottom:innerHeight,right:innerWidth,width:innerWidth,height:innerHeight}:box.getBoundingClientRect();
  let top=target.scrollTop,left=target.scrollLeft;
  if(v){const m=Math.min(r.height*.45,c.height*.18);if(r.height>c.height-2*m)top+=(r.top-c.top-m)/z;else if(r.top<c.top+m)top+=(r.top-c.top-m)/z;else if(r.bottom>c.bottom-m)top+=(r.bottom-c.bottom+m)/z}
  if(h){const m=Math.min(r.width*.45,c.width*.18);if(r.width>c.width-2*m)left+=(r.left-c.left-m)/z;else if(r.left<c.left+m)left+=(r.left-c.left-m)/z;else if(r.right>c.right-m)left+=(r.right-c.right+m)/z}
  top=Math.max(0,Math.min(top,target.scrollHeight-target.clientHeight));left=Math.max(0,Math.min(left,target.scrollWidth-target.clientWidth));
  jobs.push(glide(target,left,top,ms));
  if(root)break;
 }
 return Promise.all(jobs);
}
// The right stick scrolls text the selection cannot step through (card text, patch notes, the duel log).
export function nudge(box,dx,dy){if(!box)return;const prev=running.get(box);if(prev){cancelAnimationFrame(prev.raf);running.delete(box)}box.scrollBy(dx,dy)}
