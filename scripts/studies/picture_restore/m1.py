from gpu import *;from lib import *;import sys
W,H=1280,720
def warp(a,t,z,px,py,w,h):
    # view of the 4K picture at time t, w x h samples
    s=(1-z)**t*0.62;ih,iw=a.shape[:2];x=(np.arange(w)+.5)/w-.5;y=(np.arange(h)+.5)/h-.5
    X,Y=np.meshgrid((.5+x*s)*iw+px*t*iw/W,(.5+y*s*(H/W)*iw/ih)*ih+py*t*iw/W);return X.astype(np.float32),Y.astype(np.float32)
def frame(a,t,m,f):
    # truth: 3x3 supersampled; console: aliased low-res + jittered accumulate? point sampled, cubic upscale
    X,Y=warp(a,t,*m,W*3,H*3);g=cv2.resize(cv2.remap(a,X,Y,cv2.INTER_LINEAR),(W,H),interpolation=cv2.INTER_AREA)
    X,Y=warp(a,t,*m,int(W*f*1.6),int(H*f*1.6));l=cv2.resize(cv2.remap(a,X,Y,cv2.INTER_LINEAR),(int(W*f),int(H*f)),interpolation=cv2.INTER_LINEAR)
    u=np.clip(cv2.resize(l,(W,H),interpolation=cv2.INTER_CUBIC),0,1);c=ycc(u)
    q=lambda v:np.round(v*255)/255;ch=cv2.resize(q(cv2.resize(c[...,1:],(W//2,H//2),interpolation=cv2.INTER_AREA)),(W,H))
    r=np.random.default_rng(t);y=q(np.clip(c[...,0]+r.normal(0,.6/255,(H,W)),0,1))
    return g,np.clip(rgb(np.dstack([y,ch]).astype(np.float32)),0,1)
if __name__=='__main__':
    base=dict(deblur=1,chroma=1,clean=1)
    V=dict(off={},old=dict(base,stable=0),stable=dict(base,stable=1),rip=dict(base,ripple=1),both=dict(base,stable=1,ripple=1))
    for i in(0,2,4,7,9,12):
        a=load(i).astype(np.float32)/255
        for name,m in(('drive',(.004,.0,.3)),('pan',(0,3.3,.4)),('fast',(0,23.7,1.1))):
            fr=[frame(a,t,m,.667) for t in range(9)];out=[]
            for n,k in V.items():
                P=Pipe(W,H);E=[];ps=[];ss=[]
                for t,(g,d) in enumerate(fr):
                    o=ycc(enc(P(dec(d),**k)))[...,0] if k else ycc(d)[...,0]
                    T=ycc(g)[...,0]
                    if t>=5:E.append(o-T);ps.append(psnr(o,T));ss.append(ssim(o,T))
                out.append('%s %.2f/%.4f fl %.2f'%(n,np.mean(ps),np.mean(ss),np.mean([np.abs(x-y).mean() for x,y in zip(E,E[1:])])*255))
            print(i,name,' | '.join(out),flush=True)
