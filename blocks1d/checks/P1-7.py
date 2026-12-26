# The Burgers case of blocks1d/bounds_run, computed in Python f64: its expected number, and how far its total really moves.
# No code is shared with Rattle. From the repository root: python3 -I blocks1d/checks/P1-7.py
import re,struct
from fractions import Fraction
bits=lambda x: struct.unpack('<Q',struct.pack('<d',x))[0]
rot=lambda h:((h<<5)|(h>>59))&(2**64-1)
def face(l,r):
    a,b=abs(l),abs(r); w=b if a<b else a
    return 0.5*(l*l*0.5+r*r*0.5)-(w*0.5)*(r-l)
n=80; u=[1.5 if i<40 else -0.5 for i in range(n)]; t=0.0; s=0; start=sum(map(Fraction,u)); worst=Fraction(0)
while t<0.25:
    F=[face(u[i],u[(i+1)%n]) for i in range(n)]
    u=[u[i]-0.25*(F[i]-F[i-1]) for i in range(n)]; t+=0.00390625; s+=1
    worst=max(worst,abs(sum(map(Fraction,u))-start)/(s*n))
h=1
for x in u: h=rot(h)^bits(x)
h=rot(rot(h)^bits(t))^s
main=open('blocks1d/bounds_run/src/main.rt',encoding='utf-8').read()
found=re.findall(r'b\.steps == (\d+) && hash_of\(&b\) == (\d+)\b',main)
print('steps',s,'number',h,'largest move of the total for each step and cell, times 2^53:',float(worst*2**53),'proved: 4730')
if found!=[(str(s),str(h))]: raise SystemExit(f'ERROR: main has {found}')
if worst*2**53>4730: raise SystemExit('ERROR: the bound does not hold')
print('BOUNDS_REFERENCE=PASS')
