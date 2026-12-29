from gpu import *;from lib import *
rng=np.random.default_rng(3)
big=np.clip(load(10)[600:1500,900:2300],0,255).astype(np.float32)/255
for speed in(0,.5,2,12):
    for st in(0,1):
        P=Pipe(1280,720);e=[];last=None;fl=[]
        for k in range(12):
            M=np.float32([[1,0,-(10+k*speed)],[0,1,-20]]);t=cv2.warpAffine(big,M,(1280,720),flags=cv2.INTER_CUBIC)
            n=np.clip(t+rng.normal(0,1.5/255,t.shape[:2])[...,None],0,1).astype(np.float32);n=np.round(n*255)/255
            o=enc(P(dec(n),stable=st) if st else P(dec(n)));e.append(psnr(o,t))
            if speed==0 and last is not None:fl.append(np.abs(o-last).mean()*255)
            last=o
        print('px/frame',speed,'stable',st,'PSNR %.2f'%np.mean(e[4:]),'flicker %.3f'%(np.mean(fl[4:]) if fl else 0))
