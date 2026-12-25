# The three expected numbers of the shock tubes in blocks1d/hll_run, computed in Python f64. No code is shared with Rattle.
# From the repository root: python3 -I blocks1d/checks/P1-3.py
import math,re,struct
bits=lambda x: struct.unpack('<Q',struct.pack('<d',x))[0]
rot=lambda h:((h<<5)|(h>>59))&(2**64-1)
larger=lambda a,b: b if a<=b else a
smaller=lambda a,b: -larger(-a,-b)
minmod=lambda a,b: larger(0.0,smaller(a,b))+smaller(0.0,larger(a,b))
def prim(g,q):
    r,m,e=q; p=(g-1.0)*(e-m*m/(2.0*r)); return m/r,p,math.sqrt(g*p/r)
def face(g,l,r):
    (ul,pl,cl),(ur,pr,cr)=prim(g,l),prim(g,r)
    a=[l[1],l[1]*ul+pl,(l[2]+pl)*ul]; b=[r[1],r[1]*ur+pr,(r[2]+pr)*ur]
    sl=smaller(0.0,smaller(ul-cl,ur-cr)); sr=larger(0.0,larger(ul+cl,ur+cr))
    f=[(sr*a[k]-sl*b[k]+sl*sr*(r[k]-l[k]))/(sr-sl) if sl<sr else a[k] for k in range(3)]
    return f,larger(-sl,sr)
def constant(a,b,c): return b,b
def muscl(a,b,c):
    h=[minmod(1.0*(y-x),1.0*(z-y))*0.5 for x,y,z in zip(a,b,c)]
    return [y-d for y,d in zip(b,h)],[y+d for y,d in zip(b,h)]
def faces(g,u,rec,ring):
    n=len(u); T=[rec(u[i-1] if i>0 or ring else u[0],u[i],u[(i+1)%n] if i+1<n or ring else u[n-1]) for i in range(n)]
    left=T[-1][1] if ring else rec(u[0],u[0],u[0])[1]; right=T[0][0] if ring else rec(u[-1],u[-1],u[-1])[0]
    F=[face(g,l,r) for l,r in zip([left]+[t[1] for t in T],[t[0] for t in T]+[right])]
    w=0.0
    for _,s in F: w=larger(w,s)
    return [f for f,_ in F],w
upd=lambda u,k,F:[[u[i][c]-k*(F[i+1][c]-F[i][c]) for c in range(3)] for i in range(len(u))]
def number(rec,ring,rk2,g=1.4,n=50,dx=0.02,cfl=0.2,end=0.1):
    u=[[1.0,0.0,2.5] if i<25 else [0.125,0.0,0.25] for i in range(n)]; t=0.0; s=0
    while t<end:
        F,w=faces(g,u,rec,ring); left=end-t; by=cfl*dx/w; dt=by if by<left else left; k=dt/dx
        assert 0.0<=k<=10.0 and k*w<=0.401
        total=t+dt; t=end if dt==left else (total if total<end else end)
        v=upd(u,k,F)
        if rk2: v=[[0.5*a+0.5*b for a,b in zip(x,y)] for x,y in zip(u,upd(v,k,faces(g,v,rec,ring)[0]))]
        u=v; s+=1
    h=1
    for q in u:
        for x in q: h=rot(h)^bits(x)
    return rot(rot(h)^bits(t))^s,s
main=open('blocks1d/hll_run/src/main.rt',encoding='utf-8').read(); main=main[main.index('fn main()'):]
for name,case in (('first',(constant,False,False)),('second',(muscl,False,True)),('ring',(muscl,True,True))):
    value,steps=number(*case); found=re.findall(rf'\b{name} == (\d+)\b',main)
    print(name,value,'steps',steps)
    if found!=[str(value)]: raise SystemExit(f'ERROR: {name} in main is {found}')
print('HLL_REFERENCE=PASS (3 numbers)')
