"""Start both local processes. The built web UI is served by Spring Boot."""
import os, sys, subprocess, socket, secrets, time, urllib.request
from contextlib import contextmanager
from pathlib import Path

ROOT=Path(__file__).resolve().parents[1]
DEPS=ROOT/'.local/python'
if DEPS.exists():sys.path.insert(0,str(DEPS))
def ready(url,proc):
    for _ in range(200):
        if proc.poll() is not None:raise RuntimeError('Process exited early: '+url)
        try:
            with urllib.request.urlopen(url,timeout=2) as r:
                if r.status==200:return
        except OSError:time.sleep(.3)
    raise RuntimeError('Timed out: '+url)
def stop(p):
    if p.poll() is None:
        p.terminate()
        try:p.wait(6)
        except subprocess.TimeoutExpired:p.kill();p.wait()

@contextmanager
def services(web=8080,ai=8000,testing=False):
    jar=ROOT/'backend/target/study-0.1.0-local.jar'
    if not jar.is_file():raise RuntimeError('Build frontend and backend first. See README.md')
    env=dict(os.environ)
    env.update(SERVICE_TOKEN=secrets.token_urlsafe(32),PORT=str(web),AI_URL=f'http://127.0.0.1:{ai}/internal/ai',
        PYTHONIOENCODING='utf8',OPENBLAS_NUM_THREADS='1',STUDY_DATA=str(ROOT/'data'))
    if DEPS.exists():env['PYTHONPATH']=str(DEPS)
    if testing:
        for name in ('DB_URL','DB_USER','DB_PASSWORD','LLM_CHAT_URL','LLM_KEY','LLM_MODEL','LOCAL_SENTENCE_MODEL'):
            env.pop(name,None)
        env['SPRING_DATASOURCE_URL']='jdbc:h2:mem:qa;MODE=MySQL;DATABASE_TO_LOWER=TRUE;DB_CLOSE_DELAY=-1'
    for port in (web,ai):
        with socket.socket() as s:s.bind(('127.0.0.1',port))
    java=str(Path(env['JAVA_HOME'])/'bin'/('java.exe' if os.name=='nt' else 'java')) if env.get('JAVA_HOME') else 'java'
    flags=getattr(subprocess,'CREATE_NO_WINDOW',0)
    procs=[]
    (ROOT/'.run').mkdir(exist_ok=True)
    host='http://127.0.0.1:'+str(web)
    try:
        for name,cmd,cwd,url in [
            ('ai',[sys.executable,'-m','uvicorn','main:app','--host','127.0.0.1','--port',str(ai)],'ai',f'http://127.0.0.1:{ai}/health'),
            ('web',[java,'-Dfile.encoding=UTF-8','-jar',str(jar)],'backend',host+'/api/health')]:
            with (ROOT/'.run'/f'{name}-{web}.log').open('wb') as log:
                p=subprocess.Popen(cmd,cwd=ROOT/cwd,env=env,creationflags=flags,stdout=log,stderr=subprocess.STDOUT)
            procs.append(p)
            ready(url,p)
        yield host,procs
    finally:
        for proc in reversed(procs):stop(proc)

if __name__=='__main__':
    try:
        with services() as (host,procs):
            print('知径学习已启动',host,'  Ctrl+C 退出',flush=True)
            while all(p.poll() is None for p in procs):time.sleep(1)
    except KeyboardInterrupt:pass
