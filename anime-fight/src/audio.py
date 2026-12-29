# Synthesised score + sound effects, cut to the same shot list as shots.h.
import numpy as np,sys,wave
SR=44100;CUT=[0,3.8,6.3,9.0,14.2,15.4,17.4,19.2,22.2,24.3,25.6,26.5,29.6,32.8,35.4,36.6,38.4,41.8,46.6]
N=int(SR*CUT[-1]);L=np.zeros(N);R=np.zeros(N);rng=np.random.default_rng(7)
def tt(d):return np.arange(int(d*SR))/SR
def band(x,lo,hi):
    F=np.fft.rfft(x);f=np.fft.rfftfreq(len(x),1/SR);return np.fft.irfft(F*(1/(1+(lo/np.maximum(f,1))**6))*(1/(1+(f/hi)**6)),len(x))
def nz(d,lo,hi):
    x=band(rng.standard_normal(int(d*SR)),lo,hi);return x/(np.abs(x).max()+1e-9)
def put(x,t,g=1,p=0):
    a=int(t*SR);
    if a<0:x=x[-a:];a=0
    n=min(len(x),N-a)
    if n<=0:return
    L[a:a+n]+=x[:n]*g*(1-max(0,p));R[a:a+n]+=x[:n]*g*(1+min(0,p))
def env(n,a,r):e=np.ones(n);A=max(1,int(a*SR));Q=max(1,int(r*SR));e[:A]*=np.linspace(0,1,A);e[-Q:]*=np.linspace(1,0,Q)**1.5;return e
def boom(d=1.6,f0=130,f1=30,k=5):
    t=tt(d);f=f1+(f0-f1)*np.exp(-t*14);return np.tanh(2.2*np.sin(2*np.pi*np.cumsum(f)/SR)*np.exp(-t*k*.5)+.9*nz(d,40,1800)*np.exp(-t*k))
def crack(d=.25):t=tt(d);return nz(d,900,9000)*np.exp(-t*26)
def hit():return np.tanh(1.8*boom(.35,190,55,12)+.8*np.pad(crack(.12),(0,int(.35*SR)-int(.12*SR))))
def whoosh(d,up=True):
    t=tt(d);x=nz(d,300,1400)*(1-t/d if up else t/d)+nz(d,1500,6000)*(t/d if up else 1-t/d);return x*np.sin(np.pi*t/d)**2
def thunder(d=2.4):t=tt(d);x=nz(d,30,420)*np.exp(-t*1.5)*(1+.7*np.sin(t*37)*np.exp(-t*2));x[:int(.2*SR)]+=1.2*nz(.2,800,8000)*np.exp(-tt(.2)*18);return x/np.abs(x).max()
def saw(f,d,det=.006):
    t=tt(d);return sum(2*((f*m*t+q)%1)-1 for m,q in((1-det,.1),(1,.37),(1+det,.71)))/3
# wind bed
w=nz(CUT[-1],120,700)*(.6+.4*np.sin(2*np.pi*.13*np.arange(N)/SR)*np.sin(2*np.pi*.07*np.arange(N)/SR+1))
g=np.interp(np.arange(N)/SR,[0,.6,9,11,14,22,29,30,32,36.5,38.3,38.4,40,42,46,46.6],[0,.16,.16,.3,.12,.18,.05,.16,.16,.09,.05,.2,.16,.12,.10,0]);L+=w*g;R+=np.roll(w,9000)*g
# score: E minor, 150 bpm, original ostinato
B=60/150
def note(m):return 440*2**((m-69)/12)
def pluck(m,d=.3,c=2200):x=band(saw(note(m),d),40,c);return x*np.exp(-tt(d)*7)*env(len(x),.003,.03)
def pad(ms,d,c=1100):x=sum(saw(note(m),d,.008) for m in ms)/len(ms);return band(x,60,c)*env(int(d*SR),.5,.8)
put(pad([40,47,52,55],4.2),.3,.20);put(pad([40,48,52,57],3),3.6,.20)
for i,m in enumerate([64,67,71,69]):put(pluck(m,1.2,3000),.9+i*.55,.16,(-1)**i*.3)
put(boom(1.2,110,34),1.05,.6);put(whoosh(.45),.75,.35);put(whoosh(.35),4.2,.4,.3);put(hit(),4.5,.55,.2);put(whoosh(.35),6.8,.4,-.3);put(pluck(48,.4,900),7.1,.5,-.2);put(pluck(43,.5,900),7.35,.5,-.2)
def kick():return boom(.28,170,46,11)
def snare():t=tt(.2);return nz(.2,700,7000)*np.exp(-t*20)+.5*np.sin(2*np.pi*190*t)*np.exp(-t*24)
def hat():t=tt(.05);return nz(.05,6000,15000)*np.exp(-t*70)
prog=[[40,47,52],[36,43,48],[43,50,55],[38,45,50]];ost=[0,12,7,12,3,12,7,10]
def groove(a,b,g=1,dr=True):
    k=0;t=a
    while t<b-.02:
        ch=prog[(k//16)%4];put(pluck(ch[0]+ost[k%8],.24,1500),t,.34*g);
        if k%2==0:put(pluck(ch[0]-0,.3,500),t,.34*g)
        if k%16 in(0,6,10):put(pluck(ch[1]+24,.5,4200),t,.17*g,.3);put(pluck(ch[2]+24+(3 if k%32>15 else 0),.5,4200),t,.14*g,-.3)
        if dr:
            if k%8 in(0,3,5):put(kick(),t,.55*g)
            if k%8==4:put(snare(),t,.34*g)
            put(hat(),t,.09*g,.2*(-1)**k)
        t+=B/2;k+=1
groove(11.55,14.15,.75);groove(14.2,19.85,1);groove(20.3,24.3,.55,False);groove(24.3,29.1,1)
for t0,t1 in((9.2,11.15),(22.4,24.3)): # risers
    d=t1-t0;t=tt(d);x=np.sin(2*np.pi*np.cumsum(80+520*(t/d)**2)/SR)*.4+nz(d,400,5000)*.6;put(x*(t/d)**2,t0,.35)
# storm-call
hum=lambda d,f:np.tanh(3*(np.sin(2*np.pi*f*tt(d))+.6*np.sin(2*np.pi*f*2.01*tt(d))+.35*nz(d,200,3000)*(1+np.sin(2*np.pi*23*tt(d)))))*env(int(d*SR),.12,.3)
put(thunder(),11.13,1.0);put(boom(2.2,140,26,2.4),11.15,1.0);put(hum(3.0,58),11.2,.24);put(thunder(2),12.5,.4,.5);put(thunder(2),13.4,.35,-.5)
for i in range(14):put(crack(),11.3+i*.2+rng.random()*.1,.16,rng.random()-.5)
put(whoosh(1.25),14.2,.8);put(hum(1.2,82),14.2,.22)
for i in range(int((19.15-15.4)/(3/24))):put(hit()*rng.uniform(.7,1),15.4+i*3/24+1/24,.42,rng.uniform(-.3,.3))
put(whoosh(.7),19.3,.9);h=19.95;put(boom(2.6,210,24,1.9),h,1.25);put(crack(.4),h,.9);put(nz(2.4,60,900)*np.exp(-tt(2.4)*1.6),h+.25,.75,.4)
for i in range(16):put(boom(.15,120,70,20),h+.7+rng.random()*1.3,.13,.5)
put(hum(4.2,65),22.2,.28);
for i in range(9):put(thunder(.9)if i%3==0 else crack(),22.4+i*.38,.32,rng.random()-.5)
put(whoosh(.5),25.55,1.0);put(boom(1.2,240,40,4),25.95,.8)
d=3.05;b=np.tanh(2.5*(nz(d,60,2600)*.8+.7*np.sin(2*np.pi*48*tt(d))+.3*saw(96,d)))*env(int(d*SR),.02,.35);put(b,26.5,.62);put(boom(2,200,28,2.5),26.5,1.0);put(boom(2.8,120,22,1.3),29.2,1.1)
# after: quiet, embers
for i in range(26):put(crack(.03),30.8+rng.random()*4.4,.09,rng.random()-.5)
def ding(f=1870,d=1.6):t=tt(d);return(np.sin(2*np.pi*f*t)+.5*np.sin(2*np.pi*f*2.76*t)*np.exp(-t*6))*np.exp(-t*3.2)
put(pluck(40,.9,700),34.05,.45);put(pluck(39,1.2,700),34.45,.45);put(boom(.5,80,38,7),34.7,.8);put(whoosh(.22),34.65,.5)
for i in range(3):put(boom(.16,75,48,16),35.45+i*.42,.45);put(boom(.14,65,45,16),35.58+i*.42,.35)
put(whoosh(.5),36.3,.9);put(boom(.3,100,50,10),36.65,.5)
put(pluck(76,.12,5000),37.25,.10);f=37.85;t=tt(.05);put(np.sin(2*np.pi*2400*t)*np.exp(-t*90),f,1.0);put(crack(.5),f,1.0);put(boom(.5,260,45,6),f,1.1)
s=38.4;put(boom(3.4,230,20,1.1),s,1.5);put(thunder(3.2),s,1.0);put(nz(3,80,1500)*np.exp(-tt(3)*1.4),s,.8);put(whoosh(1.4,False),s,.7);put(ding(2350,1.4),40.2,.20)
for ms,t0 in(([52,59,64,68],38.9),([45,52,61,64],40.8),([52,59,64,68,71],42.6)):put(pad(ms,3.6,1500),t0,.24)
# toast
for i in range(12):put(nz(.05,1500,9000)*np.exp(-tt(.05)*60),43.10+rng.random()*.16,.40)
for i in range(4):
    for j in range(4):put(nz(.03,1200,6000)*np.exp(-tt(.03)*90),43.6+i*.34+rng.random()*.06,.14)
for i,m in enumerate([76,80,83,88]):put(pluck(m,1.1,4500),44.0+i*.13,.17,(-1)**i*.3)
put(ding(1870,1.8),44.55,.22)
X=np.stack([L,R],1)
# small stereo room
for dl,g in((.031,.22),(.047,.17),(.083,.12),(.137,.08)):
    k=int(dl*SR);X[k:]+=X[:-k,::-1]*g
X=np.tanh(X*1.05);X*=.93/np.abs(X).max();f=int(.35*SR);X[-f:]*=np.linspace(1,0,f)[:,None]
w=wave.open(sys.argv[1],'wb');w.setnchannels(2);w.setsampwidth(2);w.setframerate(SR);w.writeframes((X*32767).astype('<i2').tobytes());w.close();print(X.shape,np.sqrt((X**2).mean()))
