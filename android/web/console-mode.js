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
 // The Windows launcher's bridge toggles fullscreen on F11 (GameWindow.cs). A console game always fills the screen, so
 // a launch that comes up windowed or maximized asks for fullscreen once the page is up.
 const fill=()=>{if(window.ShadowDesktop&&innerHeight<screen.height-2)dispatchEvent(new KeyboardEvent('keydown',{key:'F11',code:'F11',bubbles:true,cancelable:true}))};
 if(document.readyState==='complete')setTimeout(fill,300);else addEventListener('load',()=>setTimeout(fill,300),{once:true});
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

// ---- Controller wording ---------------------------------------------------------------------------------------------
// The game's help text names touch and mouse gestures. In console mode every such line is rewritten as it appears, and
// the button names become the Xbox button glyphs the legend already uses (Kenney Input Prompts, CC0).
const WORDING=[
 [/\s*·\s*Drag to scroll/g,''],[/\s*\(right-click on a computer\)/g,''],
 [/Tap a card to inspect it\. Tap it again or choose an action to play\./g,'Select a card to see it. ⒶA shows its actions, ⒳X inspects it.'],
 [/Hold a card in the deck editor to inspect it\./g,'Press ⒳X on a card in the deck editor to inspect it.'],
 [/Hold a card to inspect/g,'⒳X Inspect'],[/Hold to inspect/g,'⒳X Inspect'],[/hold for details/g,'⒳X for details'],
 [/Hold it to read it/g,'Press ⒳X to read it'],
 [/Tap (BP|EP|MP2|MP1) to/g,'Press ⒴Y and choose $1 to'],
 [/Tap ([^.,;·]+?), then tap (\w+)/g,'Select $1 with ⒶA, then choose $2'],
 [/Tap to (select|request|enlarge|spin)/g,'ⒶA to $1'],[/Tap to continue/g,'Press ⒶA to continue'],
 [/Tap the cards to change your deck\./g,'Press ⒶA on cards to change your deck.'],
 [/Click to inspect/g,'⒳X to inspect'],
 [/\bTap\b/g,'Press ⒶA on'],[/\btap\b/g,'press ⒶA on'],
];
const GLYPH={'ⒶA':'a','⒝B':'b','⒳X':'x','⒴Y':'y'};
const TOKEN=/(ⒶA|⒝B|⒳X|⒴Y)/;
const GESTURE=/\b(Tap|tap|Hold a card|Hold to|Hold it|hold for|Drag to scroll|Click to|right-click on a computer)\b/;
function rewrite(node){
 const text=node.nodeValue;if(!text||!GESTURE.test(text))return;
 const parent=node.parentElement;if(!parent||parent.closest('script,style,textarea,input,[contenteditable]'))return;
 let out=text;for(const [re,to] of WORDING)out=out.replace(re,to);
 if(out===text)return;
 if(!TOKEN.test(out)){node.nodeValue=out;return}
 const frag=document.createDocumentFragment();
 for(const part of out.split(TOKEN)){
  if(GLYPH[part]){const img=document.createElement('img');img.className='pad-glyph';img.alt=part.slice(1);img.src=`assets/pad/xbox-${GLYPH[part]}.svg`;frag.append(img)}
  else if(part)frag.append(document.createTextNode(part));
 }
 node.replaceWith(frag);
}
function sweep(root){
 if(root.nodeType===3){rewrite(root);return}
 if(root.nodeType!==1&&root.nodeType!==11)return;
 const walk=document.createTreeWalker(root,NodeFilter.SHOW_TEXT),found=[];
 while(walk.nextNode())if(GESTURE.test(walk.currentNode.nodeValue))found.push(walk.currentNode);
 found.forEach(rewrite);
}
export function installControllerWording(){
 if(!CONSOLE)return;
 sweep(document.body);
 new MutationObserver(list=>{for(const m of list){if(m.type==='characterData')rewrite(m.target);else for(const n of m.addedNodes)sweep(n)}})
  .observe(document.documentElement,{subtree:true,childList:true,characterData:true});
}

// ---- Controller keyboard ---------------------------------------------------------------------------------------------
// A on a text field opens an on-screen keyboard (a modal dialog, so the controller layer keeps the selection inside it
// and B closes it). Every key edits the field and fires `input`, so live searches filter while you type; OK fires
// `change` and an Enter keydown, which submits the in-duel card-name declaration and the collection search.
const ROWS=['1234567890','QWERTYUIOP','ASDFGHJKL-','ZXCVBNM\'.,'];
let board=null,field=null,caps=false;
function keyboard(){
 if(board)return board;
 board=document.createElement('dialog');board.className='pad-keyboard';
 board.innerHTML=`<div class="pad-kb-field" aria-live="polite"></div>${ROWS.map(r=>`<div class="pad-kb-row">${[...r].map(k=>`<button type="button" data-key="${k==='\''?'&#39;':k}"${k==='Q'?' autofocus':''}>${k}</button>`).join('')}</div>`).join('')}<div class="pad-kb-row pad-kb-wide"><button type="button" data-kb="caps">Aa</button><button type="button" data-kb="space">Space</button><button type="button" data-kb="back">⌫</button><button type="button" data-kb="clear">Clear</button><button type="button" class="primary" data-kb="ok">OK</button></div>`;
 board.addEventListener('click',e=>{
  const b=e.target.closest('button');if(!b||!field)return;
  const k=b.dataset.key,act=b.dataset.kb;
  if(k)put(caps?k:k.toLowerCase());
  else if(act==='space')put(' ');
  else if(act==='back')edit(field.value.slice(0,-1));
  else if(act==='clear')edit('');
  else if(act==='caps'){caps=!caps;paint()}
  else if(act==='ok')finish(true);
 });
 board.addEventListener('cancel',e=>{e.preventDefault();finish(false)});
 return board;
}
const paint=()=>{if(!board)return;board.querySelector('.pad-kb-field').textContent=(field?.value||'')+'▏';board.classList.toggle('caps',caps);for(const b of board.querySelectorAll('[data-key]'))b.textContent=caps?b.dataset.key:b.dataset.key.toLowerCase()};
function edit(value){if(field.maxLength>0)value=value.slice(0,field.maxLength);field.value=value;field.dispatchEvent(new Event('input',{bubbles:true}));paint()}
const put=ch=>edit(field.value+ch);
function finish(submit){
 const f=field;board.close();field=null;
 if(!f?.isConnected)return;
 f.dispatchEvent(new Event('change',{bubbles:true}));
 if(submit)f.dispatchEvent(new KeyboardEvent('keydown',{key:'Enter',code:'Enter',keyCode:13,which:13,bubbles:true}));
}
export function openKeyboard(input){
 if(!CONSOLE||!input||input.readOnly||input.disabled)return false;
 if(!['text','search','',undefined].includes(input.type)&&input.tagName!=='TEXTAREA')return false;
 field=input;caps=input.value===''&&!/search/i.test(input.type+input.id+input.className);
 const kb=keyboard(),host=input.closest('dialog[open]')||document.body;if(kb.parentElement!==host)host.append(kb);
 paint();if(!kb.open)kb.showModal();
 return true;
}
