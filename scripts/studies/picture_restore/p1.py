from gpu import *
W,H=330,210;Y,X=np.mgrid[0:H,0:W].astype(np.float32)
def pic(t):x=X+4*t;return .5+.2*np.sin(.21*x+.05*Y)*np.cos(.17*Y)+.12*np.sin(.043*x*1.7+.11*Y)
def noise(t):
    n=(X.astype(np.uint32)*1973+Y.astype(np.uint32)*9277+t*26699)|1;n=((n<<13)&0xffffffff)^n;n=(n*(n*n*15731+789221)+1376312589)&0x7fffffff
    return (n/1073741824.0-1).astype(np.float32)*6/255
P=Pipe(W,H)
for t in range(8):
    T=pic(t);d=np.repeat((T+noise(t))[...,None],3,2).astype(np.float32);o=enc(P(dec(d),stable=1))
    e=lambda a:np.sqrt(np.mean((a[20:-20,20:-20]-T[20:-20,20:-20])**2))*255;print(t,e(d[...,0]),e(o[...,0]))
v=P.m[1].get();print(np.median(v[...,0]))
