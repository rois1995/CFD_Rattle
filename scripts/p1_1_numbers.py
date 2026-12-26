# The 30 expected numbers of blocks1d/scheme_run (P1-1), computed in Python f64. No code is shared with Rattle.
# From the repository root: python3 -I scripts/p1_1_numbers.py
# It stops with an error if a number in blocks1d/scheme_run/src/main.rt is different.
import re,struct
bits=lambda x: struct.unpack('<Q',struct.pack('<d',x))[0]
rot=lambda h:((h<<5)|(h>>59))&(2**64-1)
larger=lambda a,b: b if a<=b else a
smaller=lambda a,b: -larger(-a,-b)
minmod=lambda a,b: larger(0.0,smaller(a,b))+smaller(0.0,larger(a,b))
def face(l,r):
    a=abs(l); b=abs(r); w=b if a<b else a
    return 0.5*(l*l*0.5+r*r*0.5)-(w*0.5)*(r-l)
def constant(back,fwd,a,b,c): return b,b
def muscl(back,fwd,a,b,c):
    h=minmod(back*(b-a),fwd*(c-b))*0.5
    return b-h,b+h
def euler(u,k,rec,ends,widths):
    n=len(u); w=widths; ring=ends=='periodic'; T=[]
    for i in range(n):
        a=u[i-1] if i>0 or ring else u[0]; c=u[(i+1)%n] if i+1<n or ring else u[n-1]
        back,fwd=(1.0,1.0) if w is None else (2.0*w[i]/(w[i-1]+w[i]),2.0*w[i]/(w[i]+w[(i+1)%n]))
        T.append(rec(back,fwd,a,u[i],c))
    left=T[-1][1] if ring else rec(1.0,1.0,u[0],u[0],u[0])[1]
    right=T[0][0] if ring else rec(1.0,1.0,u[-1],u[-1],u[-1])[0]
    F=[face(l,r) for l,r in zip([left]+[t[1] for t in T],[t[0] for t in T]+[right])]
    return [u[i]-(k if w is None else k/w[i])*(F[i+1]-F[i]) for i in range(n)]
mix=lambda a,u,b,e:[a*x+b*y for x,y in zip(u,e)]
def step(u,E,method):
    w=E(u)
    for a,b in {'euler':[],'rk2':[(0.5,0.5)],'rk3':[(0.75,0.25),(1/3,2/3)]}[method]: w=mix(a,u,b,E(w))
    return w
def number(n,rec,ends,mesh,method,k):
    if n==0: return 0
    u=[[1.3125,-0.7,0.45][i%3] for i in range(n)]; t=0.0; s=0
    w=[[0.4,0.5,0.8][i%3] for i in range(n)] if mesh=='widths' else None
    while t<1.0: u=step(u,lambda v:euler(v,k,rec,ends,w),method); t+=0.05; s+=1
    h=1
    for v in u: h=rot(h)^bits(v)
    return rot(rot(h)^bits(t))^s
CASES=[('first',constant,'periodic','uniform','euler',0.25),('muscl',muscl,'periodic','uniform','euler',0.125),
  ('rk2',muscl,'periodic','uniform','rk2',0.125),('outflow',muscl,'outflow','uniform','euler',0.125),
  ('widths',muscl,'periodic','widths','euler',0.05),('all',muscl,'outflow','widths','rk2',0.05)]
main=open('blocks1d/scheme_run/src/main.rt',encoding='utf-8').read(); main=main[main.index('fn main()'):]
sizes=re.findall(r'\bblack_box\(\[([\d, ]+)\]\)',main)
if sizes!=['0, 1, 2, 7, 80']: raise SystemExit(f'ERROR: the sizes in main are {sizes}')
count=0
for name,*c in CASES:
    mine=[number(n,*c) for n in (0,1,2,7,80)]; found=re.findall(rf'\blet {name} = \[([\d, ]+)\];',main); print(name,mine)
    if len(found)!=1 or [int(x) for x in found[0].split(',')]!=mine: raise SystemExit(f'ERROR: {name} in main is {found}')
    if len(re.findall(rf'!= {name}\[i\]',main))!=1: raise SystemExit(f'ERROR: main does not use {name} once')
    count+=len(mine)
print(f'SCHEME_NUMBERS=PASS ({count} numbers)')
