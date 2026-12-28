"""Isolated linked API, offline prototype and browser acceptance tests. No external provider."""
from run import ROOT, services, stop
import uuid, json, time, statistics, concurrent.futures
import httpx
from playwright.sync_api import sync_playwright,expect

checks=[]
def check(condition,label):
    if not condition:raise AssertionError(label)
    checks.append(label);print('PASS',label,flush=True)

def browser(host):
    with sync_playwright() as pw:
        br=pw.chromium.launch(channel='msedge',headless=True)
        try:
            p=br.new_page(viewport={'width':1380,'height':880})
            p.set_default_timeout(6500)
            errors=[]
            p.on('pageerror',lambda e:errors.append(str(e)))
            p.goto((ROOT/'prototype/知径学习-交互版.html').as_uri(),wait_until='networkidle')
            p.screenshot(path=str(ROOT/'reports/首页预览.png'))
            def btn(name):return p.get_by_role('button',name=name,exact=True).first
            btn('开始学习').click()
            btn('完成打卡').click()
            btn('关闭').click()
            expect(p.locator('progress')).to_have_attribute('value','50')
            p.reload(wait_until='networkidle')
            expect(p.locator('progress')).to_have_attribute('value','50')
            check(True,'离线原型打卡及刷新持久化')
            btn('资源库').click();p.get_by_label('搜索资源').fill('背包问题')
            expect(p.locator('article')).to_have_count(8)
            btn('加载更多练习').click()
            expect(p.locator('article')).to_have_count(15)
            check(True,'资源搜索与分页')
            for role,heading in [('teacher','教学资源'),('admin','算法评测'),('student','今日学习')]:
                p.get_by_label('演示角色').select_option(role)
                expect(p.locator('h1')).to_have_text(heading)
            check(True,'离线三角色视图')
            p.set_viewport_size({'width':390,'height':844})
            check(p.evaluate('document.documentElement.scrollWidth<=innerWidth'),'移动端首页无横向溢出')
            p.screenshot(path=str(ROOT/'reports/移动端预览.png'))
            p.set_viewport_size({'width':1366,'height':800})
            p.goto(host,wait_until='networkidle')
            p.get_by_label('密码').fill('student123');btn('登录').click()
            expect(p.locator('h1')).to_have_text('今日学习')
            btn('学习助手').click();btn('联合索引的最左前缀指什么？').click()
            expect(p.locator('.answer .link')).to_be_visible()
            p.locator('.answer .link').click()
            expect(p.locator('.overlay')).to_contain_text('联合索引')
            p.locator('.overlay button').click()
            check(not errors,'在线登录、检索与引用原文')
        finally:br.close()

def run():
    with services(18183,18184,True) as (host,processes),httpx.Client(base_url=host+'/api/',timeout=10,trust_env=False) as client:
        def call(method,path,t='',body=None,status=200):
            r=client.request(method,path,json=body,headers={'Authorization':'Bearer '+t} if t else {})
            if r.status_code!=status:raise AssertionError((path,r.status_code,r.text[:250]))
            return r.json().get('data')
        def login(name):return call('POST','auth/login',body={'username':name,'password':name+'123'})['token']
        def act(t,op,id,key=None,status=200):
            return call('POST','workspace/actions',t,{'op':op,'id':id,'key':key or str(uuid.uuid4())},status)
        student,teacher,admin=map(login,['student','teacher','admin'])
        call('GET','workspace',status=401)
        call('PUT','admin/weights',student,{'weights':[30,30,40]},403)
        act(student,'publish','1001',status=403)
        check(True,'三角色认证与越权拒绝')
        call('GET','recommendations',student)
        r=call('GET','recommendations',student)
        check(not r['degraded'] and len(r['list'])==10 and 'scores' in r['list'][0],'Java 调用 Python 推荐并返回十项')
        call('PUT','user/profile',student,{'goal':'','interests':['算法']},400)
        call('PUT','user/profile',student,{'goal':'背包问题','interests':['算法','动态规划','查找']})
        alt=call('GET','recommendations',student)
        check(alt['list'][0]['resourceId']!=r['list'][0]['resourceId'] and not alt['degraded'],'同一账号修改兴趣与目标后首选资源改变')
        registration={'username':'learner7','nickname':'试学者','password':'tmp_demo_123','profile':{'goal':'计算属性','interests':['前端','Vue','组件通信']}}
        call('POST','auth/register',body=registration)
        call('POST','auth/register',body=registration,status=409)
        new=call('POST','auth/login',body={'username':'learner7','password':'tmp_demo_123'})['token']
        cold=call('GET','recommendations',new)
        check(not cold['degraded'] and cold['list'][0]['resourceId']!=alt['list'][0]['resourceId'] and not call('GET','workspace',new)['history'],'新用户冷启动与不同账号隔离')
        first,second=[x['resourceId'] for x in r['list'][:2]]
        for _ in range(2):act(student,'favorite',first,'same-request')
        check(call('GET','workspace',student)['favorites']==[first],'重复收藏请求只生效一次')
        act(student,'task',first)
        act(student,'finish',first);act(student,'finish',first)
        check(call('GET','workspace',student)['done']==[first],'打卡与重复提交')
        act(student,'hide','1001');act(teacher,'publish',second if second!='1001' else '1002')
        off=second if second!='1001' else '1002'
        def filtered(r):return not {x['resourceId'] for x in r['list']}.intersection({'1001',off,first})
        check(filtered(call('GET','recommendations',student)),'正常推荐过滤完成、屏蔽、下架项')
        call('PUT','admin/weights',admin,{'weights':[1,2,3]},400)
        c=call('PUT','admin/weights',admin,{'weights':[20,50,30]})
        check(call('GET','recommendations',student)['configVersion']==c['version'],'权重校验及下一次请求读取新版本')
        d=call('POST','ai/chat',student,{'message':'联合索引的最左前缀指什么？'})
        check(d['documentId']=='kb-06' and d['mode']=='本地资料摘录','原文定位与无密钥降级')
        check('documentId' not in call('POST','ai/chat',student,{'message':'月球半径是多少'}),'无依据时不生成引用')
        browser(host)
        def perf(i):
            start=time.perf_counter()
            data=call('GET','recommendations',student)
            return round((time.perf_counter()-start)*1000,2),data['degraded']
        with concurrent.futures.ThreadPoolExecutor(max_workers=5) as pool:
            runs=list(pool.map(perf,range(40)))
        normal=sorted(ms for ms,d in runs if not d)
        perfdata=dict(requests=len(runs),concurrency=5,normal=len(normal),degraded=len(runs)-len(normal),normalP95ms=normal[math.ceil(.95*len(normal))-1] if normal else None)
        stop(processes[0]);r=call('GET','recommendations',student)
        check(r['degraded'] and filtered(r) and len(r['list'])==10,'停止 Python 后仍能返回过滤后的候选')
        call('POST','auth/logout',student,{})
        call('GET','workspace',student,status=401)
        check(True,'退出后凭证失效')
        (ROOT/'reports/stack.json').write_text(json.dumps(dict(checks=checks,performance=perfdata),ensure_ascii=False,indent=2),encoding='utf8')
        print(perfdata)
if __name__=='__main__':
    import math
    run()
