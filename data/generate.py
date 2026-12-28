"""Regenerate the isolated, entirely synthetic learning corpus."""
import hashlib, json, random
from pathlib import Path
from datetime import datetime, timedelta, timezone

ROOT = Path(__file__).resolve().parent
SEED = 451080
STEPS = [
    ('概念卡','用自己的话解释核心概念，给出一个能观察到的例子。'),
    ('条件辨析','列出结论依赖的两个条件，分别去掉一个，判断结论是否仍然成立。'),
    ('反例推演','设计一个使直觉答案失效的最小输入，展示推演步骤。'),
    ('流程图','把关键步骤画成流程图，每条分支注明触发条件。'),
    ('手工跟踪','准备三组输入，逐步填表记录状态和输出。'),
    ('小型实现','写出最小可运行实现，注明输入、输出和一个断言。'),
    ('边界测试','构造空值、重复和极端规模输入，比较预期与实际结果。'),
    ('错误定位','故意破坏一个关键条件，记录现象、定位过程和修复方式。'),
    ('方案比较','给出两种可行实现，从正确性、时间和空间成本比较。'),
    ('用例评审','评审同学的测试清单，补一项最容易遗漏的验证。'),
    ('性能观察','固定环境，逐步增加样本量，记录耗时及误差来源。'),
    ('需求变更','把数据规模扩大十倍，写出需调整的步骤与保持不变的约束。'),
    ('综合实践','设计一个可重复的实验，保留输入、日志及结论。'),
    ('口头答辩','用两分钟向同学解释选择依据，并回答一个反例追问。'),
    ('迁移练习','将同一原理迁移至图书借阅场景，解释适用条件和限制。')]
def save(name, obj):
    (ROOT/name).write_bytes((json.dumps(obj, ensure_ascii=False, indent=2)+'\n').encode())
def build():
    rng = random.Random(SEED)
    docs, resources, qa, events = [], [], [], []
    (ROOT/'knowledge').mkdir(exist_ok=True)
    for i,line in enumerate((ROOT/'topics.tsv').read_text(encoding='utf8').splitlines()):
        cat,tag,name,q,a,q2,b,case,check=line.split('\t')
        did=f'kb-{i+1:02}'
        chunks=[a,b,case+'。请'+check+'。']
        doc=dict(id=did,title=name,category=cat,chunks=chunks,revision='1')
        docs.append(doc)
        (ROOT/'knowledge'/f'{did}.md').write_bytes(
            f'# {name}\n\n## 原理\n\n{a}\n\n## 常见疑问\n\n{b}\n\n## 实践\n\n{chunks[2]}\n'.encode())
        for n,question in enumerate([q,q2]):
            qa.append(dict(question=question,answer=chunks[n],documentId=did,chunkIndex=n))
        for j,(step,task) in enumerate(STEPS):
            resources.append(dict(id=str(1001+len(resources)),title=name+' · '+step,
                category=cat,tags=[cat,tag,name,step],difficulty=1+j//5,duration=10+5*(j%5)+10*(j//5),
                resourceType='EXERCISE',documentId=did,description=case+'。'+task+'验收时'+check+'。',
                revision='1',source='ORIGINAL_TEMPLATE'))
    for q in ['月球半径是多少','如何申请护照','如何培育番茄','如何修理自行车','如何给吉他调弦','中国画的留白手法有哪些','如何制作面包','如何阅读五线谱','哪种茶适合冷泡','如何辨别云的种类']:
        qa.append(dict(question=q,answer=None,documentId=None,chunkIndex=None))
    start=datetime(2026,9,1,tzinfo=timezone.utc)
    for uid in range(200):
        main,side=rng.sample(range(4),2)
        favorite=rng.choice(range(5))
        for day in range(40):
            group=rng.choices([main,side,rng.randrange(4)],weights=[58 if day<30 else 43,22 if day<30 else 37,20])[0]
            topic=favorite if rng.random()<.38 else rng.randrange(5)
            rid=str(1001+group*75+topic*15+rng.randrange(15))
            at=start+timedelta(days=day,minutes=rng.randrange(1440))
            kind=rng.choices(['VIEW','LIKE','FAVORITE','RATE','COMPLETE'],[34,16,19,13,18])[0]
            events.append(dict(id=f'{uid:03}-{day:02}',userKey=f'sim-{uid:03}',resourceId=rid,
                type=kind,value=rng.randint(1,5) if kind=='RATE' else 1,at=at.isoformat(),source='SIMULATED'))
    events.sort(key=lambda e:(e['at'],e['id']))
    save('resources.json',resources);save('knowledge.json',docs);save('qa.json',qa)
    (ROOT/'events.jsonl').write_bytes(''.join(json.dumps(e)+'\n' for e in events).encode())
    files=['resources.json','knowledge.json','qa.json','events.jsonl','topics.tsv']
    save('manifest.json',dict(seed=SEED,source='SIMULATED',resources=len(resources),users=200,events=len(events),
        documents=len(docs),questions=len(qa),trainEnd='2026-10-01',testStart='2026-10-06',
        sha256={f:hashlib.sha256((ROOT/f).read_bytes()).hexdigest() for f in files}))
if __name__=='__main__':build()
