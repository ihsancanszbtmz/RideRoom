import json,subprocess,numpy as np,wave
SR=44100; TL=json.load(open('timeline.json')); D=TL['dur']; N=int(D*SR)+SR
mix=np.zeros(N); rng=np.random.default_rng(8); t=np.arange(N)/SR; S={s['id']:s for s in TL['shots']}
def band(x,lo=0,hi=None):
    X=np.fft.rfft(x); f=np.fft.rfftfreq(len(x),1/SR); m=np.ones_like(f)
    if lo: m*=1/(1+(lo/np.maximum(f,1e-3))**4)
    if hi: m*=1/(1+(f/hi)**4)
    return np.fft.irfft(X*m,len(x))
def add(sig,t0,g=1.0):
    i=int(t0*SR)
    if i<0: sig=sig[-i:]; i=0
    j=min(N,i+len(sig)); mix[i:j]+=sig[:j-i]*g
def sg(d): return np.arange(int(d*SR))/SR
def load(f): return np.frombuffer(subprocess.check_output(["ffmpeg","-v","error","-i",f,"-f","s16le","-ac","1","-ar",str(SR),"-"]),np.int16).astype(float)/32768
voice=np.zeros(N)
for L in TL['lines']:
    v=load(f"{L['id']}.mp3"); i=int(L['start']*SR); j=min(N,i+len(v)); voice[i:j]+=v[:j-i]
pad=sum(np.sin(2*np.pi*f*t+p)*a for f,a,p in [(41.2,.6,0),(61.7,.35,1),(82.4,.25,2),(123.5,.08,.3)])*(0.6+0.4*np.sin(2*np.pi*0.05*t))
mix+=pad*0.035*np.clip(t/1.5,0,1)*np.clip((D-t)/1.5,0,1)+band(rng.standard_normal(N),40,400)*0.012
for s in TL['shots'][1:]:
    n=sg(0.7); add(band(rng.standard_normal(len(n)),500,5000)*np.sin(np.pi*n/0.7)**2*0.14,s['start']-0.35)
def snap(t0,g=1.0):
    n=sg(1.6); tw=sum(np.sin(2*np.pi*f*n*(1-0.15*n))*np.exp(-n*(3+i)) for i,f in enumerate([420,690,1130,1710]))
    add((tw*0.08+band(rng.standard_normal(len(n)),1500,9000)*np.exp(-n*25)*0.5)*g,t0)
    n=sg(0.25); add(np.sin(2*np.pi*90*n)*np.exp(-n*18)*0.3*g,t0)
a=S[1]['start']; snap(a+1.0)
n=sg(2.6); add(band(rng.standard_normal(len(n)),80,900)*np.clip(n/1.5,0,1)*0.18,a+1.15)
b=S[2]; n=sg(2.2); add(band(rng.standard_normal(len(n)),60,500)*0.12*np.clip(n/0.5,0,1),b['start'])
n=sg(1.4); add(band(rng.standard_normal(len(n)),600,6000)[::-1]*np.linspace(0,1,len(n))**2*0.2,b['start']+2.0)
c=S[3]
for i in range(6):
    n=sg(0.12); add(np.sin(2*np.pi*(900+i*120)*n)*np.exp(-n*35)*0.08,c['start']+0.8+i*0.45)
d=S[4]; snap(d['start']+0.3,0.55)
TT=0.5+3.2/0.42; n=sg(TT); v=np.minimum(6,0.42*np.maximum(0,n-0.5)); f=180+v*160; ph=2*np.pi*np.cumsum(f)/SR
add((np.sin(ph)*0.6+np.sin(2*ph)*0.3)*np.clip(n/0.8,0,1)*0.08,d['start'])
n=sg(0.5); add((np.sin(2*np.pi*240*n)*np.exp(-n*30)+band(rng.standard_normal(len(n)),800,7000)*np.exp(-n*40))*0.4,d['start']+TT)
e=S[5]; stop=0.6+3.2/1.2; n=sg(stop-0.6)
sq=np.sin(2*np.pi*np.cumsum(2300+300*np.sin(n*23))/SR)*0.4+band(rng.standard_normal(len(n)),1200,7000)*0.6
add(sq*np.clip(n/0.08,0,1)*np.clip((n[-1]-n)/0.3,0,1)*0.16,e['start']+0.6)
n=sg(0.6); add(np.sin(2*np.pi*55*n)*np.exp(-n*7)*0.4,e['start']+stop)
n=sg(0.15); add(np.sin(2*np.pi*(700+2000*n))*np.exp(-n*20)*0.12,e['start']+3.6)
g=S[6]; n=sg(g['end']-g['start']); add(band(rng.standard_normal(len(n)),1500,6000)*(0.5+0.5*np.sign(np.sin(2*np.pi*24*n)))*0.03,g['start'])
n=sg(0.2); add(band(rng.standard_normal(len(n)),2000,8000)*np.exp(-n*30)*0.25,g['start']+3.2)
n=sg(0.4); add(np.sin(2*np.pi*70*n)*np.exp(-n*12)*0.3,g['start']+3.35)
h=S[7]; n=sg(0.8); add(np.sin(2*np.pi*(160+40*np.sin(2*np.pi*7*n))*n)*np.exp(-n*4)*0.12,h['start']+3.3)
n=sg(3.5); add(sum(np.sin(2*np.pi*fr*n) for fr in [196,246.9,293.7,392])*np.exp(-n*0.9)*np.minimum(1,n/0.05)*0.045,h['end']-3.6)
act=(np.abs(voice)>0.02).astype(float); duck=1-0.5*np.clip(np.convolve(act,np.ones(4410)/4410,'same'),0,1)
out=voice*1.05+mix*duck; out/=max(1.0,np.max(np.abs(out))/0.95)
w=wave.open('mix.wav','wb'); w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR); w.writeframes((out*32767).astype(np.int16).tobytes()); w.close(); print('ok',D)
