import json,subprocess,numpy as np,wave
SR=44100; TL=json.load(open('timeline.json')); D=TL['dur']; N=int(D*SR)+SR
mix=np.zeros(N); rng=np.random.default_rng(10); t=np.arange(N)/SR; S={s['id']:s for s in TL['shots']}
def band(x,lo=0,hi=None):
    X=np.fft.rfft(x); f=np.fft.rfftfreq(len(x),1/SR); m=np.ones_like(f)
    if lo: m*=1/(1+(lo/np.maximum(f,1e-3))**4)
    if hi: m*=1/(1+(f/hi)**4)
    return np.fft.irfft(X*m,len(x))
def add(sig,t0,g=1.0):
    i=int(t0*SR); j=min(N,i+len(sig)); mix[i:j]+=sig[:j-i]*g
sg=lambda d: np.arange(int(d*SR))/SR
def load(f): return np.frombuffer(subprocess.check_output(["ffmpeg","-v","error","-i",f,"-f","s16le","-ac","1","-ar",str(SR),"-"]),np.int16).astype(float)/32768
voice=np.zeros(N)
for L in TL['lines']:
    v=load(f"{L['id']}.mp3"); i=int(L['start']*SR); j=min(N,i+len(v)); voice[i:j]+=v[:j-i]
pad=sum(np.sin(2*np.pi*f*t+p)*a for f,a,p in [(55,.5,0),(82.4,.3,1),(110,.2,2)])*(0.6+0.4*np.sin(2*np.pi*0.06*t))
mix+=pad*0.03*np.clip(t/1.5,0,1)*np.clip((D-t)/1.5,0,1)+band(rng.standard_normal(N),40,300)*0.02
for s in TL['shots'][1:]:
    n=sg(0.6); add(band(rng.standard_normal(len(n)),500,5000)*np.sin(np.pi*n/0.6)**2*0.14,s['start']-0.3)
# motor geliyor (0-2.6 sn), kapı sesi (~2.75), çarpma (~3.4 slow), kıvılcım/sürtünme
n=sg(2.8); f0=48+10*n/2.8; ph=2*np.pi*np.cumsum(f0)/SR; eng=(np.sin(ph)+.5*np.sin(2*ph)+.3*np.sin(3*ph))*(0.2+0.8*(n/2.8)**2)
add(band(eng,hi=800)*0.35,0.2)
n=sg(0.25); add(band(rng.standard_normal(len(n)),400,3000)*np.exp(-n*25)*0.35,2.75)
n=sg(1.6); add((np.sin(2*np.pi*(40+30*np.exp(-n*8))*n)*np.exp(-n*3)*0.7+band(rng.standard_normal(len(n)),150,6000)*np.exp(-n*6)*0.6+sum(np.sin(2*np.pi*fr*n)*np.exp(-n*(3+i)) for i,fr in enumerate([340,560,910,1430]))*0.05),3.42)
n=sg(1.4); add(band(rng.standard_normal(len(n)),2000,8000)*np.exp(-n*1.6)*0.18,3.5)
n=sg(0.5); add(np.sin(2*np.pi*np.cumsum(900-600*n)/SR)*np.exp(-n*4)*0.18,4.0)   # "suçlu kim" vurgu
# 2: saat tik-tak
s2=S[2]
for k in np.arange(s2['start']+0.5,s2['end']-0.3,0.5):
    n=sg(0.03); add(band(rng.standard_normal(len(n)),2000,8000)*np.exp(-n*200)*0.12,k)
# 3: hafif "ding"
s3=S[3]; n=sg(1.2); add(sum(np.sin(2*np.pi*fr*n) for fr in [880,1320])*np.exp(-n*3)*0.06,s3['start']+6.2)
# 4: kapanış akoru
s4=S[4]; n=sg(3.5); add(sum(np.sin(2*np.pi*fr*n) for fr in [220,277.2,329.6,440])*np.exp(-n*0.9)*np.minimum(1,n/0.05)*0.04,s4['end']-3.6)
act=(np.abs(voice)>0.02).astype(float); duck=1-0.5*np.clip(np.convolve(act,np.ones(4410)/4410,'same'),0,1)
out=voice*1.05+mix*duck; out/=max(1.0,np.max(np.abs(out))/0.95)
w=wave.open('mix.wav','wb'); w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR); w.writeframes((out*32767).astype(np.int16).tobytes()); w.close(); print('ok',D)
