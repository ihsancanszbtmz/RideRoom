import json,subprocess,numpy as np,wave
SR=44100; TL=json.load(open('timeline.json')); D=TL['dur']; N=int(D*SR)+SR
mix=np.zeros(N); rng=np.random.default_rng(9); t=np.arange(N)/SR; S={s['id']:s for s in TL['shots']}
def band(x,lo=0,hi=None):
    X=np.fft.rfft(x); f=np.fft.rfftfreq(len(x),1/SR); m=np.ones_like(f)
    if lo: m*=1/(1+(lo/np.maximum(f,1e-3))**4)
    if hi: m*=1/(1+(f/hi)**4)
    return np.fft.irfft(X*m,len(x))
def add(sig,t0,g=1.0):
    i=int(t0*SR); j=min(N,i+len(sig)); mix[i:j]+=sig[:j-i]*g
def sg(d): return np.arange(int(d*SR))/SR
def beep(t0,f=2000,d=0.12,g=0.12): n=sg(d); add(np.sin(2*np.pi*f*n)*np.minimum(1,n/0.004)*np.minimum(1,(d-n)/0.01)*g,t0)
def load(f): return np.frombuffer(subprocess.check_output(["ffmpeg","-v","error","-i",f,"-f","s16le","-ac","1","-ar",str(SR),"-"]),np.int16).astype(float)/32768
voice=np.zeros(N)
for L in TL['lines']:
    v=load(f"{L['id']}.mp3"); i=int(L['start']*SR); j=min(N,i+len(v)); voice[i:j]+=v[:j-i]
pad=sum(np.sin(2*np.pi*f*t+p)*a for f,a,p in [(55,.5,0),(82.4,.3,1),(110,.2,2),(164.8,.1,.4),(220,.05,1)])*(0.6+0.4*np.sin(2*np.pi*0.07*t))
mix+=pad*0.03*np.clip(t/1.5,0,1)*np.clip((D-t)/1.5,0,1)
for s in TL['shots'][1:]:
    n=sg(0.6); add(band(rng.standard_normal(len(n)),600,6000)*np.sin(np.pi*n/0.6)**2*0.12,s['start']-0.3)
a=S[1]['start']; n=sg(2.0); add(band(rng.standard_normal(len(n)),800,5000)*np.sin(np.pi*n/2.0)**2*0.08,a+0.3)
beep(a+2.4,2100); beep(a+2.58,2100)
b=S[2]['start']; n=sg(1.0); add(np.sin(2*np.pi*np.cumsum(300+1200*n)/SR)*np.sin(np.pi*n)**2*0.06,b+0.4)
for sid,ga in [(3,1.0),(4,1.0)]:
    s=S[sid]; n=sg(s['end']-s['start']); hum=(np.sin(2*np.pi*120*n)*0.5+np.sin(2*np.pi*240*n)*0.3+band(rng.standard_normal(len(n)),3000,9000)*0.3)*(0.7+0.3*np.sin(2*np.pi*6*n))
    add(hum*np.clip(n/0.6,0,1)*np.clip((n[-1]-n)/0.3,0,1)*0.05*ga,s['start'])
c=S[3]['start']; n=sg(0.5); add((band(rng.standard_normal(len(n)),1500,8000)*np.exp(-n*12)+np.sin(2*np.pi*np.cumsum(400+2000*n)/SR)*np.exp(-n*5)*0.5)*0.15,c+5.8)
d=S[4]['start']; n=sg(1.0); add(np.sin(2*np.pi*np.cumsum(200+900*n)/SR)*np.minimum(1,n/0.05)*np.exp(-n*2)*0.1,d+0.1)
for k in np.arange(d+6.0,S[4]['end']-0.3,0.125):
    if rng.random()<0.7: beep(k,3200 if rng.random()<0.5 else 2400,0.04,0.035)
e=S[5]['start']; beep(e+0.8,2100); beep(e+0.98,2100)
for tt in [3.6,5.0]: beep(e+tt,1500,0.06,0.08); beep(e+tt+0.08,2200,0.08,0.08)
n=sg(0.35); add(np.sign(np.sin(2*np.pi*180*n))*np.exp(-n*4)*0.06,e+6.6)
f=S[6]; n=sg(3.5); add(sum(np.sin(2*np.pi*fr*n) for fr in [261.6,329.6,392,523.3])*np.exp(-n*0.9)*np.minimum(1,n/0.05)*0.04,f['end']-3.6)
n=sg(0.15); add(np.sin(2*np.pi*(700+2000*n))*np.exp(-n*20)*0.1,f['start']+0.6)
act=(np.abs(voice)>0.02).astype(float); duck=1-0.5*np.clip(np.convolve(act,np.ones(4410)/4410,'same'),0,1)
out=voice*1.05+mix*duck; out/=max(1.0,np.max(np.abs(out))/0.95)
w=wave.open('mix.wav','wb'); w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR); w.writeframes((out*32767).astype(np.int16).tobytes()); w.close(); print('ok',D)
