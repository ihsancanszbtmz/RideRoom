import json,subprocess,base64,os,sys
V=sys.argv[1]; TEMPO=float(sys.argv[2]); regen=set(sys.argv[3].split(',')) if len(sys.argv)>3 else None
L=json.load(open('lines.json')); out=json.load(open('align.json')) if os.path.exists('align.json') else {}
for k,shot,sub,say in L:
    if regen is not None and k not in regen and k in out: continue
    body={"text":say,"model_id":"eleven_v3","voice_settings":{"stability":0.5}}
    d=json.loads(subprocess.check_output(["curl","-s","-X","POST",f"https://api.elevenlabs.io/v1/text-to-speech/{V}/with-timestamps?output_format=mp3_44100_128","-H","Content-Type: application/json","-d",json.dumps(body)]))
    open(f"raw_{k}.mp3","wb").write(base64.b64decode(d['audio_base64'])); al=d.get('normalized_alignment') or d['alignment']
    out[k]={"chars":al['characters'],"st":al['character_start_times_seconds'],"en":al['character_end_times_seconds']}
json.dump(out,open('align.json','w'),ensure_ascii=False)
def words(a):
    ws=[];cur='';s0=e0=None
    for c,s,e in zip(a['chars'],a['st'],a['en']):
        if c.isspace():
            if cur and not (cur.startswith('[') and cur.endswith(']')): ws.append([cur,s0,e0])
            cur=''
            continue
        if not cur: s0=s
        cur+=c;e0=e
    if cur and not (cur.startswith('[') and cur.endswith(']')): ws.append([cur,s0,e0])
    return ws
t=0.4;lines=[];shots={};prev=None
for k,shot,sub,say in L:
    subprocess.run(["ffmpeg","-y","-v","error","-i",f"raw_{k}.mp3","-af",f"atempo={TEMPO}",f"{k}.mp3"],check=True)
    dur=float(subprocess.check_output(["ffprobe","-v","error","-show_entries","format=duration","-of","csv=p=0",f"{k}.mp3"]).decode())
    a=out[k]
    GA=float(os.environ.get('GAPA','0.45')); GB=float(os.environ.get('GAPB','0.2'))
    if prev is not None: t+=GA if shot!=prev else GB
    if shot not in shots: shots[shot]=t-(0.25 if shot>1 else 0.4)
    ws=[[w[0],w[1]/TEMPO,w[2]/TEMPO] for w in words(a)];sw=sub.split()
    if len(sw)==len(ws): Wd=[[x,t+w[1],t+w[2]] for x,w in zip(sw,ws)]
    else:
        s0=t+ws[0][1];e0=t+ws[-1][2];n=len(sw);Wd=[[x,s0+(e0-s0)*i/n,s0+(e0-s0)*(i+1)/n] for i,x in enumerate(sw)]
    lines.append({"id":k,"start":round(t,3),"dur":dur,"shot":shot,"words":Wd}); t+=dur; prev=shot
end=t+1.3
sh=[{"id":k,"start":round(v,3)} for k,v in sorted(shots.items())]; sh[0]["start"]=0
for i in range(len(sh)): sh[i]["end"]=round(sh[i+1]["start"] if i+1<len(sh) else end,3)
json.dump({"lines":lines,"shots":sh,"dur":round(end,3)},open('timeline.json','w'),ensure_ascii=False)
print(round(end,1)); [print(x) for x in sh]
