const $ = id => document.getElementById(id);
const val = id => +$(id).value;
function frameModel(adv,a,b) {
  const sa = 1+Math.max(0,-adv), sb = 1+Math.max(0,adv);
  const ha = sa+a-1, hb = sb+b-1;
  const winner = ha===hb ? 'Trade' : ha<hb ? 'A' : 'B';
  const forced = ha<sb || hb<sa;
  return {sa,sb,ha,hb,winner,forced};
}
function paint() {
  const adv=val('adv'),a=val('a'),b=val('b');
  const {sa,sb,ha,hb,winner,forced}=frameModel(adv,a,b);
  $('advOut').textContent=(adv>0?'+':'')+adv;
  $('aOut').textContent=a; $('bOut').textContent=b;
  const n=Math.max(7,ha,hb);
  const cells=(s,h)=>Array.from({length:n},(_,k)=>{
    const t=k+1, cl=t<s?'locked':t<h?'wind':t===h?'active':'';
    return '<span class="'+cl+(t>Math.min(ha,hb)?' late':'')+'">'+(t===h?'×':'')+'</span>';
  }).join('');
  const digits=Array.from({length:n},(_,k)=>'<small>'+(k+1)+'</small>').join('');
  $('ticks').style.setProperty('--n',n);
  $('ticks').innerHTML='<b></b>'+digits+'<b>A</b>'+cells(sa,ha)+'<b>B</b>'+cells(sb,hb);
  let result=winner==='Trade'?'Both strikes trade.':winner+' hits first. ';
  if (winner!=='Trade') result+=forced?'The other fighter is still locked.':'The other fighter could have blocked.';
  $('outcome').textContent='Planned contact on ticks '+ha+' (A) and '+hb+' (B). '+result;
}
for (const id of ['adv','a','b']) $(id).addEventListener('input',paint);
function resetLab() { $('adv').value=2;$('a').value=5;$('b').value=4;paint(); }
$('reset').addEventListener('click',resetLab);
let old;
window.addEventListener('beforeprint',()=>{if(!old)old=['adv','a','b'].map(val);resetLab()});
window.addEventListener('afterprint',()=>{if(old){['adv','a','b'].forEach((k,i)=>$(k).value=old[i]);old=null;paint()}});
paint();
const pages=Array.from(document.querySelectorAll('.page'));
const links=Array.from(document.querySelectorAll('nav a:not(.brand)'));
function showNav(v) {
  $('nav').classList.toggle('open',v);
  $('toggle').setAttribute('aria-expanded',v);
}
$('toggle').onclick=()=>showNav(!$('nav').classList.contains('open'));
$('nav').addEventListener('click',e=>{if(e.target.closest('a'))showNav(false)});
document.addEventListener('keydown',e=>{if(e.key==='Escape')showNav(false)});
const terms=pages.map(p=>p.textContent.toLowerCase());
$('search').addEventListener('input',()=>{
  const q=$('search').value.trim().toLowerCase();
  let count=0;
  links.forEach((a,i)=>{
    const yes=terms[i].includes(q) || a.textContent.toLowerCase().includes(q);
    a.hidden=!yes;
    if(yes) count++;
  });
  document.querySelectorAll('nav .group').forEach(g=>g.hidden=!g.querySelector('a:not([hidden])'));
  $('hits').textContent=q?count+' matching page'+(count===1?'':'s'):'';
});
let selected=-1;
function markCurrent(){
  let n=0;
  for(let i=0;i<pages.length;i++){ if(pages[i].getBoundingClientRect().top<=innerHeight*.32)n=i;else break; }
  if(n===selected)return;
  if(selected>=0)links[selected].removeAttribute('aria-current');
  links[n].setAttribute('aria-current','page');selected=n;
}
window.addEventListener('scroll',markCurrent,{passive:true});
markCurrent();
