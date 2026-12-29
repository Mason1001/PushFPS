from lib import *
from numpy.lib.stride_tricks import sliding_window_view as sw
R=2
def feats(y):
    p=np.pad(y,R,mode='edge');W=sw(p,(5,5))  # h,w,5,5
    gx=(W[...,1:4,2:5]-W[...,1:4,0:3])/2;gy=(W[...,2:5,1:4]-W[...,0:3,1:4])/2
    a=(gx*gx).sum((-1,-2));b=(gx*gy).sum((-1,-2));c=(gy*gy).sum((-1,-2))
    d=np.sqrt((a-c)**2+4*b*b);l1=(a+c+d)/2;l2=(a+c-d)/2
    ang=np.mod(0.5*np.arctan2(2*b,a-c),np.pi)
    A=np.minimum((ang/np.pi*8+.5).astype(int)%8,7)
    s=np.sqrt(np.maximum(l1,0)/9);S=(s>.008).astype(int)+(s>.03)
    coh=(np.sqrt(np.maximum(l1,0))-np.sqrt(np.maximum(l2,0)))/(np.sqrt(np.maximum(l1,0))+np.sqrt(np.maximum(l2,0))+1e-6)
    K=(coh>.5).astype(int)
    return W,(S*2+K)*8+A
if __name__=='__main__':
    tr=[2,3,4,6,7,10,12];va=[5,8,11,13]
    N=48;Q=np.zeros((N,25,25));V=np.zeros((N,25))
    rng=np.random.default_rng(0)
    for i in tr:
        g=gt(i);t=ycc(g)[...,0]
        for f in(.62,.7,.8):
            y=degrade(g,f)[...,0];W,k=feats(y);idx=rng.choice(y.size,250000,False)
            X=W.reshape(-1,25)[idx];T=t.ravel()[idx];kk=k.ravel()[idx];m=X[:,12:13];X=X-m;T=T-m[:,0]
            for c in range(N):
                z=kk==c
                if z.any():Q[c]+=X[z].T@X[z];V[c]+=X[z].T@T[z]
    F=np.zeros((N,25))
    for c in range(N):
        F[c]=np.linalg.solve(Q[c]+np.eye(25)*(1e-4*np.trace(Q[c])/25+1e-6),V[c])
    np.save('F.npy',F)
    for i in va:
        g=gt(i);t=ycc(g)[...,0]
        for f in(.62,.7,.8,.9):
            y=degrade(g,f)[...,0];W,k=feats(y);X=W.reshape(-1,25);o=y+np.einsum('ij,ij->i',X-X[:,12:13],F[k.ravel()]).reshape(y.shape)
            us=y+0.8*(y-cv2.GaussianBlur(y,(0,0),.8))
            cl=np.clip
            mn=W[...,1:4,1:4].min((-1,-2));mx=W[...,1:4,1:4].max((-1,-2));r=(mx-mn)
            oc=np.clip(o,mn-.25*r,mx+.25*r)
            print(i,f,'in %.2f/%.4f usm %.2f/%.4f fit %.2f/%.4f clamp %.2f/%.4f'%(psnr(y,t),ssim(y,t),psnr(us,t),ssim(us,t),psnr(o,t),ssim(o,t),psnr(oc,t),ssim(oc,t)),'texture fft',*[round(float(np.abs(cv2.Laplacian(v,cv2.CV_32F)).mean()*255),2) for v in(t,y,oc.astype(np.float32))])
