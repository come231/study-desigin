<script setup>
import {ref,computed,watch,nextTick,onMounted} from 'vue'
import {BookOpen,Compass,LibraryBig,CalendarDays,Bookmark,ChartNoAxesColumn,MessagesSquare,ArrowRight,Check,X,Search,Database,CodeXml,Braces,Network,SlidersHorizontal,LogOut,ChevronRight,PanelTop,Plus,RotateCcw,GraduationCap,FileText} from 'lucide-vue-next'
import StudyArt from './StudyArt.vue'
import catalog from '../data/resources.json'
import docs from '../data/knowledge.json'
import results from '../reports/metrics.json'
const offline=location.protocol==='file:'||new URLSearchParams(location.search).has('demo')
const users={student:'学习者',teacher:'教师',admin:'管理员'}
const sections={student:[['今日学习',Compass],['资源库',LibraryBig],['学习助手',MessagesSquare],['学习计划',CalendarDays],['我的收藏',Bookmark],['学习足迹',ChartNoAxesColumn],['学习画像',GraduationCap]],teacher:[['教学资源',LibraryBig],['知识库',FileText]],admin:[['算法评测',ChartNoAxesColumn],['推荐配置',SlidersHorizontal]]}
const cats=['全部','Java','数据库','算法','前端']
const icons={'Java':Braces,'数据库':Database,'算法':Network,'前端':CodeXml}
const role=ref('student'),page=ref('今日学习'),nav=computed(()=>sections[role.value]),name=ref('student'),pwd=ref(''),token=ref(''),ready=ref(false),busy=ref(false)
const account=ref('杨同学'),q=ref(''),cat=ref('全部'),limit=ref(8),detail=ref(null),dialog=ref(null),notice=ref(''),rec=ref([]),degraded=ref(false)
const state=ref({favorites:[],hidden:[],history:[],done:[],tasks:[],unpublished:[],weights:[40,30,30]})
const topics=['Java','数据库','算法','前端','集合框架','并发编程','事务','索引','动态规划','查找','Vue','组件通信']
const profile=ref({goal:'',interests:[]}),registering=ref(false),nickname=ref('')
function editProfile(){profile.value=JSON.parse(JSON.stringify(state.value.profile||{goal:'Java 数据库与索引',interests:['Java','数据库','索引']}))}
async function updateProfile(){
 if(profile.value.interests.length<3)return toast('至少选择 3 项兴趣')
 try{
 if(!offline)await api('/user/profile',profile.value,'PUT')
 state.value.profile=JSON.parse(JSON.stringify(profile.value));save();await refresh();toast('兴趣已保存，首页推荐已更新')
 }catch(e){toast(e.message)}
}
const question=ref(''),answer=ref(null),source=ref(null),reading=ref(null),pending=ref(false),weights=ref([40,30,30]),goal=ref(''),minutes=ref(30)
const find=id=>catalog.find(x=>x.id===String(id)),doc=id=>docs.find(x=>x.id===id)
const featured=computed(()=>tasks.value.find(x=>!state.value.done.includes(x.id)&&!state.value.hidden.includes(x.id))||list.value[0])
const tasks=computed(()=>state.value.tasks.map(find).filter(t=>t&&!state.value.unpublished.includes(t.id)))
const progress=computed(()=>tasks.value.length?Math.round(100*state.value.done.filter(id=>state.value.tasks.includes(id)).length/tasks.value.length):0)
const pct=computed(()=>weights.value.reduce((a,b)=>a+Number(b),0))
let timer
function toast(s){notice.value=s;clearTimeout(timer);timer=setTimeout(()=>notice.value='',3200)}
async function api(path,data,method){
 const res=await fetch('/api'+path,{method:method||(data?'POST':'GET'),headers:{'Content-Type':'application/json',Authorization:'Bearer '+token.value},body:data?JSON.stringify(data):undefined})
 const body=await res.json()
 if(res.status===401&&token.value)logout()
 if(!res.ok||body.code!==0)throw Error(body.message||'请求失败，请重试')
 return body.data
}
function demoLogin(r){
 const saved=JSON.parse(localStorage.getItem('zhijing-v1')||'null')
 state.value=saved||{favorites:['1001','1106'],hidden:[],history:[],tasks:['1076','1077','1081','1091'],done:['1076'],unpublished:[],weights:[40,30,30]}
 editProfile();weights.value=[...state.value.weights];account.value={student:'杨同学',teacher:'王老师',admin:'管理员'}[r]
 role.value=r;page.value=nav.value[0][0];ready.value=true
}
function save(){if(offline)localStorage.setItem('zhijing-v1',JSON.stringify(state.value))}
async function login(){
 if(busy.value)return
 busy.value=true
 try{
  if(registering.value){
   if(profile.value.interests.length<3)return toast('至少选择 3 项兴趣')
   await api('/auth/register',{username:name.value,password:pwd.value,nickname:nickname.value,profile:profile.value})
   registering.value=false
  }
  const s=await api('/auth/login',{username:name.value,password:pwd.value})
  token.value=s.token;role.value=s.role.toLowerCase();account.value=s.nickname
  page.value=nav.value[0][0];pwd.value='';await refresh();editProfile();ready.value=true
 }catch(e){toast(e.message)}finally{busy.value=false}
}
function logout(){const old=token.value;token.value='';if(!offline&&old)fetch('/api/auth/logout',{method:'POST',headers:{Authorization:'Bearer '+old}}).catch(()=>{});ready.value=false;answer.value=null;detail.value=null;rec.value=[];source.value=null;reading.value=null;goal.value='';question.value='';pwd.value=''}
async function refresh(){
 if(offline)return
 state.value=await api('/workspace')
 weights.value=[...state.value.weights]
 if(role.value==='student'){
 const d=await api('/recommendations');rec.value=d.list;degraded.value=d.degraded
 }
}
function go(p){if(p==='学习画像')editProfile();page.value=p;q.value='';cat.value='全部';limit.value=8;window.scrollTo(0,0)}
watch([q,cat],()=>limit.value=8)
const visible=computed(()=>catalog.filter(r=>!state.value.unpublished.includes(r.id)))
const home=computed(()=>{
 if(offline&&state.value.profile){
   const score=r=>r.tags.filter(t=>state.value.profile.interests.includes(t)).length
   return visible.value.filter(r=>!state.value.hidden.includes(r.id)&&!state.value.done.includes(r.id)).sort((a,b)=>score(b)-score(a)).slice(0,10)
 }
 const pick=offline?['1076','1001','1151','1231','1091','1046','1181','1256','1106','1016','1136','1166','1226','1271']:rec.value.map(x=>x.resourceId)
 return pick.map(find).filter(r=>r&&!state.value.hidden.includes(r.id)&&visible.value.includes(r))
})
const list=computed(()=>{
 let items=visible.value
 if(page.value==='今日学习')items=home.value
 if(page.value==='我的收藏')items=items.filter(x=>state.value.favorites.includes(x.id))
 if(page.value==='学习足迹')items=state.value.history.map(find).filter(x=>items.includes(x))
 if(role.value==='teacher')items=catalog
 return items.filter(r=>(cat.value==='全部'||r.category===cat.value)&&[r.title,r.description,...r.tags].join(' ').toLowerCase().includes(q.value.trim().toLowerCase()))
})
const reason=r=>rec.value.find(v=>v.resourceId===r.id)?.reason||'主题练习 · '+r.tags[1]
async function change(op,id){
 if(pending.value)return
 pending.value=true
 try{
  if(!offline){await api('/workspace/actions',{op,id,key:crypto.randomUUID()});await refresh()}
  else{
   let s=state.value
   if(op==='view')s.history=[id,...s.history.filter(x=>x!==id)].slice(0,50)
   else if(op==='finish'){if(!s.done.includes(id))s.done.push(id)}
   else {const key={favorite:'favorites',hide:'hidden',publish:'unpublished',task:'tasks'}[op]
   s[key]=s[key].includes(id)?s[key].filter(x=>x!==id):[...s[key],id];if(op==='task')s.done=s.done.filter(x=>x!==id)}
   save()
  }
  if(op==='hide')toast(state.value.hidden.includes(id)?'已从推荐中隐藏，可在学习足迹恢复':'已取消屏蔽')
  if(op==='finish')toast('已记录本次学习')
 }catch(e){toast(e.message)}finally{pending.value=false}
}
async function open(r){
 if(!r)return
 detail.value=r;await nextTick();if(!dialog.value.open)dialog.value.showModal()
 if(role.value==='student')await change('view',r.id)
}
function close(){dialog.value?.close();detail.value=null}
const suggestions=['联合索引的最左前缀指什么？','栈为什么适合括号匹配？','计算属性何时重新求值？']
async function ask(){
 if(!question.value.trim()||pending.value)return
 pending.value=true;answer.value=null;source.value=null
 try{
 if(offline){
 const s=question.value.trim().toLowerCase(),parts=[...s].slice(1).map((_,i)=>s.slice(i,i+2))
 const hits=docs.flatMap(d=>d.chunks.map((t,i)=>({documentId:d.id,i,t,n:parts.filter(p=>(d.title+t).toLowerCase().includes(p)).length}))).sort((a,b)=>b.n-a.n)
 const h=hits[0];answer.value=h.n>=Math.max(1,parts.length*.12)?{answer:h.t,documentId:h.documentId,mode:'本地资料摘录'}:{answer:'知识库中未找到相关依据，请尝试换一个知识点。'}
 }else answer.value=await api('/ai/chat',{message:question.value.trim()})
 source.value=doc(answer.value.documentId)
 }catch(e){toast(e.message)}finally{pending.value=false}
}
async function configure(){
 if(pct.value!==100)return toast('三项权重合计须为 100%')
 try{
 if(!offline)await api('/admin/weights',{weights:weights.value},'PUT')
 state.value.weights=[...weights.value];save();toast('已保存推荐权重')
 }catch(e){toast(e.message)}
}
async function plan(){
 if(!goal.value.trim()||minutes.value<10)return toast('请填写目标和至少 10 分钟的预算')
 const choices=visible.value.filter(r=>r.duration<=minutes.value&&!state.value.hidden.includes(r.id))
 const matched=choices.filter(r=>r.tags.some(t=>goal.value.toLowerCase().includes(t.toLowerCase())))
 if(!matched.length)return toast('请在目标中加入 Java、数据库、算法、前端或具体知识点')
 const chosen=[...new Map(matched.map(x=>[x.documentId,x])).values()].slice(0,3)
 for(const r of chosen)if(!state.value.tasks.includes(r.id))await change('task',r.id)
 toast('已按主题匹配练习，每项安排在不同学习日')
}
onMounted(()=>{if(offline)demoLogin('student')})
</script>
<template>
<div class="toast" v-if="notice" role="status">{{notice}}</div>
<div class="login" v-if="!ready">
 <section><StudyArt/><h1>知径学习</h1><p>从一个问题开始，走完今天的学习计划。</p></section>
 <form @submit.prevent="login"><h2>{{registering?'创建学习账号':'登录学习工作台'}}</h2><label v-if="registering">昵称<input required maxlength="30" v-model="nickname"></label><label>账号<input v-model="name" autocomplete="username" required></label><label>密码<input v-model="pwd" type="password" autocomplete="current-password" required></label><template v-if="registering"><small>账号使用 3 至 30 位字母、数字或下划线，密码至少 8 位。选择至少 3 个兴趣。</small><div class="choices"><label v-for="it in topics" :class="{chosen:profile.interests.includes(it)}"><input type="checkbox" :value="it" v-model="profile.interests">{{it}}</label></div></template>
 <button class="primary" :disabled="busy">{{registering?'注册并开始学习':'登录'}}</button><button type="button" class="link" @click="registering=!registering;name='';pwd='';nickname='';profile={goal:'',interests:[]}">{{registering?'返回登录':'创建学习账号'}}</button><small v-if="!registering">本地演示账号　student / student123</small></form>
</div>
<div v-else class="shell">
<aside>
 <div class="brand"><span><BookOpen :size="23"/></span>知径<span class="brandlight">学习</span></div>
 <div class="profile"><b>{{account.slice(0,1)}}</b><div>{{account}}<small>{{users[role]}}</small></div></div>
 <nav><button v-for="[title,icon] of nav" :key="title" :class="{active:page===title}" @click="go(title)"><component :is="icon" :size="19"/>{{title}}</button></nav>
 <div class="foot" v-if="offline"><small>交互原型 · 数据仅存本机</small><select aria-label="演示角色" :value="role" @change="demoLogin($event.target.value);go(nav[0][0])"><option v-for="(v,k) in users" :value="k">{{v}}视角</option></select></div>
 <button class="foot" v-else @click="logout"><LogOut :size="18"/>退出登录</button>
</aside>
<main>
 <header><h1>{{page}}</h1>
 <form v-if="['今日学习','资源库','我的收藏','学习足迹','教学资源'].includes(page)" class="search" @submit.prevent="page==='今日学习'&&(page='资源库')"><Search :size="17"/><input v-model="q" placeholder="搜索主题、课程或标签" aria-label="搜索资源"></form>
 </header>
 <section class="hero" v-if="page==='今日学习'&&featured&&!q">
  <div><span class="heroLabel"><GraduationCap :size="20"/>{{tasks.length&&progress<100?'接着上次的进度':'今天从这里开始'}}</span>
  <h2>{{featured.title}}</h2><p>{{featured.category}}　/　{{featured.tags[1]}}　 ·　预计 {{featured.duration}} 分钟</p>
  <button @click="open(featured)">开始学习 <ArrowRight :size="18"/></button></div><StudyArt/>
 </section>
 <div :class="{'columns':page==='今日学习'}" v-if="['今日学习','资源库','我的收藏','学习足迹','教学资源'].includes(page)">
 <section class="resources">
  <div v-if="page==='今日学习'" class="row"><h2>为你推荐</h2><button class="link" @click="go('资源库')">全部资源<ChevronRight :size="16"/></button></div>
  <p v-if="degraded&&page==='今日学习'" class="warning">推荐服务暂不可用，当前展示本地备选练习。</p>
  <div class="filters" v-if="page!=='今日学习'"><button v-for="c in cats" :class="{on:cat===c}" @click="cat=c">{{c}}</button><small>{{list.length}} 项</small></div>
  <div class="panel">
   <article v-for="r in list.slice(0,limit)" :key="r.id">
    <button class="res" @click="open(r)"><span class="glyph" :class="'c'+cats.indexOf(r.category)"><component :is="icons[r.category]" :size="25"/></span>
     <span><b>{{r.title}}</b><small>{{['','入门','进阶','挑战'][r.difficulty]}}　·　{{r.duration}} 分钟　·　{{page==='今日学习'?reason(r):r.category}}</small></span>
    </button>
    <button v-if="role==='teacher'" @click="change('publish',r.id)" class="link">{{state.unpublished.includes(r.id)?'上架':'下架'}}</button>
    <template v-else>
      <button v-if="page==='学习足迹'&&state.hidden.includes(r.id)" class="link" @click="change('hide',r.id)">恢复推荐</button>
      <button class="icon" :class="{marked:state.favorites.includes(r.id)}" :aria-label="state.favorites.includes(r.id)?'取消收藏':'收藏'" @click="change('favorite',r.id)"><Bookmark :size="19" :fill="state.favorites.includes(r.id)?'currentColor':'none'"/></button>
    </template>
   </article>
   <div class="empty" v-if="!list.length">暂时没有匹配的练习。<button class="link" @click="go(role==='student'?'资源库':'教学资源')">查看全部</button></div>
  </div><button v-if="limit<list.length" class="more" @click="limit+=12">加载更多练习</button>
 </section>
 <section v-if="page==='今日学习'" class="side">
  <div class="row"><h2>学习进度</h2><button class="link" @click="go('学习计划')">管理</button></div>
  <div class="panel pad"><strong>{{progress}}<span>%</span></strong><small>已完成 {{tasks.filter(t=>state.done.includes(t.id)).length}} / {{tasks.length}} 项任务</small>
  <progress :value="progress" max="100"></progress>
  <button v-for="t in tasks.slice(0,4)" class="todo" @click="open(t)"><span :class="{checked:state.done.includes(t.id)}"><Check v-if="state.done.includes(t.id)" :size="13"/></span>{{t.title}}</button>
  <button v-if="!tasks.length" class="link" @click="go('学习计划')">添加学习任务</button></div>
  <button class="askcard" @click="go('学习助手')"><MessagesSquare :size="24"/><b>问问学习助手</b><small>查找课程笔记中的依据</small><ArrowRight :size="18"/></button>
 </section></div>
 <section v-if="page==='学习画像'" class="panel pad">
 <h2>{{account}} 的兴趣与目标</h2><p>选取至少三个主题。首页会根据兴趣和学习记录调整推荐。</p><div class="choices"><label v-for="it in topics" :class="{chosen:profile.interests.includes(it)}"><input type="checkbox" :value="it" v-model="profile.interests">{{it}}</label></div>
 <form class="formline" @submit.prevent="updateProfile"><input v-model="profile.goal" maxlength="200" placeholder="写下希望掌握的知识或技能" aria-label="画像目标"><button class="primary">保存画像</button></form>
 <div class="notes"><b>个人记录</b><p>最近访问 {{state.history.length}} 项练习，收藏 {{state.favorites.length}} 项，计划已完成 {{progress}}%。</p></div>
 </section>
 <template v-if="page==='学习计划'">
 <form class="panel pad" @submit.prevent="plan"><h2>按目标挑选练习</h2><p>按主题和时间预算选出最多三项练习，每个学习日一项。这里使用本地规则。</p><div class="formline"><input v-model="goal" aria-label="学习目标" placeholder="例如 学习数据库索引" required><input aria-label="每日分钟数" v-model.number="minutes" type="number" min="10" max="1440" required> 分钟<button class="primary">加入计划</button></div></form>
 <div class="row"><h2>任务清单</h2><b>{{progress}}%</b></div><div class="panel"><article v-for="(t,i) of tasks"><button class="res" @click="open(t)"><small>第 {{i+1}} 天</small><b>{{t.title}}</b></button><button class="link" :disabled="state.done.includes(t.id)" @click="change('finish',t.id)">{{state.done.includes(t.id)?'已完成':'打卡'}}</button><button aria-label="移除任务" @click="change('task',t.id)"><X :size="17"/></button></article><p v-if="!tasks.length" class="empty">从资源库或上方目标添加第一项练习。</p></div>
 </template>
 <template v-if="page==='学习助手'"><div class="panel pad assistant"><MessagesSquare :size="32"/><h2>在课程笔记中查找答案</h2><p>可检索 Java、数据库、算法和前端的 20 份笔记。未接入大模型时仅返回资料原文。</p>
 <form class="formline" @submit.prevent="ask"><input v-model="question" required maxlength="500" placeholder="输入一个知识点或问题" aria-label="提问"><button class="primary" :disabled="pending">查找依据</button></form>
 <button class="sample" v-for="x of suggestions" @click="question=x;ask()">{{x}}</button>
 <div class="answer" v-if="answer"><small>{{answer.mode}}</small><p>{{answer.answer}}</p><button v-if="source" class="link" @click="reading=source">查看原文 · {{source.title}}<ChevronRight :size="16"/></button></div></div></template>
 <section v-if="page==='知识库'" class="panel"><article v-for="d of docs"><button class="res" @click="reading=d"><FileText :size="20"/>{{d.title}}</button><small>{{d.chunks.length}} 个片段</small></article></section>
 <template v-if="page==='推荐配置'"><div class="panel pad"><h2>推荐权重</h2><p>合计为 100% 时可保存。离线原型只预览配置，联机模式在下次推荐时生效。</p><label class="slider" v-for="(v,i) of weights">{{['协同过滤','标签内容','语义相似度'][i]}}<input type="range" min="0" max="100" v-model.number="weights[i]">{{v}}%</label><div class="row"><b>合计 {{pct}}%</b><button class="primary" :disabled="pct!==100" @click="configure">保存配置</button></div></div></template>
 <template v-if="page==='算法评测'"><div class="panel pad report"><h2>离线推荐对比</h2><p>模拟数据 · {{results.users}} 名可评测用户 · K = 10 · {{results.encoder}}。权重调整不会改写这份实验快照。</p>
 <table><thead><tr><th>算法</th><th>P@10</th><th>R@10</th><th>F1</th><th>NDCG</th><th>覆盖率</th></tr></thead><tbody><tr v-for="r in results.rows"><td>{{r.name}}</td><td v-for="k in ['precision','recall','f1','ndcg','coverage']">{{(100*r[k]).toFixed(2)}}%</td></tr></tbody></table><p>仅用于开发验证，不能推断真实学习效果。</p></div></template>
</main>
<dialog v-if="detail" ref="dialog" @cancel="detail=null" @click.self="close"><section class="pad"><div class="row"><small>{{detail.category}}　/　{{detail.tags[1]}}</small><button aria-label="关闭" @click="close"><X/></button></div><h2>{{detail.title}}</h2><p>{{detail.description}}</p>
 <div class="notes"><b>配套笔记</b><p v-for="line in doc(detail.documentId).chunks.slice(0,2)">{{line}}</p></div>
 <div class="actions" v-if="role==='student'">
 <button class="link" @click="change('hide',detail.id)">{{state.hidden.includes(detail.id)?'恢复推荐':'不感兴趣'}}</button>
 <button class="link" @click="change('favorite',detail.id)">{{state.favorites.includes(detail.id)?'取消收藏':'收藏'}}</button>
 <button v-if="!state.tasks.includes(detail.id)" class="primary" @click="change('task',detail.id)">加入计划</button>
 <button v-else class="primary" :disabled="state.done.includes(detail.id)" @click="change('finish',detail.id)">{{state.done.includes(detail.id)?'已完成':'完成打卡'}}</button></div></section></dialog>
 <div v-if="reading" class="overlay" @click.self="reading=null" @keydown.esc="reading=null"><section class="panel pad"><div class="row"><h2>{{reading.title}}</h2><button aria-label="关闭原文" @click="reading=null"><X/></button></div><p v-for="(v,i) of reading.chunks"><b>{{['原理','常见疑问','实践'][i]}}</b><br>{{v}}</p></section></div>
</div>
</template>
