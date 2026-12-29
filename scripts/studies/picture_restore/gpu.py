from vk import *
D='/home/claude/pic/'
K='deblur chroma far clean stable light smart autoWhite oled warmth contrast colour scb scr lcb lcr'.split()
K2='ripple pinks reds oranges yellows greens blues temperature'.split()
mot=Pass(D+'PushPictureMotion.spv',3,1)
low,cle,mai=Pass(D+'PushPictureLow.spv',1,2),Pass(D+'PushPictureClean.spv',4,1),Pass(D+'PushPicture.spv',4,1)
class Pipe:
    def __init__(s,w,h):
        s.w,s.h=w,h;s.lw,s.lh=(w+15)//16,(h+15)//16
        s.src=Tex(w,h);s.half=Tex((w+1)//2,(h+1)//2);s.hold=Tex((w+1)//2,(h+1)//2);s.m=[Tex(s.lw,s.lh),Tex(s.lw,s.lh)];s.a=Tex(s.lw,s.lh);s.b=Tex(s.lw,s.lh);s.st=Tex(8,1,1);s.A=[Tex(w,h),Tex(w,h)];s.out=Tex(w,h);s.n=0
    def __call__(s,lin,**k):
        v=[float(k.get(x,0)) for x in K]
        cb=lambda st:struct.pack('<6I16f1f8f1f',s.w,s.h,s.lw,s.lh,st,int(s.n>0),*v,float(k.get('follow',0)),*[float(k.get(x,0)) for x in K2],0)
        s.src.put(np.dstack([lin,np.ones(lin.shape[:2])]))
        g=lambda a,b:((a+7)//8,(b+7)//8);L=g(s.lw,s.lh)
        low(cb(0),[s.src],[s.half,s.st],*g(s.half.w,s.half.h));low(cb(7),[s.half],[s.a,s.st],1,1)
        low(cb(1),[s.half],[s.a,s.st],*L);low(cb(2),[s.a],[s.b,s.st],*L);low(cb(3),[s.b],[s.a,s.st],*L);low(cb(4),[s.a],[s.b,s.st],*L);low(cb(5),[s.b],[s.a,s.st],*L);low(cb(6),[s.a],[s.b,s.st],*L)
        cur,old=s.A[s.n%2],s.A[1-s.n%2];m=s.m[s.n%2];mot(cb(0),[s.half,s.hold,s.m[1-s.n%2]],[m],*L)
        cle(cb(0),[s.src,s.half,old,m],[cur],*g(s.w,s.h));mai(cb(0),[cur,s.half,s.b,s.st],[s.out],*g(s.w,s.h));s.n+=1;s.hold,s.half=s.half,s.hold
        return s.out.get()[...,:3]
dec=lambda c:np.where(c<=.04045,c/12.92,((c+.055)/1.055)**2.4).astype(np.float32)
enc=lambda c:np.where(c<=.0031308,c*12.92,1.055*np.clip(c,0,1)**(1/2.4)-.055).astype(np.float32)
dr,db,da=Pass(D+'ColorDetailReduce.spv',1,1),Pass(D+'ColorDetailBlur.spv',1,1),Pass(D+'ColorDetailApply.spv',2,1)
def detail(lin,texture=0,clarity=0,sharpen=0,dehaze=0,_c={}):
    h,w=lin.shape[:2];bl=max(4,min(32,h//135));lw,lh=(w+bl-1)//bl,(h+bl-1)//bl
    if (w,h) not in _c:_c[w,h]=[Tex(w,h),Tex(lw,lh),Tex(lw,lh),Tex(w,h)]
    s,a,b,o=_c[w,h];s.put(np.dstack([lin,np.ones((h,w))]));P=struct.pack
    dr(P('<5I3f',w,h,lw,lh,bl,1,0,0),[s],[a],(lw+7)//8,(lh+7)//8)
    db(P('<4I4f',lw,lh,1,0,0,0,0,0),[a],[b],(lw+7)//8,(lh+7)//8);db(P('<4I4f',lw,lh,0,1,0,0,0,0),[b],[a],(lw+7)//8,(lh+7)//8)
    da(P('<4I8f',w,h,lw,lh,bl,1,texture,clarity,dehaze,max(1,(h+540)//1080)*2,sharpen,0),[s,a],[o],(w+15)//16,(h+15)//16)
    return o.get()[...,:3]
