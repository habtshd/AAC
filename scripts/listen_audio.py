"""Listen to voice clips fully offline and print what is heard.

  py -3.14 scripts/listen_audio.py assets/audio/am/sent_02e1ea9f.mp3 [more files]

The language comes from the folder (am, om, ti, en); --lang overrides it.
--expect "text" adds a match score per character (near 0 = good match).
Needs numpy, ffmpeg and facebook/mms-1b-all in the Hugging Face cache.
"""
import os,sys
os.environ['OPENBLAS_NUM_THREADS']='6'
sys.dont_write_bytecode=True
import json,struct,math,subprocess,glob,unicodedata,re,time
import numpy as np
M=glob.glob(os.path.expanduser('~')+'/.cache/huggingface/hub/models--facebook--mms-1b-all/snapshots/*/')[0]
def load(f):
    h=open(M+f,'rb'); n=struct.unpack('<Q',h.read(8))[0]; d=json.loads(h.read(n)); h.close()
    mm=np.memmap(M+f,np.uint8,'r')
    return {k:np.frombuffer(mm,np.float32,(v['data_offsets'][1]-v['data_offsets'][0])//4,8+n+v['data_offsets'][0]).reshape(v['shape']) for k,v in d.items() if k!='__metadata__'}
xs=np.linspace(-8,8,160001); tab=np.array([x*.5*(1+math.erf(x/2**.5)) for x in xs],np.float32)
def gelu(x): return np.where(x>8,x,np.interp(x,xs,tab)).astype(np.float32)
class W2V:
    def __init__(s,iso):
        s.w=load('model.safetensors'); iso!='eng' and s.w.update(load(f'adapter.{iso}.safetensors'))
        s.v=json.load(open(M+'vocab.json',encoding='utf-8'))[iso]; s.iv={i:c for c,i in s.v.items()}
    def ln(s,x,p): 
        m=x.mean(-1,keepdims=True); return (x-m)/np.sqrt(x.var(-1,keepdims=True)+1e-5)*s.w[p+'.weight']+s.w[p+'.bias']
    def lin(s,x,p): return x@s.w[p+'.weight'].T+s.w[p+'.bias']
    def conv(s,x,W,b,st): # x T,C
        k=W.shape[2]; n=(len(x)-k)//st+1
        idx=np.arange(k)[None]+st*np.arange(n)[:,None]
        return x[idx].transpose(0,2,1).reshape(n,-1)@W.reshape(W.shape[0],-1).T+b
    def __call__(s,a):
        x=((a-a.mean())/np.sqrt(a.var()+1e-7)).astype(np.float32)[:,None]
        for i,st in enumerate([5,2,2,2,2,2,2]):
            p=f'wav2vec2.feature_extractor.conv_layers.{i}.'
            x=gelu(s.ln(s.conv(x,s.w[p+'conv.weight'],s.w[p+'conv.bias'],st),p+'layer_norm'))
        x=s.lin(s.ln(x,'wav2vec2.feature_projection.layer_norm'),'wav2vec2.feature_projection.projection')
        p='wav2vec2.encoder.pos_conv_embed.conv.'; v=s.w[p+'weight_v']
        W=v*s.w[p+'weight_g']/np.sqrt((v**2).sum((0,1),keepdims=True))
        xp=np.pad(x,((64,64),(0,0)))
        x=x+gelu(np.concatenate([s.conv(xp[:,g*80:g*80+80],W[g*80:g*80+80],s.w[p+'bias'][g*80:g*80+80],1) for g in range(16)],1)[:len(x)])
        T=len(x)
        for i in range(48):
            p=f'wav2vec2.encoder.layers.{i}.'
            h=s.ln(x,p+'layer_norm')
            q,k,v=[s.lin(h,p+f'attention.{n}_proj').reshape(T,16,80).transpose(1,0,2) for n in 'qkv']
            A=q@k.transpose(0,2,1)/80**.5; A=np.exp(A-A.max(-1,keepdims=True)); A/=A.sum(-1,keepdims=True)
            x=x+s.lin((A@v).transpose(1,0,2).reshape(T,1280),p+'attention.out_proj')
            x=x+s.lin(gelu(s.lin(s.ln(x,p+'final_layer_norm'),p+'feed_forward.intermediate_dense')),p+'feed_forward.output_dense')
            x=x+s.lin(np.maximum(s.lin(s.ln(x,p+'adapter_layer.norm'),p+'adapter_layer.linear_1'),0),p+'adapter_layer.linear_2')
        z=s.lin(s.ln(x,'wav2vec2.encoder.layer_norm'),'lm_head').astype(np.float64)
        return z-np.logaddexp.reduce(z,-1,keepdims=True)
    def greedy(s,lp):
        o=[];l=0
        for i in lp.argmax(-1):
            if i!=l and i>3: o.append(s.iv[int(i)])
            l=i
        return ''.join(o).replace('|',' ').strip()
    def ids(s,t):
        t=unicodedata.normalize('NFC',t.lower()).replace("'","'").replace(' ','|')
        return [s.v[c] for c in t if c in s.v]
    def ctc(s,lp,ids):
        e=[0]
        for i in ids: e+=[i,0]
        n=len(e); a=np.full(n,-np.inf); a[0]=lp[0,0]; a[1]=lp[0,e[1]]
        for t in range(1,len(lp)):
            b=a.copy(); b[1:]=np.logaddexp(b[1:],a[:-1])
            for j in range(2,n):
                if e[j]!=0 and e[j]!=e[j-2]: b[j]=np.logaddexp(b[j],a[j-2])
            a=b+lp[t,e]
        return np.logaddexp(a[-1],a[-2])
def audio(f,pad=.25):
    r=subprocess.run(['ffmpeg','-v','error','-nostdin','-i',f,'-ac','1','-ar','16000','-f','f32le','-'],capture_output=True).stdout
    a=np.frombuffer(r,np.float32); p=np.zeros(int(16000*pad),np.float32); return np.concatenate([p,a,p])
ISO={'am':'amh','om':'orm','ti':'tir','en':'eng'}
def main():
    import argparse
    sys.stdout.reconfigure(encoding='utf-8')
    ap=argparse.ArgumentParser(description=__doc__,formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('files',nargs='+'); ap.add_argument('--lang',choices=ISO); ap.add_argument('--expect')
    args=ap.parse_args(); models={}; bad=0
    for f in args.files:
        lang=args.lang or next((p for p in re.split(r'[\\/]',f) if p in ISO),None)
        if not lang: ap.error(f'cannot tell the language of {f}; pass --lang')
        a=audio(f,0)
        if not len(a): print(f'{f}: CANNOT DECODE',flush=True); bad=1; continue
        if lang not in models: models[lang]=W2V(ISO[lang])
        m=models[lang]; lp=m(np.pad(a,4000)); line=f'{f} [{len(a)/16000:.1f}s]: {m.greedy(lp)}'
        if args.expect:
            ids=m.ids(args.expect); line+=f'  | score {m.ctc(lp,ids)/max(len(ids),1):.2f}'
        print(line,flush=True)
    return bad
if __name__=='__main__': sys.exit(main())
