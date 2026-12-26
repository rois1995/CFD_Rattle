# The whole programs of P1-8, computed again in Python f64. No code is shared with Rattle.
# From the repository root: python3 -I blocks1d/checks/P1-8.py [FOLDER [REF]]
# FOLDER (blocks1d) holds the programs. REF, if given, holds one output folder of fv1d of CFD_Lean per case: then every step is compared.
import csv,math,re,struct,sys
D=sys.argv[1] if len(sys.argv)>1 else 'blocks1d'; REF=sys.argv[2] if len(sys.argv)>2 else None
bits=lambda x: struct.unpack('<Q',struct.pack('<d',x))[0]
rot=lambda h:((h<<5)|(h>>59))&(2**64-1)
def other(u,v): return len(u)!=len(v) or any(bits(a)!=bits(b) for a,b in zip(u,v))
def stop(text): raise SystemExit('ERROR: '+text)
larger=lambda a,b: b if a<=b else a
smaller=lambda a,b: -larger(-a,-b)
minmod=lambda a,b: (larger(0.0,smaller(a,b))+smaller(0.0,larger(a,b)))*0.5
free=lambda a,b: (a+b)/2/2
def source(d): return open(f'{D}/{d}/src/main.rt',encoding='utf-8').read()
def table(text,name):
    found=re.findall(rf'^pub fn {name}\(\) -> \[f64; (\d+)\](?:\s*ensures \{{[^}}]*\}})?\s*\{{\s*\[(.*?)\]\s*\}}',text,re.S|re.M)
    if len(found)!=1: stop(f'no table {name}')
    xs=[float(x) for x in found[0][1].split(',') if x.strip()]
    if len(xs)!=int(found[0][0]): stop(f'length of {name}')
    return xs
def snap(case,k):
    return [float(r['u']) for r in csv.DictReader(open(f'{REF}/{case}/snapshots/solution_{k:06d}.csv'))]
# ---- Burgers with Rusanov on a ring
def face(l,r):
    a,b=abs(l),abs(r); w=b if a<b else a
    return 0.5*(l*l*0.5+r*r*0.5)-(w*0.5)*(r-l),w
def faces(u,limit,w=None):
    n=len(u); s=[]
    for i in range(n):
        back,fwd=(1.0,1.0) if w is None else (2.0*w[i]/(w[i-1]+w[i]),2.0*w[i]/(w[i]+w[(i+1)%n]))
        s.append(limit(back*(u[i]-u[i-1]),fwd*(u[(i+1)%n]-u[i])))
    f=[face(u[i-1]+s[i-1],u[i]-s[i]) for i in range(n)]
    return [q for q,_ in f]+[f[0][0]],max(a for _,a in f)
mix=lambda a,u,b,e:[a*x+b*y for x,y in zip(u,e)]
def rk3(u,E): return mix(1/3,u,2/3,E(mix(0.75,u,0.25,E(E(u)))))
def spaced(u,dt,dx,limit):
    f,_=faces(u,limit); return [u[i]+dt*(-(f[i+1]-f[i])/dx) for i in range(len(u))]
text=source('whole_burgers'); calls=re.findall(r'case_ok::<(\d+), (\d+), (\w+)>\(\s*\w+ \{\}, ([\d.]+), ([\d.]+), ([\d.]+), (\d+), ([\d.]+), &(\w+)\(\), &(\w+)\(\),?\s*\)',text)
want=[('burgers-sine-minmod','Minmod',13,None),('burgers-sine-unlimited','Unlimited',None,0.0382),
  ('burgers-sine-unlimited-fixed','Unlimited',200,None),('burgers-sine-unlimited-time','Unlimited',None,0.08)]
if len(calls)!=4: stop('expected 4 cases in whole_burgers')
for (n,m,limit,dx,dt,end,steps,time,first,last),(case,name,count,final) in zip(calls,want):
    n,steps,dx,dt,end,time=int(n),int(steps),float(dx),float(dt),float(end),float(time); u=table(text,first); u0=u
    # The constant step of the case file: CFL number 0.12, cells of [0, 1], the largest speed of the faces of the start
    step=0.12*(1.0/n)/faces(u,minmod if limit=='Minmod' else free)[1]; planned=(count,step) if count else (math.ceil(final/step),final/math.ceil(final/step))
    if (limit,dx,steps,dt)!=(name,1.0/n,*planned): stop(f'{case}: other data in main, expected {planned}')
    t=0.0; k=0
    while t<end:
        u=rk3(u,lambda v:spaced(v,dt,dx,minmod if limit=='Minmod' else free)); t+=dt; k+=1
        if REF and other(u,snap(case,k)): stop(f'{case}: step {k} is not that of fv1d')
    if k!=steps or bits(t)!=bits(time) or other(u,table(text,last)): stop(f'{case}: other end')
    if u==u0: stop(f'{case}: nothing moved')
    print(case,'cells',n,'steps',k,'t',t,'dt',dt)
# ---- The square wave on cells of different widths
text=source('whole_square'); w,u,last=(table(text,x) for x in ('widths','initial','last')); n=len(w)
x=[i/n-0.05*math.sin(2*math.pi*(i/n))/(2*math.pi) for i in range(n+1)]
if other(w,[x[i+1]-x[i] for i in range(n)]): stop('widths are not those of the map of the case file')
if text.count('cfl: 0.3, end: 0.1 }')!=1 or text.count('done.steps != 42')!=1: stop('other data in whole_square')
t=0.0; k=0
while t<0.1:
    f,a=faces(u,free,w); left=0.1-t; by=0.3*min(w)/a; dt=by if by<left else left
    t=0.1 if dt==left else min(t+dt,0.1); u=[u[i]-dt/w[i]*(f[i+1]-f[i]) for i in range(n)]; k+=1
    if REF and other(u,snap('burgers-square-wave',k)): stop(f'square wave: step {k} is not that of fv1d')
if k!=42 or other(u,last): stop('square wave: other end')
print('burgers-square-wave cells',n,'steps',k,'t',t,'smallest and largest value',min(u),max(u))
# ---- The shock tube
G=1.4
def prim(q):
    r,m,e=q; p=(G-1.0)*(e-m*m/(2.0*r)); return m/r,p,math.sqrt(G*p/r)
def hll(l,r):
    (ul,pl,cl),(ur,pr,cr)=prim(l),prim(r)
    a=[l[1],l[1]*ul+pl,(l[2]+pl)*ul]; b=[r[1],r[1]*ur+pr,(r[2]+pr)*ur]
    sl=smaller(0.0,smaller(ul-cl,ur-cr)); sr=larger(0.0,larger(ul+cl,ur+cr))
    return [(sr*a[k]-sl*b[k]+sl*sr*(r[k]-l[k]))/(sr-sl) if sl<sr else a[k] for k in range(3)],larger(-sl,sr)
def sides(a,b,c):
    h=[minmod(y-x,z-y) for x,y,z in zip(a,b,c)]
    return [y-d for y,d in zip(b,h)],[y+d for y,d in zip(b,h)]
def tube(u):
    n=len(u); T=[sides(u[max(i-1,0)],u[i],u[min(i+1,n-1)]) for i in range(n)]
    f=[hll(l,r) for l,r in zip([u[0]]+[p for _,p in T],[m for m,_ in T]+[u[-1]])]
    return [q for q,_ in f],max(a for _,a in f)
def euler(u,k,f): return [[u[i][c]-k*(f[i+1][c]-f[i][c]) for c in range(3)] for i in range(len(u))]
text=source('whole_gas'); u=[[1.0,0.0,2.5]]*25+[[0.125,0.0,0.25]]*25; t=0.0; k=0
if text.count('dx: 0.02, cfl: 0.2, end: 0.1 }')!=1: stop('other data in whole_gas')
while t<0.1:
    f,a=tube(u); left=0.1-t; by=0.2*0.02/a; dt=by if by<left else left; lam=dt/0.02; t=0.1 if dt==left else min(t+dt,0.1)
    v=euler(u,lam,f); e=euler(v,lam,tube(v)[0]); u=[[0.5*a+0.5*b for a,b in zip(p,q)] for p,q in zip(u,e)]; k+=1
h=1
for q in u:
    for z in q: h=rot(h)^bits(z)
h=rot(rot(h)^bits(t))^k
if text.count(f'number(&end.u) != {h}')!=1 or text.count(f'done.steps != {k}')!=1: stop(f'shock tube: {h}, steps {k}')
print('shock tube cells 50 steps',k,'t',t,'number',h)
print('WHOLE_PROGRAMS_REFERENCE=PASS'+(' (every step of the five cases as fv1d)' if REF else ''))
