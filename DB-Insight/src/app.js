const sources=["https://dev.mysql.com/doc/refman/8.4/en/innodb-index-types.html","https://dev.mysql.com/doc/refman/8.4/en/index-condition-pushdown-optimization.html","https://dev.mysql.com/doc/refman/8.4/en/innodb-physical-structure.html","https://dev.mysql.com/doc/refman/8.4/en/range-optimization.html","https://dev.mysql.com/doc/refman/8.4/en/explain-output.html","https://dev.mysql.com/doc/refman/8.4/en/innodb-locks-set.html","https://dev.mysql.com/doc/refman/8.4/en/innodb-multi-versioning.html","https://dev.mysql.com/doc/refman/8.4/en/innodb-adaptive-hash.html","https://dev.mysql.com/doc/refman/8.4/en/innodb-change-buffer.html","https://dev.mysql.com/doc/refman/8.4/en/innodb-consistent-read.html","https://dev.mysql.com/doc/refman/8.4/en/innodb-buffer-pool.html","https://dev.mysql.com/doc/refman/8.4/en/innodb-redo-log.html","https://dev.mysql.com/doc/refman/8.4/en/innodb-undo-logs.html","https://dev.mysql.com/doc/refman/8.4/en/explain.html","https://dev.mysql.com/doc/refman/8.4/en/innodb-deadlocks.html","https://dev.mysql.com/doc/refman/8.4/en/mysql-indexes.html","https://dev.mysql.com/doc/refman/8.4/en/multiple-column-indexes.html","https://dev.mysql.com/doc/refman/8.4/en/order-by-optimization.html","https://dev.mysql.com/doc/refman/8.4/en/innodb-row-format.html","https://dev.mysql.com/doc/refman/8.4/en/innodb-page-compression.html","https://dev.mysql.com/doc/refman/8.4/en/innodb-index-physical-structure.html","https://www.postgresql.org/docs/current/indexes-index-only-scans.html","https://www.postgresql.org/docs/current/storage-page-layout.html","https://redis.io/docs/latest/operate/oss_and_stack/management/persistence/","https://redis.io/docs/latest/operate/oss_and_stack/management/replication/","https://www.mongodb.com/docs/manual/core/wiredtiger/","https://www.mongodb.com/docs/manual/replication/","https://www.elastic.co/guide/en/elasticsearch/reference/current/near-real-time.html","https://www.elastic.co/guide/en/elasticsearch/reference/current/doc-values.html","https://clickhouse.com/docs/engines/table-engines/mergetree-family/mergetree","https://cassandra.apache.org/doc/latest/cassandra/architecture/storage-engine.html","https://cassandra.apache.org/doc/latest/cassandra/architecture/dynamo.html","https://dev.mysql.com/doc/refman/8.0/en/index-condition-pushdown-optimization.html","https://dev.mysql.com/doc/refman/8.4/en/binary-log.html","https://dev.mysql.com/doc/refman/8.4/en/innodb-locking.html"]
const sourceNames='聚簇与二级索引|索引条件下推|索引的物理结构|范围优化|EXPLAIN 字段|不同语句的锁|多版本机制|自适应哈希|Change Buffer|一致性非锁定读|Buffer Pool|Redo Log|Undo Log|EXPLAIN 语句|死锁|索引使用|多列索引|排序优化|行格式|页压缩|其他|PostgreSQL · Index Only|PostgreSQL · 页布局|Redis · 持久化|Redis · 复制|MongoDB · WiredTiger|MongoDB · 副本集|Elastic · 近实时|Elastic · doc values|ClickHouse · MergeTree|Cassandra · 存储引擎|Cassandra · 复制架构|MySQL 8.0 · ICP|Binlog|InnoDB 锁'.split('|')
const lookup=Object.fromEntries(lessons.map(x=>[x.id,x]))
const names={...Object.fromEntries(lessons.map(x=>[x.id,x.title])),map:'知识地图',labs:'交互实验室',quiz:'面试练习',saved:'学习记录'}
const pict='route hard-drive git-branch network gauge database arrow-right-left list-tree sliders-horizontal square-terminal history layers workflow boxes building-2 activity'.split(' ')
const searchData=[
 ...lessons.map(l=>[l.title,l.id,l.intro+' '+l.sections.map(s=>s.h+s.bits.join(' ')).join(' '),'章节']),
 ...questions.map((q,i)=>[q[2],'quiz/'+i,q.slice(3).join(' '),'面试']),
 ...cases.map((q,i)=>[q[0],'incidents/'+i,q.join(' '),'诊断']),
 ...systems.map((q,i)=>[q[0],'systems/'+i,q.join(' '),'选型'])]
const {createApp,nextTick}=Vue
const defaults=()=>({dark:false,font:17,done:[],saved:[],marked:[],good:[],wrong:[],diagnosed:[],recent:[],last:'tree'})
function loadState(v){
 const x=defaults()
 if(!v||typeof v!=='object'||!Array.isArray(v.done))throw Error()
 for(const key in x){
  if(Array.isArray(x[key])){
   const isQ=['wrong','marked','good'].includes(key)
   x[key]=Array.isArray(v[key])?[...new Set(v[key].filter(s=>isQ||key==='diagnosed'?Number.isInteger(s)&&s>=0&&s<(isQ?questions.length:cases.length):lessons.some(l=>l.id===s)))]:[]
  }
 }
 x.recent=x.recent.slice(0,8);x.dark=v.dark===true
 if([15,16,17,18,19,20,21].includes(v.font))x.font=v.font
 if(lessons.some(l=>l.id===v.last))x.last=v.last
 return x
}
let memoryOnly=false,startState
try{const v=localStorage.getItem('dbi.v1');startState=v?loadState(JSON.parse(v)):defaults()}catch{memoryOnly=true;startState=defaults()}
const app=createApp({
 template:tpl.main,
 data:()=>({prefs:startState,memoryOnly,menu:false,panel:'',fold:[],focus:false,active:0,id:'tree',part:0,route:'',search:'',searchIdx:0,all:lessons,names,lookup,groups,pict,types,questions,systems,cases,toast:'',confirm:false,show:false,filter:-1,fast:false,guess:'',chosenTopic:'tree',savedTab:0}),
 computed:{
  l(){return this.all.find(x=>x.id===this.id)},
  number(){return this.all.indexOf(this.l)},
  group(){return this.groups.find(g=>g[2].split(' ').includes(this.id))},
  progress(){return Math.round(this.prefs.done.length/lessons.length*100)},
  results(){const q=this.search.trim().toLowerCase().split(/\s+/)
   return searchData.filter(x=>q.every(s=>(x[0]+' '+x[2]).toLowerCase().includes(s))).sort((a,b)=>q.filter(s=>b[0].toLowerCase().includes(s)).length-q.filter(s=>a[0].toLowerCase().includes(s)).length)},
  q(){return questions[this.part]||questions[0]},
  pool(){return questions.map((q,i)=>i).filter(i=>this.filter===-1||this.filter===questions[i][0]||this.filter===7&&this.prefs.wrong.includes(i)||this.filter===8&&this.prefs.marked.includes(i))},
  linked(){let i=questions.findIndex(q=>q[1]===this.id&&!this.prefs.good.includes(questions.indexOf(q)));return i<0?questions.findIndex(q=>q[1]===this.id):i},
  toc(){return this.l?[this.l.lab?'交互演示':'本节导读',...this.l.sections.map(s=>s.h),'回顾与练习']:[]}
 },
 watch:{prefs:{deep:true,handler(v){try{localStorage.setItem('dbi.v1',JSON.stringify(v))}catch{this.memoryOnly=true}document.documentElement.classList.toggle('dark',v.dark)}}},
 created(){document.documentElement.classList.toggle('dark',this.prefs.dark);this.readHash()},
 mounted(){window.addEventListener('hashchange',this.readHash);window.addEventListener('keydown',this.keys);window.addEventListener('scroll',this.scroll,{passive:true})},
 methods:{
  close(){this.panel='';this.menu=false;this.confirm=false;document.body.style.overflow=''},
  open(which){this.close();this.panel=which;this.search='';this.searchIdx=0;document.body.style.overflow='hidden';nextTick(()=>this.$refs.query?.focus())},
  notify(t){this.toast=t;clearTimeout(this.noteTimer);this.noteTimer=setTimeout(()=>this.toast='',2200)},
  readHash(){
   this.close()
   let [id,k]=location.hash.slice(1).split('/')
   this.id=Object.hasOwn(names,id)?id:this.prefs.last
   this.part=/^\d{1,3}$/.test(k)?+k:0
   if(this.id==='quiz'&&!questions[this.part])this.part=0
   this.route=this.id+'/'+this.part;this.show=false;this.guess='';this.active=0
   if(this.l){this.prefs.last=this.id;this.prefs.recent=[this.id,...this.prefs.recent.filter(x=>x!==this.id)].slice(0,8);this.fold=this.fold.filter(n=>n!==this.group[0])}
   if(this.id==='quiz'&&!this.pool.includes(this.part))this.filter=-1
   if(!this.l)this.focus=false
   document.title=names[this.id]+' · DB Insight'
   nextTick(()=>{window.scrollTo(0,0);const el=document.querySelector('.chapters .selected');if(el)el.scrollIntoView({block:'nearest'})})
  },
  go(dest){this.close();if(location.hash==='#'+dest)this.readHash();else location.hash=dest},
  scroll(){let els=document.querySelectorAll('[data-section]');let i=0;els.forEach((el,t)=>{if(el.getBoundingClientRect().top<=136)i=t});if(window.innerHeight+window.scrollY>=document.body.scrollHeight-2)i=Math.max(0,els.length-1);this.active=i},
  jump(n){this.close();document.getElementById('sec'+n)?.scrollIntoView({behavior:matchMedia('(prefers-reduced-motion: reduce)').matches?'instant':'smooth'})},
  toggle(list,id){const j=list.indexOf(id);if(j<0)list.push(id);else list.splice(j,1)},
  mark(k,v){this.toggle(this.prefs[k],v);this.notify(this.prefs[k].includes(v)?(k==='done'?'已完成本节':'已收藏'):'已移除标记')},
  keys(e){
   if(e.key==='Escape'){this.close();return}
   if((e.ctrlKey||e.metaKey)&&e.key.toLowerCase()==='k'){e.preventDefault();this.open('search');return}
   if(this.panel||/INPUT|SELECT|TEXTAREA|BUTTON/.test(e.target.tagName)||e.ctrlKey||e.metaKey||e.altKey)return
   if(e.key==='/'){e.preventDefault();this.open('search')}
   if(this.id==='quiz'&&e.code==='Space'){e.preventDefault();this.show=!this.show}
   if(this.l&&e.key==='['&&this.number)this.go(lessons[this.number-1].id)
   if(this.l&&e.key===']'&&this.number<lessons.length-1)this.go(lessons[this.number+1].id)
  },
  question(i){this.filter=-1;this.go('quiz/'+i)},
  changePool(){if(this.pool.length)this.go('quiz/'+this.pool[0])},
  advance(random=false){let pool=this.pool.filter(i=>i!==this.part)
    if(random&&pool.length)this.go('quiz/'+pool[Math.floor(Math.random()*pool.length)])
    else if(this.pool.length)this.go('quiz/'+this.pool[(this.pool.indexOf(this.part)+1)%this.pool.length])},
  assess(good){let p=this.prefs;for(let k of ['wrong','good'])p[k]=p[k].filter(i=>i!==this.part)
    p[good?'good':'wrong'].push(this.part);this.notify(good?'已标记掌握':'已加入错题')
    if(!this.pool.includes(this.part)){if(this.pool.length)this.changePool();else this.show=false}},
  exportFile(){let u=URL.createObjectURL(new Blob([JSON.stringify(this.prefs,null,2)],{type:'application/json'}));let a=document.createElement('a');a.download='DB-Insight-progress.json';a.href=u;a.click();setTimeout(()=>URL.revokeObjectURL(u),5000)},
  async importFile(e){try{const f=e.target.files[0];if(!f)return;if(f.size>100000)throw Error()
   let p=loadState(JSON.parse(await f.text()));this.prefs=p;this.filter=-1;this.close();this.notify('已导入学习记录')
  }catch{this.notify('文件格式不正确，原记录已保留')}finally{e.target.value=''}},
  reset(){this.prefs=defaults();this.filter=-1;this.fast=false;this.close();this.go('tree');this.notify('学习记录已重置')},
  searchMove(d){const len=this.results.length;if(!len)return;this.searchIdx=(this.searchIdx+d+len)%len;nextTick(()=>document.querySelector('.results .current')?.scrollIntoView({block:'nearest'}))}
 }})
app.component('i-c',{props:['n'],computed:{svg(){return icons[this.n]}},template:'<svg class="ico" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true" v-html="svg"></svg>'})
app.component('code-box',{props:['src'],data:()=>({copied:false}),computed:{tokens(){return this.src.split(/(\b(?:SELECT|FROM|WHERE|ORDER BY|AND|OR|BETWEEN|IN|LIKE|UPDATE|SET|EXPLAIN|ANALYZE|SHOW|CREATE|TABLE|INDEX|PRIMARY KEY|INSERT INTO|VALUES|COMMIT|SESSION|AS|LIMIT|DESC|FORCE)\b|'[^']*'|\b\d+\b)/g)}},methods:{async copy(){try{await navigator.clipboard.writeText(this.src)}catch{let el=document.createElement('textarea');el.value=this.src;document.body.appendChild(el);el.select();let ok=document.execCommand('copy');el.remove();if(!ok)return this.$root.notify('请选中代码复制')}this.copied=true;setTimeout(()=>this.copied=false,1500)}},template:`<div class="code"><div class="row">SQL<button @click="copy" title="复制 SQL"><i-c :n="copied?'check':'copy'"/>{{copied?'已复制':'复制'}}</button></div><pre><span v-for="(s,i) in tokens" :class="i%2?(s[0]===&quot;'&quot;?'literal':'keyword'):''">{{s}}</span></pre></div>`})
app.component('source-list',{props:['ids'],data:()=>({sources,sourceNames}),template:'<div class="sources"><small>官方文档 · 联网阅读</small><a v-for="x in ids" :href="sources[x]" target="_blank" rel="noopener noreferrer">{{sourceNames[x]}} ↗</a></div>'})
app.component('tree-lab',TreeLab);app.component('lab-box',Lab)
app.mount('#app')