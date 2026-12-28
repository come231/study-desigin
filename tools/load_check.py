"""Local-only short load test. Does not connect to a configured external DB or LLM."""
from run import ROOT, services
from concurrent.futures import ThreadPoolExecutor
from threading import Barrier
import math,time,json,httpx,platform

def measure(client,path,workers=50,cycles=5):
    start_gate=Barrier(workers+1,timeout=25)
    def loop(_):
        start_gate.wait()
        output=[]
        for i in range(cycles):
            before=time.perf_counter()
            try:
                r=client.get(path)
                data=r.json()
                if r.status_code!=200 or data.get('code')!=0:status='error'
                elif data['data'].get('degraded',False):status='degraded'
                else:status='normal'
            except (httpx.HTTPError,ValueError):status='error'
            output.append((status,(time.perf_counter()-before)*1000))
        return output
    with ThreadPoolExecutor(max_workers=workers) as pool:
        jobs=[pool.submit(loop,i) for i in range(workers)]
        start_gate.wait();start=time.perf_counter()
        rows=[pair for job in jobs for pair in job.result()]
        elapsed=time.perf_counter()-start
    def summary(name):
        times=sorted(v for k,v in rows if k==name)
        return {'n':len(times),'p95ms':round(times[math.ceil(.95*len(times))-1],2) if times else None}
    return dict(path=path,concurrency=workers,requests=len(rows),seconds=round(elapsed,3),
        requestsPerSecond=round(len(rows)/elapsed,1),normal=summary('normal'),degraded=summary('degraded'),
        errors=summary('error'),errorRate=summary('error')['n']/len(rows))
if __name__=='__main__':
    with services(18187,18188,True) as (host,_),httpx.Client(base_url=host+'/api/',timeout=15,
        limits=httpx.Limits(max_connections=60,max_keepalive_connections=55),trust_env=False) as c:
        login=c.post('auth/login',json={'username':'student','password':'student123'}).json()['data']
        c.headers.update({'Authorization':'Bearer '+login['token']})
        res=[]; warmed=[]
        for path in ['workspace','recommendations']:
            for i in range(8):c.get(path).raise_for_status()
            result=measure(c,path)
            res.append(result);print(result,flush=True)
            steady=measure(c,path,cycles=20)
            warmed.append(steady);print(steady,flush=True)
        report={'database':'isolated H2','OS':platform.system(),'client':'httpx, 50 threads, one user, 8 warm-up requests per endpoint','data':'300 exercises, 8000 synthetic events, no external model','results':res,'repeat':warmed}
        (ROOT/'reports/load.json').write_text(json.dumps(report,indent=2),encoding='utf8')
