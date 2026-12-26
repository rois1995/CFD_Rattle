# The two expected numbers of the 14 programs of blocks1d/face_lanes (V1-1), computed in Python f64. No code is shared with Rattle.
# From the repository root: python3 -I blocks1d/checks/V1-1.py
import glob, math, re, struct
M=2**64-1
bits=lambda x: struct.unpack('<Q',struct.pack('<d',x))[0]
of=lambda b: struct.unpack('<d',struct.pack('<Q',b))[0]
def mixed(k):
    a=(k^(k>>30))*13787848793156543929&M; b=(a^(a>>27))*10723151780598845931&M
    return b^(b>>31)
unit=lambda k: of(4607182418800017408|(mixed(k)>>12))
def signed(k):
    x=mixed(k); return of(4607182418800017408|(x>>12)|((x&1)<<63))
large=lambda k: of(4616189618054758400|(mixed(k)>>12))
rotl=lambda h: ((h<<5)|(h>>59))&M
def burgers(u): return [u[0]*u[0]*0.5], abs(u[0])
G=1.4
def gas(u):
    r,m,e=u; p=(G-1.0)*(e-m*m/(2.0*r)); v=m/r; c=math.sqrt(G*p/r)
    return [m,m*v+p,(e+p)*v], abs(v)+c
def faces(cell,u):
    n=len(u); g=[cell(x) for x in u]; out=[None]*(n+1); wave=0.0
    for i in range(n):
        j=(i+1)%n; a=g[i][1]; b=g[j][1]; w=b if a<b else a
        out[i+1]=[0.5*(x+y)-(w*0.5)*(r-l) for x,y,l,r in zip(g[i][0],g[j][0],u[i],u[j])]
        if wave<w: wave=w
    out[0]=out[n]; return out,wave
def work(cell,u,rounds):
    n=len(u)-1; both=[faces(cell,u[:n]),faces(cell,u[1:])]; h=1; out=None
    for t in range(rounds):
        out,wave=both[h&1]; h=rotl(h)^bits(wave); h=rotl(h)^bits(out[t%n][0])
    for row in out:
        for x in row: h=rotl(h)^bits(x)
    return h
n=4096
want={'burgers':work(burgers,[[signed(i)] for i in range(n+1)],100000),
  'gas':work(gas,[[unit(3*i),signed(3*i+1),large(3*i+2)] for i in range(n+1)],12000)}
files=sorted(glob.glob('blocks1d/face_lanes/*/main.rt'))
if len(files)!=14: raise SystemExit(f'ERROR: {len(files)} programs')
for f in files:
    name=f.split('/')[2]; found=re.findall(r'== (\d+) \{ 0 \} else',' '.join(open(f,encoding='utf-8').read().split()))
    if found!=[str(want[name.split('_')[0]])]: raise SystemExit(f'ERROR: {f} has {found}')
print(want); print('FACE_LANES_NUMBERS=PASS (14 programs)')
