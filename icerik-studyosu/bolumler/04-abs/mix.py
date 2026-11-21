import json,subprocess,numpy as np,wave
SR=44100; TL=json.load(open('timeline.json')); D=TL['dur']; N=int(D*SR)+SR
mix=np.zeros(N); rng=np.random.default_rng(5); t=np.arange(N)/SR
S={s['id']:s for s in TL['shots']}
def band(x,lo=0,hi=None):
    X=np.fft.rfft(x); f=np.fft.rfftfreq(len(x),1/SR); m=np.ones_like(f)
    if lo: m*=1/(1+(lo/np.maximum(f,1e-3))**4)
    if hi: m*=1/(1+(f/hi)**4)
    return np.fft.irfft(X*m,len(x))
def add(sig,t0,g=1.0):
    i=int(t0*SR)
    if i<0: sig=sig[-i:]; i=0
    j=min(N,i+len(sig)); mix[i:j]+=sig[:j-i]*g
def seg(a,b): return np.arange(int((b-a)*SR))/SR
def load(f): return np.frombuffer(subprocess.check_output(["ffmpeg","-v","error","-i",f,"-f","s16le","-ac","1","-ar",str(SR),"-"]),np.int16).astype(float)/32768
voice=np.zeros(N)
for L in TL['lines']:
    v=load(f"{L['id']}.mp3"); i=int(L['start']*SR); j=min(N,i+len(v)); voice[i:j]+=v[:j-i]
# fon
pad=sum(np.sin(2*np.pi*f*t+p)*a for f,a,p in [(55,.5,0),(82.4,.3,1),(110,.2,2),(146.8,.1,.5)])*(0.6+0.4*np.sin(2*np.pi*0.06*t))
mix+=pad*0.03*np.clip(t/2,0,1)*np.clip((D-t)/2,0,1)+band(rng.standard_normal(N),30,250)*0.03
for s in TL['shots'][1:]:
    n=seg(0,0.8); add(band(rng.standard_normal(len(n)),400,4500)*np.sin(np.pi*n/0.8)**2*0.2,s['start']-0.4)
def engine(a,b,f0,f1,amp):
    n=seg(a,b); f=np.linspace(f0,f1,len(n)); ph=2*np.pi*np.cumsum(f)/SR
    e=(np.sin(ph)+.5*np.sin(2*ph)+.3*np.sin(3*ph))*(0.7+0.3*np.sin(ph*0.5)); env=np.clip(n/0.4,0,1)*np.clip((n[-1]-n)/0.3,0,1)
    add(band(e,hi=700)*env*amp,a)
s1=S[1]; engine(s1['start'],s1['end']-0.4,55,60,0.35); engine(s1['end']-0.6,s1['end']+0.2,60,40,0.3)
n=seg(0,1.2); add(band(rng.standard_normal(len(n)),2000,5000)*np.exp(-n*1.5)*0.12,s1['end']-0.5)   # fren sesi
# 2: ABS yok - cıyaklama + kayma + düşme
s2=S[2]; a=s2['start']
n=seg(0,3.4); sq=np.sin(2*np.pi*np.cumsum(1800+150*np.sin(n*30))/SR)*0.5+band(rng.standard_normal(len(n)),1500,4000)*0.5
add(sq*np.clip(n/0.1,0,1)*np.clip((3.4-n)/0.3,0,1)*0.16,a)
b=a+3.4; n=seg(0,0.9); sq=np.sin(2*np.pi*np.cumsum(1700+200*np.sin(n*40))/SR)*0.5+band(rng.standard_normal(len(n)),1500,4500)*0.5
add(sq*np.clip(n/0.05,0,1)*np.exp(-n*0.8)*0.2,b)
n=seg(0,0.5); add((np.sin(2*np.pi*60*n)*np.exp(-n*8)+band(rng.standard_normal(len(n)),100,3000)*np.exp(-n*10))*0.5,b+1.0)
n=seg(0,2.6); add(band(rng.standard_normal(len(n)),300,6000)*np.exp(-n*0.9)*0.22*(0.7+0.3*np.sin(n*37)),b+1.1)
# 3: sensör tıkları
s3=S[3]
for k in np.arange(s3['start']+3.0,s3['end']-0.3,1/12):
    n=seg(0,0.02); add(np.sin(2*np.pi*3200*n)*np.exp(-n*300)*0.05,k)
n=seg(s3['start'],s3['end']); add(np.sin(2*np.pi*220*n)*0.012*np.clip(n/1,0,1),s3['start'])
# 4: veri + uyarı bipi
s4=S[4]
for k in np.arange(s4['start']+0.5,s4['end'],0.22):
    n=seg(0,0.03); add(np.sin(2*np.pi*(1300+300*rng.random())*n)*np.exp(-n*120)*0.03,k)
for k in range(3):
    n=seg(0,0.16); add(np.sin(2*np.pi*1450*n)*np.minimum(1,n/0.005)*np.exp(-n*6)*0.12,s4['start']+4.7+k*0.25)
# 5: valf döngüsü
s5=S[5]
for k in np.arange(s5['start']+1.0,s5['end']-0.2,0.45):
    n=seg(0,0.03); add(band(rng.standard_normal(len(n)),2000,8000)*np.exp(-n*200)*0.15,k)
    n=seg(0,0.18); add(band(rng.standard_normal(len(n)),800,4000)*np.exp(-n*25)*0.06,k+0.01)
    n=seg(0,0.03); add(band(rng.standard_normal(len(n)),2000,8000)*np.exp(-n*200)*0.08,k+0.16)
# 6: ABS titreşimli fren
s6=S[6]; n=seg(0,2.0); ch=band(rng.standard_normal(len(n)),150,1500)*(0.5+0.5*np.sign(np.sin(2*np.pi*4.5*n)))
add(ch*np.clip(n/0.1,0,1)*np.clip((2-n)/0.4,0,1)*0.18,s6['start']+0.3); engine(s6['start'],s6['start']+2.4,58,30,0.25)
# 8: kapanış akoru
s8=S[8]; n=seg(0,4); add(sum(np.sin(2*np.pi*f*n) for f in [220,277.2,329.6,440])*np.exp(-n*0.8)*np.minimum(1,n/0.05)*0.05,s8['start']+0.4)
act=(np.abs(voice)>0.02).astype(float); duck=1-0.45*np.clip(np.convolve(act,np.ones(4410)/4410,'same'),0,1)
out=voice+mix*duck; out/=max(1.0,np.max(np.abs(out))/0.95)
w=wave.open('mix.wav','wb'); w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR); w.writeframes((out*32767).astype(np.int16).tobytes()); w.close(); print('ok',D)
