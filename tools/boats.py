"""Rebuild the two low-poly ships. Local -Z is forward. Units are metres."""
import json
from math import cos, sin, tau, sqrt
from pathlib import Path
from struct import pack

OUT = Path(__file__).resolve().parents[1] / 'assets/models/village'
WOOD, OAK, DARK, BRASS = '643a29', 'b57543', '35252a', 'edb456'
CANVAS, SNOW, NAVY, RED, GLASS = 'ffedc2', 'fff9e8', '193746', 'ac372e', '32717a'
TEAL, LEAF, GOLD, CORAL = '008c85', '005f58', 'ffc526', 'f54c35'
vertices = []

def sub(a,b):
    return tuple(x-y for x,y in zip(a,b))

def cross(a,b):
    x,y,z=a
    u,v,w=b
    return y*w-z*v,z*u-x*w,x*v-y*u

def unit(a):
    length=sqrt(sum(x*x for x in a))
    return tuple(x/length for x in a)

def face(color,*pts):
    rgb=[(c/255)**2.2 for c in bytes.fromhex(color)]
    a=pts[0]
    for b,c in zip(pts[1:],pts[2:]):
        normal=unit(cross(sub(b,a),sub(c,a)))
        vertices.extend((*p,*normal,*rgb) for p in (a,b,c))

def join(color,a,b):
    for i in range(len(a)):
        face(color,a[i-1],a[i],b[i],b[i-1])

def box(color,x,y,z,w,h,l):
    def ring(d):
        return [(x+i*w/2,y+d*h/2,z+j*l/2) for i,j in [(-1,-1),(-1,1),(1,1),(1,-1)]]
    a,b=ring(-1),ring(1)
    join(color,a,b)
    face(color,*a[::-1])
    face(color,*b)

def rod(color,a,b,r=.028,n=5):
    axis=unit(sub(b,a))
    u=unit(cross(axis,(1,0,0) if abs(axis[0])<.9 else (0,1,0)))
    v=cross(axis,u)
    def ring(p):
        return [tuple(x+r*(i*cos(tau*k/n)+j*sin(tau*k/n)) for x,i,j in zip(p,u,v)) for k in range(n)]
    s,t=ring(a),ring(b)
    join(color,s,t)
    face(color,*t)
    face(color,*s[::-1])

def hull(sail):
    length,width=(10,2.55) if sail else (12,2.8)
    stations=[(-1,.012),(-.91,.38),(-.72,.78),(-.45,.98),(.32,1),(.69,.91),(.91,.68),(1,.43)]
    def rim(y,k):
        return [(sign*w*width*k,y+.5*z**4,z*length) for sign in [-1,1] for z,w in (stations if sign<0 else stations[::-1])]
    last=rim(-1,.55)
    if sail:
        bands=[(.15,.91,CORAL),(.74,.96,WOOD),(.83,.97,GOLD),(1.37,1,TEAL),
               (1.49,1,GOLD),(1.61,1,LEAF),(1.68,1.01,OAK)]
    else:
        bands=[(.15,.91,RED),(.24,.93,BRASS),(1.28,1,NAVY),(1.38,1,BRASS),(1.61,1,SNOW),(1.68,1.01,OAK)]
    for y,k,c in bands:
        new=rim(y,k)
        join(c,last,new)
        last=new
    for i in range(1,len(stations)):
        face('cb9356',last[i-1],last[i],last[-1-i],last[-i])
    for a,b in zip(last,last[1:]+last[:1]):
        def up(p): return (p[0],p[1]+.63,p[2])
        rod(WOOD if sail else SNOW,up(a),up(b),.05)
        for f in (0,.5):
            p=tuple(x+(y-x)*f for x,y in zip(a,b))
            rod(BRASS,p,up(p),.04)
    for side in [-1,1]:
        for z in range(-5,5,2):
            rod(BRASS,(side*1.8,1,z),(side*width,1,z),.145,8)
    for z in [-7,7]:
        box(WOOD,0,1.98,z,2.4,.62,2.6)
        for i in range(-3,4): box((GOLD if abs(i)==3 else TEAL) if sail else OAK,i*.34,2.32,z,.31,.08,2.5)

def schooner():
    hull(True)
    rod(OAK,(0,2,-8),(0,3,-12),.11)
    for z,h in [(-5,12),(.45,13.4),(6,12.6)]:
        rod(OAK,(0,1.6,z),(0,h,z),.135,8)
        for side in [-1,1]:
            for offset in [-1,1]:
                rod(DARK,(side*2,2,z+offset),(0,h-.8,z),.023)
        for y,t in [(3,3.25),(h-2,h-.65)]:
            rod(WOOD,(0,y,z),(1,t,z+4.25),.085)
        # Gold diamond on the teal mainsail, matching bands on the other two sails.
        main = z==.45
        def cloth(i,j):
            u,v=i/8,j/16
            return (u+.8*sin(u*3.14159)*(.7+.3*sin(v*3.14159)),3+.25*u+v*(h-5+1.1*u),z+.15+4*u)
        def paint(i,j):
            if j==0: return LEAF
            if j==1 or j==14: return GOLD
            if j==15: return TEAL
            if main: return TEAL if i%2 else '00847e'
            return CANVAS if i%2 else 'f6dfb1'
        for i in range(8):
            for j in range(16):
                a,b,c,d=cloth(i,j),cloth(i+1,j),cloth(i+1,j+1),cloth(i,j+1)
                color=paint(i,j)
                if main:
                    # Split across the diamond edge to follow the curved cloth.
                    if (i<4)==(j<8): a,b,c,d=d,a,b,c
                    # The first triangle faces the lower edge, the second the upper.
                    distance=abs(i+.5-4)+abs(j+.5-8)
                    lower,upper=(GOLD,GOLD) if distance<3 else (color,color)
                    if distance==3:
                        if j<8: upper=GOLD
                        else: lower=GOLD
                    face(lower,a,b,c)
                    face(upper,a,c,d)
                else:
                    face(color,a,b,c,d)
    rod(DARK,(0,3,-12),(0,12,-5))
    face(SNOW,(0,3.2,-11.5),(0,11.4,-5.2),(.5,3.6,-5.2))
    face(CORAL,(0,13.4,.45),(0,12.4,.45),(.4,13,3))

def coaster():
    hull(False)
    for y,z,w,l in [(2.66,0,4.15,12),(4.52,-.6,3.45,8),(6.1,-3,3,2.4)]:
        box(SNOW,0,y,z,w,1.86,l)
        box(NAVY,0,y+.95,z,w+.52,.16,l+.42)
        box(OAK,0,y+1.05,z,w+.38,.06,l+.35)
        for side in [-1,1]:
            for i in range(int(l)):
                box(GLASS,side*w/2,y+.23,z-l/2+i+.5,.06,.72,.57)
            for i in [-1,0,1]:
                box(GLASS,i*.88,y+.23,z+side*l/2,.7,.72,.06)
    for y,t,c,r in [(5,8.1,NAVY,.57),(8.1,8.68,RED,.58),(8.68,9,NAVY,.63)]:
        rod(c,(0,y,1),(0,t,1),r,12)
    for sign in [-1,1]:
        z=sign*8.65
        rod(OAK,(0,2,z),(0,8,z),.08)
        rod(DARK,(0,8,z),(0,2.8,sign*11.7))
        rod(DARK,(0,8,z),(0,6,sign*3))
        for i in range(-5,6):
            rod(SNOW,(sign*2.25,1.7,i),(sign*2.25,3.6,i),.047)
        for y in [2.65,4.25]:
            rod(BRASS,(sign*2.26,y,-5),(sign*2.26,y,5),.045)
    face(RED,(0,8,8.65),(0,7,8.65),(.4,7.5,11))

def export(name):
    data=b''.join(pack('<9f',*v) for v in vertices)
    axes=list(zip(*vertices))[:3]
    accessors=[dict(bufferView=0,byteOffset=i*12,componentType=5126,count=len(vertices),type='VEC3') for i in range(3)]
    accessors[0].update(min=list(map(min,axes)),max=list(map(max,axes)))
    doc=dict(asset=dict(version='2.0'),scene=0,scenes=[dict(nodes=[0])],nodes=[dict(mesh=0,name=name)],
             meshes=[dict(primitives=[dict(attributes=dict(POSITION=0,NORMAL=1,COLOR_0=2),material=0)])],
             materials=[dict(doubleSided=True,pbrMetallicRoughness=dict(metallicFactor=0,roughnessFactor=.8))],
             buffers=[dict(byteLength=len(data))],bufferViews=[dict(buffer=0,byteLength=len(data),byteStride=36)],accessors=accessors)
    js=json.dumps(doc).encode()
    js+=b' '*(-len(js)%4)
    (OUT/(name+'.glb')).write_bytes(pack('<4s4I',b'glTF',2,28+len(js)+len(data),len(js),0x4e4f534a)+js+pack('<II',len(data),0x004e4942)+data)

if __name__=='__main__':
    for build in (schooner,coaster):
        vertices.clear()
        build()
        export('boat_'+build.__name__)
