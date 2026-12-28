"""Deterministic small-corpus recommendation and evidence retrieval."""
from collections import Counter, defaultdict
from datetime import datetime, timezone
from pathlib import Path
import math, json, os, re
import numpy as np

DATA = Path(__file__).resolve().parents[1]/'data'
def read(name):
    return json.loads((DATA/name).read_text(encoding='utf-8'))
def events():
    with (DATA/'events.jsonl').open(encoding='utf8') as f:
        for l in f:
            yield json.loads(l)

def unit(v):
    norm=np.linalg.norm(v,axis=-1,keepdims=True)
    return v/np.maximum(norm,1e-10)

def grams(s):
    s=re.sub(r'[^a-z0-9\u4e00-\u9fff]+','',s.lower())
    for a,b in [('服务端','后端'),('先进先出','队列'),('后进先出','栈'),('乐观并发','乐观锁'),('哈希表','hashmap'),('折半','二分'),('检索','查找')]:
        s=s.replace(a,b)
    return Counter(s[i:i+2] for i in range(len(s)-1))

class Encoder:
    def __init__(self,corpus):
        self.model=None
        self.label='中文二元组 TF-IDF'
        if os.getenv('LOCAL_SENTENCE_MODEL'):
            from sentence_transformers import SentenceTransformer
            path=Path(os.environ['LOCAL_SENTENCE_MODEL']).resolve(strict=True)
            self.model=SentenceTransformer(str(path),local_files_only=True)
            self.label=path.name
        else:
            freq=Counter()
            for s in corpus:freq.update(grams(s).keys())
            self.vocab={t:(j,1+math.log((1+len(corpus))/(1+n))) for j,(t,n) in enumerate(freq.items())}
    def encode(self,texts):
        if self.model is not None:
            return self.model.encode(texts,normalize_embeddings=True)
        v=np.zeros((len(texts),len(self.vocab)),dtype=np.float32)
        for i,t in enumerate(texts):
            for key,count in grams(t).items():
                if key in self.vocab:
                    j,idf=self.vocab[key]
                    v[i,j]=(1+math.log(count))*idf
        return unit(v)

def aggregate(rows,cutoff):
    by_resource=defaultdict(dict); seen=set()
    for e in sorted(rows,key=lambda x:(x['at'],x.get('id',''))):
        timestamp=datetime.fromisoformat(e['at'])
        key=e.get('id')
        if timestamp>=cutoff or (key and key in seen):continue
        if key:seen.add(key)
        group=by_resource[e['resourceId']]
        kind=e['type']
        if kind in ('UNLIKE','UNFAVORITE'):
            group.pop(kind[2:],None)
        elif kind in ('LIKE','FAVORITE','COMPLETE','VIEW','PLAY','RATE'):
            group[kind]=(timestamp,e.get('value',1))
    scores={};excluded=set()
    for rid,g in by_resource.items():
        if not g:continue
        rate=g.get('RATE',(None,3))[1]
        if rate<3:excluded.add(rid);continue
        if 'COMPLETE' in g:excluded.add(rid)
        raw=sum({'VIEW':1,'PLAY':2,'LIKE':3,'FAVORITE':4,'COMPLETE':5,'RATE':{4:3,5:5}.get(rate,0)}[k] for k in g)
        days=(cutoff-max(t for t,_ in g.values())).total_seconds()/86400
        if raw:scores[rid]=min(raw,10)*2**(-days/30)
    return scores,excluded

class Engine:
    def __init__(self,resources,train,cutoff):
        self.items=resources
        self.ids=[r['id'] for r in resources]
        self.index={rid:i for i,rid in enumerate(self.ids)}
        self.tags=sorted(set(t for r in resources for t in r['tags']))
        self.features=np.array([[int(t in r['tags']) for t in self.tags] for r in resources],dtype=float)
        self.content=unit(self.features)
        self.tag_count=np.maximum(self.features.sum(1),1)
        self.numeric_ids=np.array(self.ids,int)
        self.tag_index={t:i for i,t in enumerate(self.tags)}
        texts=[r['title']+' '+r['description'] for r in resources]
        self.enc=Encoder(texts)
        self.docs=self.enc.encode(texts)
        by=defaultdict(list)
        for e in train:by[e['userKey']].append(e)
        matrix=np.zeros((len(self.ids),len(by)))
        for j,rows in enumerate(by.values()):
            for key in aggregate(rows,cutoff)[0]:
                if key in self.index:matrix[self.index[key],j]=1
        self.pop=matrix.sum(axis=1)
        users=unit(matrix)
        self.cf=users@users.T
        np.fill_diagonal(self.cf,0)

    def routes(self,rows,cutoff,interests=None,goal='',exclude=()):
        history,blocked=aggregate(rows,cutoff)
        blocked.update(exclude)
        eligible=np.array([k not in blocked for k in self.ids])
        w=np.array([history.get(k,0) for k in self.ids],float)
        manual=unit(np.array([(interests or {}).get(tag,0) for tag in self.tags],float))
        active=np.flatnonzero(w)
        learned=unit((w[active]/self.tag_count[active])@self.features[active])
        profile=unit(.35*manual+.65*learned)
        text=self.enc.encode([goal])[0] if goal.strip() else unit(w[active]@self.docs[active])
        scores=np.column_stack((self.cf[:,active]@w[active]/max(w.sum(),1e-10),self.content@profile,self.docs@text))
        scores[~eligible]=0
        scores=np.maximum(scores,0)
        return scores/np.maximum(scores.max(0),1e-10),eligible,profile

    def rank(self,routes,weights,k=10):
        scores,valid,profile=routes
        a=np.array(weights,float)
        if a.shape!=(3,) or np.any(a<0) or not np.isfinite(a).all():raise ValueError('invalid weights')
        a*=scores.max(0)>0
        a/=max(a.sum(),1e-10)
        total=scores@a
        # Prefer popular items for unscored slots, then the numeric item ID.
        order=np.lexsort((self.numeric_ids,-np.where(total>0,0,self.pop),-total))
        out=[]
        for idx in order[valid[order]][:k]:
            r=self.items[idx]
            best=int(np.argmax(scores[idx]*a))
            tag=max(r['tags'],key=lambda t:profile[self.tag_index[t]])
            why=['与近期学习记录相关','匹配兴趣 · '+tag,'与学习目标或历史内容相近'][best] if total[idx]>0 else '按样本热度补充'
            out.append(dict(resourceId=r['id'],resourceRevision=r['revision'],score=round(float(total[idx]),6),
                scores=dict(zip(('cf','content','semantic'),scores[idx].round(6).tolist())),reason=why,
                effectiveWeights=a.round(6).tolist()))
        return out

class Knowledge:
    def __init__(self,docs):
        self.rows=[dict(documentId=d['id'],revision=d['revision'],title=d['title'],chunkIndex=i,content=t)
                   for d in docs for i,t in enumerate(d['chunks'])]
        corpus=[r['title']+' '+r['content'] for r in self.rows]
        self.enc=Encoder(corpus)
        self.v=self.enc.encode(corpus)
    def search(self,query,allow,k=5,threshold=.12):
        clean=re.sub(r'如何|为什么|什么|怎样|能否|请问|有哪些|怎么|是否|可以|需要|一个|的|吗|了|呢|是','',query)
        if not clean.strip():return []
        q=self.enc.encode([clean])[0]
        score=self.v@q
        hits=[]
        for i in np.argsort(-score,kind='stable'):
            r=self.rows[i]
            if score[i]>=threshold and (r['documentId'],r['revision']) in allow:
                hits.append(dict(r,score=round(float(score[i]),6)))
        return hits[:k]
