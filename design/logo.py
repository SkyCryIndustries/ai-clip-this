import subprocess
DEFS='''<defs>
<linearGradient id="sky" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#7CC0EE"/><stop offset=".62" stop-color="#CFE7F8"/><stop offset="1" stop-color="#EEF6FD"/></linearGradient>
<linearGradient id="co" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#FF9C7C"/><stop offset="1" stop-color="#E8583A"/></linearGradient>
<linearGradient id="co2" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#FF8A66"/><stop offset="1" stop-color="#DB4A2C"/></linearGradient>
</defs>'''
def mountains(o=0):
    return f'''<g transform="translate(0,{o})">
<path d="M-60 830 L150 560 L250 660 L420 470 L560 640 L700 500 L800 610 L900 520 L1090 740 L1090 1100 L-60 1100Z" fill="#8DB8DF"/>
<path d="M420 470 L372 524 L410 512 L436 548 L470 531Z M700 500 L655 546 L694 536 L718 566 L744 548Z" fill="#E9F4FC"/>
<path d="M-60 900 L190 730 L360 830 L560 700 L760 820 L920 730 L1090 860 L1090 1100 L-60 1100Z" fill="#5BA3D9"/>
<path d="M-60 990 L240 880 L520 960 L800 870 L1090 970 L1090 1100 L-60 1100Z" fill="#EEF6FD"/></g>'''
# play triangle A(330,235) B(330,789) C(800,512), cut along a slanted line; right piece shifted
import math
A=(318,212);B=(318,812);C=(836,512)
def onAC(t): return (A[0]+(C[0]-A[0])*t, A[1]+(C[1]-A[1])*t)
def onBC(t): return (B[0]+(C[0]-B[0])*t, B[1]+(C[1]-B[1])*t)
def pts(p): return ' '.join(f'{x:.1f},{y:.1f}' for x,y in p)
def play(dx=34,dy=-30):
    p=onAC(.56); q=onBC(.34)
    left=[(A[0],A[1]+44),(A[0]+38,A[1]+22-0),p,q,(B[0]+38,B[1]-22),(B[0],B[1]-44)]
    tip=[p,(C[0]-34,C[1]-20),(C[0]-34,C[1]+20),q]
    tip=[(x+dx,y+dy) for x,y in tip]
    st='stroke="#fff" stroke-width="26" stroke-linejoin="round" paint-order="stroke"'
    return (f'<polygon points="{pts(left)}" fill="url(#co)" {st}/><polygon points="{pts(tip)}" fill="url(#co2)" {st}/>')
def star(x,y,r,f='#fff'):
    k=r*.2
    return f'<path d="M{x} {y-r} L{x+k} {y-k} L{x+r} {y} L{x+k} {y+k} L{x} {y+r} L{x-k} {y+k} L{x-r} {y} L{x-k} {y-k}Z" fill="{f}"/>'
fg=play()+star(790,250,96)+star(905,365,42)
def svg(body,w=1024,h=1024): return f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {w} {h}">{DEFS}{body}</svg>'
bg='<rect width="1024" height="1024" fill="url(#sky)"/>'+mountains()
c=150
oct=f'M{c} 24 H{1024-c} L1000 {c} V{1024-c} L{1024-c} 1000 H{c} L24 {1024-c} V{c}Z'
badge=f'<clipPath id="o"><path d="{oct}"/></clipPath><g clip-path="url(#o)">{bg}</g>{fg}<path d="{oct}" fill="none" stroke="#5BA3D9" stroke-width="22"/>'
S={'logo':svg(badge),'full':svg(bg+fg),
 # adaptatif : 108dp dont 72 visibles, contenu dans le cercle de 66dp
 'abg':svg(f'<rect width="1024" height="1024" fill="url(#sky)"/><g transform="translate(512,512) scale(.86) translate(-512,-512)"><rect x="-100" y="900" width="1224" height="400" fill="#EEF6FD"/>'+mountains(-60)+'</g>'),
 'afg':svg(f'<g transform="translate(512,512) scale(.56) translate(-575,-512)">{fg}</g>')}
import re
mono=re.sub(r'fill="url\(#co2?\)"','fill="#fff"',play(60,-52)).replace('stroke="#fff" stroke-width="26"','')
S['amono']=svg(f'<g transform="translate(512,512) scale(.56) translate(-575,-512)">{mono}{star(790,250,96)}</g>')
for n,s in S.items():
    open(n+'.svg','w').write(s); subprocess.run(['rsvg-convert','-w','1024',n+'.svg','-o',n+'.png'],check=True)
small=f'<clipPath id="o"><path d="{oct}"/></clipPath><g clip-path="url(#o)">{bg}</g><g transform="translate(512,512) scale(1.22) translate(-560,-505)">{play()}</g><path d="{oct}" fill="none" stroke="#5BA3D9" stroke-width="40"/>'
open('small.svg','w').write(svg(small)); subprocess.run(['rsvg-convert','-w','1024','small.svg','-o','small.png'],check=True)
