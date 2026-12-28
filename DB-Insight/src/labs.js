const structures=[
['全表扫描','顺序逐个检查，适合小表或几乎全选。','O(n)','追加摊销 O(1)，定位删除 O(n)','无额外目录，读完整表。','5 → 10 → 15|20 → 25 → 30|40 → 45'],
['有序数组','二分定位，范围顺读，插入要搬动。','O(log n)','中部插删 O(n)','O(n) 连续空间；冷数组二分可能跨页。','5 10 15 20 25 30 40 45|比较 20|比较 30|40 → 45'],
['链表','知道前驱后拼接容易，找位置困难。','O(n)','定位后 O(1)','O(n) 链接，分散节点局部性差。','头指针|5 → 10 → 15|20 → 25 → 30|40 → 45'],
['哈希表','由键算桶，碰撞后核对原键。','平均 O(1)，最坏 O(n)','平均 O(1)','桶和空位 O(n)，范围常需遍历。','45 mod 4 = 1|桶 1 比较 5、25|命中 45'],
['二叉搜索树','左小右大，递增插入可能退化。','平均 O(log n)，最坏 O(n)','最坏 O(n)','O(n) 指针。中序支持范围，冷节点逐层访问。','根 5|右链 10 → 15 → 20|25 → 30 → 40 → 45'],
['AVL 树','限制高度差，删除可能逐层回溯旋转。','O(log n)','O(log n)','O(n) 节点与平衡信息。内存有序范围友好。','根 25|右子树 40|右节点 45'],
['红黑树','颜色规则、旋转与重染色约束最长路径。','O(log n)','O(log n)','O(n) 节点。可中序扫描，低扇出不利跨页查找。','根 20|右子树 30|右子树 40|右节点 45'],
['B 树','多路导航，中间命中可提前结束。','O(log n)','O(log n)','O(n) 空间，约 log_B n 层，可中序遍历。','根 15 · 30|右页 40 · 45|找到 45'],
['B+ 树','目录负责导航，叶层相连。','O(log n)','O(log n)','O(n) 空间，页分裂有代价，区间可横向遍历。','根 20 · 40|右页 40 · 45|找到 45'],
['跳表','先走上层快车道，再往下找。','期望 O(log n)','期望 O(log n)','期望 O(n) 链接，底层顺链范围，最坏查找 O(n)。','快车道 20|下降到 40|底层走到 45'],
['LSM Tree','先写日志与内存，批量刷文件。删除写墓碑。','跨文件检索合并','内存有序结构常为 O(log n)，另计压实','过滤器与临时版本占空间，范围读合并多路流，取决于压实策略。','查内存|排除不可能文件|定位有序块|合并得到 45']]
const routeFlows={
 sql:['客户端发送 SQL|建立或复用连接，取得会话上下文。','解析器|识别表和条件，后续绑定列名及校验权限。','优化器|比较扫描、范围与回表成本。','执行器|驱动迭代器向引擎要记录。','Buffer Pool|在内存寻找根页、目录和叶页。','存储与版本|缺页才读下层存储，按快照确定可见记录。','结果集|执行剩余过滤与投影，返回结果。'],
 log:['定位与加锁|主键查到 10，取得必要记录锁。','Undo|留下重建旧版本的信息。','脏页与 redo|修改聚簇页与姓名索引，记录恢复信息。','Prepare|引擎进入准备状态。','Binlog|写入事务事件，按策略同步。','Commit|引擎完成提交并释放锁。','后台刷脏|日志先行，脏页按策略写回。副本另行追赶。']}
const fields={type:'访问方式。ALL 扫表，index 扫索引，range 取一段或多段，ref 为非唯一匹配等。',possible_keys:'可定位的候选。只为覆盖而扫描的索引可能不在这里。',key:'所选索引。NULL 指未选索引作为访问键。',key_len:'所用键部分最大字节估计，受字符集、变长和可空标记影响。假设 utf8mb4、VARCHAR(50) 可空。',ref:'等值比较的来源，可为常量或上游列。range 常为 NULL。',rows:'每次调用预计检查的行数，统计可能有误。此处为假设值。',filtered:'预计通过附加过滤的比例。rows × filtered / 100 近似传给后续的行数。',Extra:'Using index 表示可覆盖，Using index condition 提示下推，Using where 表示还需过滤。'}
const combos=[
 ["name='林' AND age=20","name, age","同名同龄是一段连续键。","ref",2],
 ["name='林' AND age>18 AND city='北京'","name, age","先取林姓中年龄大于 18 的部分，再查城市。取 email 时可尝试 ICP。","range",2],
 ["age=20","没有普通最左定位","同龄者散布在各姓名下。此处假定未选跳跃扫描。","index",0],
 ["name='林' AND city='北京'","name","年龄未限定。先定位姓名，再筛城市。","ref",1],
 ["name LIKE '%林'","没有前缀起点","前导通配符使匹配分散，仍可扫较窄的覆盖索引。","index",0],
 ["name='林' AND age IN (20,23) AND city='北京'","三列，多段","固定姓名、两个年龄与城市，可拆成两组等值范围。","range",3]]
const records=[[5,18,'上海','a@x'],[10,20,'北京','b@y'],[15,22,'上海','c@x'],[20,23,'北京','d@x'],[25,24,'深圳','e@y'],[30,26,'北京','f@y'],[40,28,'广州','g@x']]
const Lab={
 props:['kind','part'],template:tpl.labs,
 data:()=>({i:0,j:1,k:0,step:0,mode:0,sec:true,cover:true,icp:true,hot:false,rows:10000000,pageSize:16,keySize:8,pointer:6,record:200,fill:75,
 systems,structures,stages,routeFlows,fields,combos,cases,records,schema,ans:-1,shown:0,
 read:80,traffic:5000,hit:90,consistency:0,chosen:'type',clock:null,drive:false}),
 created(){if(this.kind==='incidents')this.i=Math.min(cases.length-1,this.part||0);if(this.kind==='systems'){this.i=Math.min(6,this.part||0);this.j=this.i===0?1:0}},
 beforeUnmount(){clearInterval(this.clock)},
 computed:{
  cap(){let u=Math.floor(this.pageSize*1024*this.fill/100),f=Math.floor(u/(this.keySize+this.pointer)),l=Math.floor(u/this.record)
   if(![this.keySize,this.pointer,this.record,this.rows].every(n=>Number.isSafeInteger(n)&&n>0)||this.rows>1e12||f<2||l<1||this.keySize>this.record)return null
   let pages=[Math.ceil(this.rows/l)];while(pages.at(-1)>1)pages.push(Math.ceil(pages.at(-1)/f))
   return {f,l,pages,max:(BigInt(l)*BigInt(f)**2n).toLocaleString()}},
  flow(){if(this.kind==='evolution')return structures[this.i][5].split('|').map((v,i)=>[v,'查找键 45，第 '+(i+1)+' 步。'+structures[this.i][1]])
   if(this.kind==='architecture')return stages[this.i][2].split('|').map(v=>[v,stages[this.i][3]])
   if(this.kind==='systems')return systems[this.i][3+this.mode].split('|').map((v,i)=>[v,systems[this.i][this.mode?4:3].split('|').slice(0,i+1).join(' → ')])
   return (routeFlows[this.part]||[]).map(x=>x.split('|'))},
  costs(){return Math.round(this.traffic*this.read/100*(1-this.hit/100))},
  plan(){
   const [where,scope,note,type,num]=combos[this.k],has=this.sec,full=!has||!this.cover&&(this.hot||!num),idx='idx_name_age_city',
    used=full?0:num,filter=[1,3].includes(this.k),icp=filter&&!full&&!this.cover&&this.icp
   const values={type:full?'ALL':type,possible_keys:has&&num?idx:'NULL',key:full?'NULL':idx,key_len:full?'NULL':used?[0,203,208,411][used]:419,
     ref:!full&&type==='ref'?Array(num).fill('const').join(','):'NULL',rows:!used?100000:this.hot?75000:120,
     filtered:!used?(this.hot?'75.00':'0.12'):filter?'25.00':'100.00',
     Extra:full?'Using where':icp?'Using index condition':this.cover?(filter||!num?'Using where; Using index':'Using index'):(filter?'Using where':'—')}
   return {values,scope:full?'全表扫描':scope,note:!has?'假设只保留主键，需要逐行检查。':full?'需要读取邮箱，模拟成本评估选择直接扫表。':note,
    sql:'SELECT '+(this.cover?'id, city':'id, email')+' FROM `user`\nWHERE '+where+';'}
  },
  event(){return cases[this.i]},
  lines(){
   if(this.part==='locks')return this.mode===0?[['锁住 id=10','—','A 持有 10'],['—','锁住 id=20','B 持有 20'],['请求 id=20','—','A → B，单向等待'],['仍等待','请求 id=10','B → A，成环。检测开启时回滚一个事务，受害者不固定。']]:[['锁住 id=10','—','先小后大'],['—','请求 id=10','B 等 A，尚未占 20'],['锁 20 并提交','—','A 释放锁'],['—','得到 10 再锁 20','无环，可提交']]
   return [['普通读 → 100','—','创建一致性视图'],['—','100 改成 80','新值尚未提交'],['普通读 → 100','提交前','忽略未提交版本'],['—','提交 80','后续新视图可见 80'],['普通读 → '+(this.mode?'80':'100'),'—',this.mode?'RC 获取新视图':'RR 复用原视图'],['FOR UPDATE → 80','—','假定无其他修改；锁定读看当前值']]
  }
 },
 methods:{
  reset(){clearInterval(this.clock);this.drive=false;this.step=0;this.shown=0;this.ans=-1},
  pick(i){if(this.kind==='systems'&&i===this.j)this.j=this.i;this.i=i;this.reset()},
  play(){if(this.drive){clearInterval(this.clock);this.drive=false;return}
   if(this.step>=this.flow.length-1)this.step=0;this.drive=true;this.clock=setInterval(()=>{this.step++;if(this.step>=this.flow.length-1)this.play()},990)},
  selectMode(m){this.mode=m;this.reset()},
  rowStatus(r){return r[1]<=18?'区间外':this.icp&&r[2]!=='北京'?'引擎过滤':r[2]!=='北京'||!r[3].endsWith('y')?'取行后淘汰':'返回'},
 }
}