"""Build the standalone offline guide with Python 3. Print it at 100% with backgrounds."""
from pathlib import Path
from html import escape as esc
from collections import defaultdict
import re
D=Path(__file__).resolve().parent
def read(name): return (D/name).read_text(encoding='utf8')
refs={}
for i,row in enumerate(read('sources.txt').splitlines(),1):
    k,kind,org,name,note,url=row.split('|')
    assert k not in refs and url.startswith('https://')
    refs[k]=(i,kind,org,name,note,url)
pages=[None,None]
groups=defaultdict(list)
used=set()
def cite(m):
    k=m[1]
    i,kind,org,name,note,url=refs[k]
    used.add(k)
    return f'<a class="cite" href="{esc(url)}" target="_blank" rel="noopener" aria-label="Source {i}, {esc(org)}. {esc(name)}" title="{esc(org)} · {esc(name)}">[{i:02}]</a>'
def fmt(s):
    s=re.sub(r'\*\*(.+?)\*\*',r'<strong>\1</strong>',esc(s))
    return re.sub(r'\[([a-z0-9]+)\]',cite,s)
def table(rows):
    n=len(rows[0])
    def row(cells,tag):
        assert len(cells)==n
        return '<tr>'+''.join(f'<{tag} data-col="{esc(rows[0][i])}">{fmt(c)}</{tag}>' for i,c in enumerate(cells))+'</tr>'
    return f'<div class="tbl"><table class="cols{n}"><thead>{row(rows[0],"th")}</thead><tbody>'+''.join(row(r,"td") for r in rows[1:])+'</tbody></table></div>'
fig={}
fig['space']='''<figure class="space"><div class="bands"><b>Throw</b><b>Jab</b><b>Long poke</b><b>Outside reach</b></div><div class="scale"><span>0</span><span>0.55</span><span>0.8</span><span>1.6</span><span>2.2</span></div><figcaption>Longest distance covered by each move, measured in body widths. These nested ranges use the example on page 29. A jab also reaches inside throw range.</figcaption></figure>'''
fig['time']='''<figure class="timelab"><div id="controls"><label>A’s advantage <output id="advOut">+2</output><input id="adv" aria-label="A’s advantage" type="range" min="-6" max="6" value="2"></label><label>A’s startup <output id="aOut">5</output><input id="a" aria-label="A’s startup" type="range" min="2" max="10" value="5"></label><label>B’s startup <output id="bOut">4</output><input id="b" aria-label="B’s startup" type="range" min="2" max="10" value="4"></label><button type="button" id="reset">Reset</button></div>
<div id="ticks" aria-hidden="true"></div><div class="key"><span><i class="locked"></i>Locked</span><span><i class="wind"></i>Startup</span><span><i class="active"></i>First active</span></div>
<figcaption id="outcome" aria-live="polite"></figcaption><div class="webonly tweak">Change the values to compare first contact. The examples below use the original settings. Simultaneous hits trade in this model.</div></figure>'''
def flow(parts,legend):
    return '<figure><div class="flow">'+''.join(f'<div><small>{a}</small><b>{b}</b></div>' for a,b in parts)+'</div><figcaption>'+legend+'</figcaption></figure>'
fig['pipeline']=flow([('01 / INPUT','Press'),('02 / DEVICE','Sample'),('03 / GAME','Simulate'),('04 / GPU','Render'),('05 / SCREEN','Display')],'A delay anywhere along this path can feel like a slow attack. Each segment can also vary between presses.')
fig['roll']=flow([('40','Predict'),('41','Advance'),('42','Advance'),('40-42','Correct'),('43','Continue')],'The late input disagrees with the prediction. Three past ticks need new results before the next live tick.')
fig['rates']='''<figure class="rates"><div><b>Equal mix</b><span><i style="width:50%"></i></span><em>50%</em></div><div><b>80 / 20 mix</b><span><i style="width:62%"></i></span><em>62%</em></div><figcaption>Expected overall wins. Bar length runs from 0% to 100%. Only the frequency of the two opponents changes.</figcaption></figure>'''
def page(p,g,title,tag,content,cls=''):
    return f'''<section class="page {cls}" id="p{p}" aria-label="{esc(title)}"><div class="inner"><div class="top"><span><i></i>{esc(g)}</span><span>{esc(tag)}</span></div><h2>{esc(title)}</h2>{content}</div><footer><span>Fighting game design</span><a href="#p2" aria-label="Contents">Contents</a><b>{p:02}</b></footer></section>'''
for raw in re.split(r'(?m)^# ',read('chapters.txt'))[1:]:
    head,*lines=raw.strip().splitlines()
    g,title,tag=head.split(' | ')
    p=len(pages)+1
    groups[g].append((p,title,tag))
    content=''
    rows=[]
    for l in lines+['']:
        if l.startswith('|'):
            rows.append([c.strip() for c in l[1:-1].split('|')])
            continue
        if rows: content+=table(rows); rows=[]
        if l.startswith('> '):content+=f'<p class="lead">{fmt(l[2:])}</p>'
        elif l.startswith('## '):content+=f'<h3>{fmt(l[3:])}</h3>'
        elif l.startswith('! '):content+=f'<div class="test"><b>Playtest</b><div>{fmt(l[2:])}</div></div>'
        elif l.startswith('@'):content+=fig[l[1:]]
        elif l: content+=f'<p>{fmt(l)}</p>'
    pages.append(page(p,g,title,tag,content))
assert len(pages)==32 and used==refs.keys()
catalog=list(refs.values())
num=(len(catalog)+7)//8
for j in range(num):
    batch=catalog[j*8:(j+1)*8]
    ct=''
    for i,kind,org,name,note,url in batch:
        ct+=f'<div class="reference" id="s{i}"><b>{i:02}</b><div><small>{esc(kind)} &nbsp;/&nbsp; {esc(org)}</small><a href="{esc(url)}" target="_blank" rel="noopener">{esc(name)}</a><span>{esc(note)}</span></div></div>'
    if j==num-1:
        ct+='<h3>Reading the evidence</h3><p>This review favors first-party rules, engineering talks, game updates and studies with an explicit method. Strategy guides explain how players exploit rules. Interviews and surveys suggest goals to test. Several sources come from the same studios, so the number of citations does not measure independent agreement.</p><p>Large competitive releases are better documented here than small local scenes and mobile games. Recheck the relevant build before relying on a specific move, service feature or event rule. Use local playtests to set timing, difficulty, match length and roster scope.</p>'
    p=len(pages)+1
    pages.append(page(p,'Sources',f'Reading notes {batch[0][0]:02}-{batch[-1][0]:02}',f'{j+1} / {num}',ct,'catalog'))
    groups['Sources'].append((p,f'Reading notes {batch[0][0]:02}-{batch[-1][0]:02}',f'Entries {batch[0][0]:02}-{batch[-1][0]:02}'))
def links(items,full=False):
    return ''.join(f'<a href="#p{p}"><b>{p:02}</b><span>{esc(title if full else tag)}</span></a>' for p,title,tag in items)
def group(g,full=False):
    return f'<div class="group"><h4>{g}</h4>{links(groups[g],full)}</div>'
# Split the seven player-experience entries to keep the two columns even.
def column(left):
    if left: return ''.join(group(g,True) for g in list(groups)[:3])+'<div class="group"><h4>Player experience</h4>'+links(groups['Player experience'][:4],True)+'</div>'
    return '<div class="group"><h4>Player experience / continued</h4>'+links(groups['Player experience'][4:],True)+'</div>'+''.join(group(g,True) for g in list(groups)[4:7])
toc=f'<p class="lead">Choose a chapter by the problem you want to solve. Each ends with a test you can run during development.</p><div class="columns"><div>{column(True)}</div><div>{column(False)}</div></div><a class="tocend" href="#p33">33-40 &nbsp;&nbsp; Annotated sources · {len(refs)} entries</a>'
pages[1]=page(2,'Field guide','Find your starting point','Contents',toc,'toc')
pages[0]=read('cover.html').strip()
nav=links([(1,'','Overview'),(2,'','Contents')])+''.join(group(g) for g in groups)
doc=f'''<!doctype html><html lang="en"><head><meta charset="utf-8"><title>What makes a good fighting game?</title><meta name="viewport" content="width=device-width,initial-scale=1"><style>{read("guide.css")}</style></head><body>
<a class="skip" href="#p1">Skip to the guide</a>
<div class="mobile"><button id="toggle" aria-expanded="false" aria-controls="nav">Contents</button><b>Fighting game design</b></div>
<nav id="nav" aria-label="Chapter navigation"><div class="navtop"><a href="#p1" class="brand"><i></i> Field guide</a><input id="search" type="search" aria-label="Search chapters and references" placeholder="Find a topic or source"><div id="hits" role="status"></div></div>{nav}</nav>
<main>{''.join(pages)}</main><script>{read("guide.js")}</script></body></html>'''
(D.parent/'Fighting Game Design.html').write_text(doc,encoding='utf8')
print(len(pages),'pages,',len(refs),'sources')
