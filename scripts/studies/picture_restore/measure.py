from gpu import *;from lib import *
for i in(5,8,11,13):
    g=gt(i);t=ycc(g);P=Pipe(g.shape[1],g.shape[0])
    for f in(.7,.9):
        d=np.clip(rgb(degrade(g,f)),0,1);r=lambda **k:ycc(enc(P(dec(d),**k)))
        q=lambda o:'Y %.2f C %.2f'%(psnr(o[...,0],t[...,0]),10*np.log10(1/np.mean((o[...,1:]-t[...,1:])**2)))
        print(i,f,'in',q(ycc(d)),'| none',q(r()),'| deblur',q(r(deblur=1)),'| +chroma',q(r(deblur=1,chroma=1)),'| +clean',q(r(deblur=1,chroma=1,clean=1)),flush=True)
