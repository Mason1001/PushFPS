from m1 import *
base=dict(deblur=1,chroma=1,clean=1)
V=dict(old=dict(base),new6=dict(base,stable=.6,ripple=.7),new1=dict(base,stable=1,ripple=1))
for i in(0,2,4,7,9,12):
    a=load(i).astype(np.float32)/255
    for name,m in(('drive',(.004,.0,.3)),('pan',(0,3.3,.4))):
        fr=[frame(a,t,m,.667) for t in range(8)];out=[]
        for n,k in V.items():
            P=Pipe(W,H);E=[];ps=[];ss=[]
            for t,(g,d) in enumerate(fr):
                o=ycc(enc(P(dec(d),**k)))[...,0];T=ycc(g)[...,0]
                if t>=4:E.append(o-T);ps.append(psnr(o,T));ss.append(ssim(o,T))
            out.append('%s %.2f/%.4f fl %.2f'%(n,np.mean(ps),np.mean(ss),np.mean([np.abs(x-y).mean() for x,y in zip(E,E[1:])])*255))
        print(i,name,' | '.join(out),flush=True)
