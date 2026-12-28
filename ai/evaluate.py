"""Reproduce the baseline report from immutable local inputs."""
import json,hashlib
from collections import defaultdict
from datetime import datetime,timezone
from engine import DATA, Engine, Knowledge, events, read, aggregate, math

def measure(ids,truth,k=10):
    flags=[int(v in truth) for v in ids[:k]]
    p=sum(flags)/k;r=sum(flags)/len(truth)
    gain=sum(v/math.log2(i+2) for i,v in enumerate(flags))
    ideal=sum(1/math.log2(i+2) for i in range(min(len(truth),k)))
    return (p,r,2*p*r/(p+r) if p+r else 0,gain/ideal)

def run():
    meta=read('manifest.json')
    for f,sha in meta['sha256'].items():
        if hashlib.sha256((DATA/f).read_bytes()).hexdigest()!=sha:raise ValueError('digest mismatch: '+f)
    end=datetime.fromisoformat(meta['trainEnd']).replace(tzinfo=timezone.utc)
    train=[];by=defaultdict(list);test=defaultdict(list)
    for e in events():
        if e['at'][:10]<meta['trainEnd']:by[e['userKey']].append(e);train.append(e)
        if e['at'][:10]>=meta['testStart']:test[e['userKey']].append(e)
    items=read('resources.json')
    model=Engine(items,train,end)
    groups={'热门':[0,0,0],'ItemCF':[1,0,0],'标签内容':[0,1,0],'文本向量':[0,0,1],'混合':[.4,.3,.3]}
    scores=defaultdict(list);coverage=defaultdict(set)
    for u,rows in by.items():
        past={x['resourceId'] for x in rows}
        truth=set(aggregate(test[u],datetime(2026,10,11,tzinfo=timezone.utc))[0])-past
        if not truth:continue
        routes=model.routes(rows,end,exclude=past)
        for name,w in groups.items():
            ids=[i['resourceId'] for i in model.rank(routes,w)]
            scores[name].append(measure(ids,truth))
            coverage[name].update(ids)
    rows=[]
    for name in groups:
        vals=[round(sum(v)/len(v),6) for v in zip(*scores[name])]
        rows.append(dict(name=name,**dict(zip(['precision','recall','f1','ndcg'],vals)),coverage=round(len(coverage[name])/len(items),6)))
    docs=read('knowledge.json');kb=Knowledge(docs)
    allow={(d['id'],d['revision']) for d in docs}
    top1=top5=reject=positive=negative=0
    evidence=[]
    for q in read('qa.json'):
        hits=kb.search(q['question'],allow)
        keys=[(r['documentId'],r['chunkIndex']) for r in hits]
        target=(q['documentId'],q['chunkIndex'])
        if q['documentId']:
            positive+=1;top1+=target in keys[:1];top5+=target in keys
        else:negative+=1;reject+=not keys
        evidence.append(dict(query=q['question'],target=target,hits=keys))
    report=dict(users=len(scores['混合']),seed=meta['seed'],encoder=model.enc.label,source=meta['source'],
        eventDigest=meta['sha256']['events.jsonl'],cutoff=meta['trainEnd'],testStart=meta['testStart'],rows=rows,
        retrieval=dict(top1=top1,top5=top5,positive=positive,rejected=reject,negative=negative,threshold=.12))
    dest=DATA.parent/'reports';dest.mkdir(exist_ok=True)
    for f,o in [('metrics',report),('retrieval',evidence)]:
        (dest/(f+'.json')).write_bytes((json.dumps(o,ensure_ascii=False,indent=2)+'\n').encode())
    table='\n'.join('| '+r['name']+' | '+' | '.join(f"{r[k]:.2%}" for k in ['precision','recall','f1','ndcg','coverage'])+' |' for r in rows)
    md=f"""# 离线实验记录

数据为脚本生成的模拟交互，种子 {meta['seed']}。训练 {len(train)} 条。测试时有有效新目标的用户 {report['users']} 人。模型输入为 {model.enc.label}，未使用大模型生成答案。

| 方法 | P@10 | R@10 | F1@10 | NDCG@10 | 覆盖率 |
|---|---:|---:|---:|---:|---:|
{table}

知识库有依据的 {positive} 题中，首项精确命中文档及片段 {top1} 题，前五命中 {top5} 题。库外 {negative} 题中，无命中 {reject} 题。相似度阈值为 0.12。失配可在 [逐题记录](retrieval.json) 中复核。这些指标只衡量证据召回，不能说明生成回答的忠实度。

运行命令为 `python ai/evaluate.py`。固定权重未按测试集调节。生成器主题偏好、模板重复、随机探索与短测试窗口都影响结果。不得把本次结果当作真实用户试验或预设混合推荐最佳。模型或数据改变后重新运行并另存报告，重新构建前端以更新静态展示。
"""
    (dest/'实验记录.md').write_bytes(md.encode())
    return report
if __name__=='__main__':print(json.dumps(run(),ensure_ascii=False,indent=2))
