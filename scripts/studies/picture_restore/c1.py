from gpu import *;from lib import *
a=cv2.cvtColor(cv2.imdecode(np.fromfile('/mnt/user-data/uploads/Screenshots/لقطة شاشة 2026-12-29 231924.png',np.uint8),1),cv2.COLOR_BGR2RGB)
a=cv2.resize(a,(1280,720),interpolation=cv2.INTER_AREA).astype(np.float32)/255
P=Pipe(1280,720);o=[a]
for k in(dict(warmth=.4),dict(warmth=1),dict(temperature=-.4),dict(warmth=.4,temperature=-.3),dict(temperature=1)):o.append(enc(P(dec(a),deblur=0.001,**k)))
o=[np.clip(x,0,1) for x in o];im=np.vstack([np.hstack(o[:2]),np.hstack(o[2:4]),np.hstack(o[4:])])
cv2.imwrite('c1.jpg',cv2.cvtColor((im*255).astype(np.uint8),cv2.COLOR_RGB2BGR))
# hue sweep: smooth and never grey
import colorsys
h=np.linspace(0,1,1280,endpoint=False);b=np.array([colorsys.hsv_to_rgb(x,.6,.8) for x in h],np.float32);b=np.repeat(b[None],720,0)
sat=lambda x:(x.max(-1)-x.min(-1))/x.max(-1)
r=np.clip(enc(P(dec(b),warmth=1)),0,1)[300];print('min sat at heat 1',sat(r).min())
for n in K2[1:7]:
    q=np.clip(enc(P(dec(b),**{n:-1})),0,1)[300];s=sat(q);print(n,'lowest at hue',round(h[s.argmin()]*360),round(float(s.min()),2),'max step',round(float(abs(np.diff(s)).max()),3))
