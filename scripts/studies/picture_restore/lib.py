import numpy as np,cv2,glob
fs=sorted(glob.glob('/mnt/user-data/uploads/Veyra/*.png')+glob.glob('/mnt/user-data/uploads/Screenshots/*.png'))
def load(i):return cv2.cvtColor(cv2.imread(fs[i]) if 0 else cv2.imdecode(np.fromfile(fs[i],np.uint8),1),cv2.COLOR_BGR2RGB)
def gt(i):
    a=load(i);h,w=a.shape[:2];w-=w%4;h-=h%4
    return cv2.resize(a[:h,:w],(w//2,h//2),interpolation=cv2.INTER_AREA).astype(np.float32)/255
def ycc(a):
    y=a@np.array([.2126,.7152,.0722],np.float32);return np.dstack([y,(a[...,2]-y)/1.8556,(a[...,0]-y)/1.5748]).astype(np.float32)
def rgb(c):
    y,b,r=c[...,0],c[...,1],c[...,2];return np.dstack([y+1.5748*r,y-.1873*b-.4681*r,y+1.8556*b])
def degrade(a,f,noise=0.6,rng=np.random.default_rng(1)):
    h,w=a.shape[:2];s=cv2.resize(a,(int(w*f),int(h*f)),interpolation=cv2.INTER_AREA)
    u=np.clip(cv2.resize(s,(w,h),interpolation=cv2.INTER_CUBIC),0,1)
    c=ycc(u);y=c[...,0]+rng.normal(0,noise/255,(h,w)).astype(np.float32)
    ch=cv2.resize(c[...,1:],(w//2,h//2),interpolation=cv2.INTER_AREA)
    q=lambda v:np.round(v*255)/255
    y=q(np.clip(y,0,1));ch=q(ch)
    cu=cv2.resize(ch,(w,h),interpolation=cv2.INTER_LINEAR)
    return np.dstack([y,cu]).astype(np.float32)
psnr=lambda a,b:10*np.log10(1/np.mean((np.clip(a,0,1)-b)**2))
def ssim(a,b):
    g=lambda v:cv2.GaussianBlur(v,(0,0),1.5);ma,mb=g(a),g(b);va=g(a*a)-ma*ma;vb=g(b*b)-mb*mb;c=g(a*b)-ma*mb
    return float(np.mean((2*ma*mb+1e-4)*(2*c+9e-4)/((ma**2+mb**2+1e-4)*(va+vb+9e-4))))
