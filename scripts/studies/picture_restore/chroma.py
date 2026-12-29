from lib import *
box=lambda v,k:cv2.blur(v,(k,k))
def lin(c,k,eps):
    y=c[...,0];yl=cv2.resize(cv2.resize(y,(y.shape[1]//2,y.shape[0]//2),interpolation=cv2.INTER_AREA),(y.shape[1],y.shape[0]),interpolation=cv2.INTER_LINEAR)
    o=c.copy();my=box(yl,k);v=box(yl*yl,k)-my*my
    for j in(1,2):
        x=c[...,j];cv=box(yl*x,k)-my*box(x,k);vx=box(x*x,k)-box(x,k)**2
        r2=np.clip(cv*cv/(v*vx+1e-9),0,1)
        o[...,j]=x+cv/(v+eps)*(y-yl)*r2
    return o
def jb(c,sr):
    y=c[...,0];H,W=y.shape;yl=cv2.resize(y,(W//2,H//2),interpolation=cv2.INTER_AREA);ch=cv2.resize(c[...,1:],(W//2,H//2),interpolation=cv2.INTER_AREA)
    Yy,Xx=np.mgrid[:H,:W];n=np.zeros((H,W,2),np.float32);d=np.zeros((H,W),np.float32)
    px=(Xx-.5)/2;py=(Yy-.5)/2;bx=np.floor(px).astype(int);by=np.floor(py).astype(int)
    for j in range(-1,3):
        for i in range(-1,3):
            u=np.clip(bx+i,0,W//2-1);v=np.clip(by+j,0,H//2-1);w=np.exp(-((bx+i-px)**2+(by+j-py)**2)/1.0-(yl[v,u]-y)**2/(2*sr*sr))+1e-6
            n+=w[...,None]*ch[v,u];d+=w
    o=c.copy();o[...,1:]=n/d[...,None];return o
for i in(2,3,5,7,8,10,13):
    g=gt(i);t=ycc(g);d=degrade(g,.8);p=lambda o:'%.2f'%psnr(o[...,1:]*1,t[...,1:]) if 0 else '%.2f'%(10*np.log10(1/np.mean((o[...,1:]-t[...,1:])**2)))
    print(i,p(d),'lin',[p(lin(d,k,e)) for k in(5,7) for e in(1e-4,4e-4)],'jb',[p(jb(d,s)) for s in(.05,.1)])
