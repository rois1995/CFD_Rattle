# The three cases of blocks1d/positive, computed in Python f64. No code is shared with Rattle.
# From the repository root: python3 -I blocks1d/checks/P1-6.py
import math,re
def prim(g,q):
    r,m,e=q; v=m/r; p=(g-1.0)*(e-0.5*m*v); return v,p,math.sqrt(g*p/r)
def step(g,u,t,end,cfl,dx):
    n=len(u); S=[prim(g,q) for q in u]; w=[abs(v)+c for v,p,c in S]
    G=[[q[1],q[1]*v+p,(q[2]+p)*v] for q,(v,p,c) in zip(u,S)]
    a=[max(w[i],w[(i+1)%n]) for i in range(n)]
    F=[[0.5*(G[i][c]+G[(i+1)%n][c])-0.5*a[i]*(u[(i+1)%n][c]-u[i][c]) for c in range(3)] for i in range(n)]
    left=end-t; by=cfl*dx/max(a); dt=min(by,left); k=dt/dx
    return [[u[i][c]-k*(F[i][c]-F[i-1][c]) for c in range(3)] for i in range(n)],(end if dt==left else min(t+dt,end)),k
inner=lambda q:q[0]*q[2]-0.5*q[1]*q[1]
need=lambda most:0.25*most+2.0**-17
def run(g,u,end,cfl,dx,most):
    t=0.0;s=0;top=0.0;low=min(map(inner,u))
    while t<end:
        assert min(map(inner,u))>=need(most)
        u,t,k=step(g,u,t,end,cfl,dx); s+=1; top=max(top,k); low=min(low,min(map(inner,u))); assert k<=most
    assert low>=need(most)
    return s,top,low
main=open('blocks1d/positive/src/main.rt',encoding='utf-8').read()
def said(text):
    if main.count(text)!=1: raise SystemExit(f'ERROR: not once in main.rt: {text}')
s,top,low=run(1.4,[[1.0,0.0,2.5]]*25+[[0.125,0.0,0.25]]*25,0.25,0.1,0.02,0.1)
print('jump: steps',s,'largest k',top,'least r E - m^2/2',low); said(f'b.steps == {s} && b.t == 0.25')
said('CflRule { dx: 0.02, cfl: 0.1, end: 0.25 }, 0.1, &u0, 400')
u=[[0.25,-0.25,0.375]]*25+[[0.5,0.5,0.375]]*25; said('0.24, 0.0, &u0'); said('CflRule { dx: 0.02, cfl: 0.4, end: 0.25 }')
v,_,k=step(1.4,u,0.0,0.25,0.4,0.02); a,b=min(map(inner,u)),min(map(inner,v))
print('apart: k',k,'least r E - m^2/2: before',a,'after',b,'the test asks for',need(0.24))
if not (k<=0.24 and a>=need(0.24)>b>0.0 and min(q[0] for q in v)>0.0): raise SystemExit('ERROR: apart')
print('POSITIVE_REFERENCE=PASS')
