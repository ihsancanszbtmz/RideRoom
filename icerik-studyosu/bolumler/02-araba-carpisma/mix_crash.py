import numpy as np,wave
import json,subprocess
SR=44100; INTRO,SL,OUTRO,IMP,RS,RE=4.4,10.4,14.5,2.4,3.1,6.6
SP=[25,50,75,100]; NZ={25:2,50:3,75:5,100:6}
D=INTRO+4*SL+OUTRO; N=int(D*SR)+SR; mix=np.zeros(N); rng=np.random.default_rng(11)
def band(x,lo=0,hi=None):
    X=np.fft.rfft(x); f=np.fft.rfftfreq(len(x),1/SR); m=np.ones_like(f)
    if lo: m*=1/(1+(lo/np.maximum(f,1e-3))**4)
    if hi: m*=1/(1+(f/hi)**4)
    return np.fft.irfft(X*m,len(x))
def add(sig,t0,g=1.0):
    i=int(t0*SR)
    if i<0: sig=sig[-i:]; i=0
    j=min(N,i+len(sig)); mix[i:j]+=sig[:j-i]*g
def env(L,a,d): t=np.arange(L)/SR; return np.minimum(1,t/a)*np.exp(-t/d)
def crunch(k,slow=1.0):
    L=int((1.4+0.8*k)*slow*SR); n=np.arange(L)/SR
    boom=np.sin(2*np.pi*(38/slow+25*np.exp(-n*6/slow))*n)*env(L,0.002*slow,(0.25+0.2*k)*slow)
    noise=band(rng.standard_normal(L),120/slow,6000/slow)*env(L,0.001*slow,(0.08+0.15*k)*slow)
    metal=sum(np.sin(2*np.pi*f/slow*n*(1+0.03*np.sin(n*15/slow)))*np.exp(-n*(2.5+rng.random()*2)/slow) for f in [290,455,780,1120,1630])
    return boom*(0.55+0.45*k)+noise*(0.35+0.55*k)+metal*0.045*(0.4+k)
def glass(t0,k,slow=1.0):
    for _ in range(int(25+45*k)):
        L=int(0.15*slow*SR); n=np.arange(L)/SR; f=(2500+rng.random()*6000)/slow
        add(np.sin(2*np.pi*f*n)*np.exp(-n*35/slow)*0.05,t0+0.02+rng.random()*0.9*slow)
t=np.arange(N)/SR
pad=sum(np.sin(2*np.pi*f*t+p)*a for f,a,p in [(55,.5,0),(82.4,.3,1),(110,.22,2),(164.8,.08,.4)])
mix+=pad*0.03*np.clip(t/2,0,1)*np.clip((D-t)/2,0,1)

for i,v in enumerate(SP):
    s=INTRO+i*SL; k=v/100
    L=int(IMP*SR); tt=np.arange(L)/SR; f0=70+120*k+60*k*tt/IMP; ph=2*np.pi*np.cumsum(f0)/SR
    eng=(np.sin(ph)+.5*np.sin(2*ph)+.3*np.sin(3*ph))*(0.15+0.85*(tt/IMP)**2)
    add(band(eng,hi=1100)*0.13*(0.5+k),s); add(band(rng.standard_normal(L),300,5000)*(tt/IMP)**3*0.12*(0.3+k),s)
    add(crunch(k),s+IMP)
    if v>=50: L=int(0.2*SR); add(band(rng.standard_normal(L),150,2000)*env(L,0.001,0.035)*0.5,s+IMP+0.01)
    if v>=75: glass(s+IMP,k)
    # tekrar: whoosh + yavaş çarpma
    L=int(0.7*SR); n=np.arange(L)/SR; add(band(rng.standard_normal(L),400,4000)*np.sin(np.pi*n/0.7)**2*0.18,s+RS-0.35)
    m=1.3 if v>=75 else 1.0; ti=s+RS+(0.06/(0.17*m))*(RE-RS)
    add(crunch(k,slow=3.0)*0.9,ti)
    if v>=75: glass(ti,k,slow=3.0)
    # inceleme
    L=int(0.8*SR); n=np.arange(L)/SR; add(np.sin(2*np.pi*np.cumsum(250+700*n/0.8)/SR)*np.sin(np.pi*n/0.8)**2*0.06,s+RE)
    for z in range(NZ[v]):
        L=int(0.1*SR); n=np.arange(L)/SR; add(np.sin(2*np.pi*(1000 if v<75 else 1400)*n)*np.exp(-n*28)*0.08,s+RE+0.9+0.15*z)
o=INTRO+4*SL; L=int(3*SR); n=np.arange(L)/SR
add(sum(np.sin(2*np.pi*f*n) for f in [220,277.2,329.6,440])*np.exp(-n*1.1)*np.minimum(1,n/0.02)*0.04,o+0.1)
def load(f): return np.frombuffer(subprocess.check_output(["ffmpeg","-v","error","-i",f,"-f","s16le","-ac","1","-ar",str(SR),"-"]),np.int16).astype(float)/32768
voice=np.zeros(N)
for k,st in [("IN",0.4),("OUT",INTRO+4*SL+0.3)]:
    v=load(k+".mp3"); i=int(st*SR); j=min(N,i+len(v)); voice[i:j]+=v[:j-i]
act=(np.abs(voice)>0.02).astype(float); duck=1-0.5*np.clip(np.convolve(act,np.ones(4410)/4410,'same'),0,1)
mix=voice*1.05+mix*duck
mix/=max(1,np.max(np.abs(mix))/0.95)
w=wave.open('sfx.wav','wb'); w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR); w.writeframes((mix*32767).astype(np.int16).tobytes()); w.close(); print('ok',D)
