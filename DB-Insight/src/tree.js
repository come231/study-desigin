// Separator = minimum key of the right subtree. Nodes use stable page identifiers.
function page(keys=[],children=[]){return {id:++page.serial,keys,children}}
page.serial=0
function low(n){return n.children.length?low(n.children[0]):n.keys[0]}
function refresh(n){if(n.children.length){n.children.forEach(refresh);n.keys=n.children.slice(1).map(low)}return n}
function sample(){return refresh(page([], [page([], [page([5,10,15]),page([20,25,30])]), page([], [page([40,45,50]),page([60,70,80])])]))}
function leaves(n){return n.children.length?n.children.flatMap(leaves):[n]}
function layout(root){
 const rows=[],edges=[],nodes=[],links=[];let i=0
 function walk(n,y){
  const kids=n.children.map(c=>walk(c,y+1)),x=kids.length?(kids[0].x+kids.at(-1).x)/2:i++
  const p={x,y,id:n.id,keys:n.keys,leaf:!kids.length};nodes.push(p);(rows[y]??=[]).push(p)
  kids.forEach(c=>edges.push([p,c]));return p
 }
 walk(root,0)
 const w=Math.max(640,108*i+80),h=rows.length*82+14
 nodes.forEach(n=>{n.x=72+(w-86)*(n.x+.5)/i;n.y=46+82*n.y;n.w=Math.max(1,n.keys.length)*32})
 rows.at(-1).slice(1).forEach((p,j)=>links.push([rows.at(-1)[j],p]))
 return {nodes,rows,edges,links,w,h}
}
function simulate(original,mode,a,b){
 const clone=x=>JSON.parse(JSON.stringify(x))
 let root=clone(original),path=[],steps=[],seen=[],hits=[],changed=[],splits=0
 function visit(n){if(!seen.includes(n.id))seen.push(n.id)}
 function snap(t,focus,extra=[]){
  steps.push({root:clone(root),t,focus:focus.id,path:[...seen,...extra],hits:hits.slice(),pages:seen.length,splits})
 }
 let n=root
 while(n.children.length){
  visit(n);path.push(n)
  let i=n.keys.filter(k=>a>=k).length
  snap('比较 '+a+' 和分隔键 '+n.keys.join('、')+'，'+(i?'进入第 '+(i+1)+' 个子页。':'进入最左侧子页。')+'相等时向右。',n)
  n=n.children[i]
 }
 visit(n)
 let found=n.keys.includes(a)
 if(mode===0||mode===1){
  const list=leaves(root);let j=list.indexOf(n)
  do{
   n=list[j];visit(n)
   hits.push(...n.keys.filter(k=>k>=a&&k<=(mode?b:a)))
   const more=mode&&n.keys.at(-1)<b&&j+1<list.length
   snap(more?'扫描当前叶页，沿右侧链指针继续，已命中 '+hits.length+' 条。':hits.length?'命中 '+hits.join('、')+'。共访问 '+seen.length+' 个逻辑页。':'已到达目标区间，没有符合条件的记录。',n)
   if(!more)break;j++
  }while(true)
 }else if(mode===2){
  if(found)snap('主键 '+a+' 已存在，拒绝重复插入。',n)
  else{
   snap('定位到叶页，准备按序插入 '+a+'。',n)
   n.keys.push(a);n.keys.sort((x,y)=>x-y);hits=[a];refresh(root)
   while(n.keys.length>3){
    snap('临时溢出，超过 3 个键。拆成两页并更新上层目录。',n)
    const sib=n.children.length?page([],n.children.splice(2)):page(n.keys.splice(2))
    splits++
    const parent=path.pop()
    if(parent)parent.children.splice(parent.children.indexOf(n)+1,0,sib)
    else root=page([],[n,sib])
    n=parent||root;refresh(root);changed.push(sib.id)
    snap('新右页的最小键 '+low(sib)+' 成为上层分隔键。'+(!parent?'新建根页，树高增加。':''),n,changed)
   }
   snap('插入完成，分裂 '+splits+' 次。叶页仍按键值有序相连。',n,changed)
  }
 }else{
  if(!found)snap('主键不存在，无需删除。',n)
  else{
   snap('找到 '+a+'，删除后检查页内记录数。',n);n.keys.splice(n.keys.indexOf(a),1);refresh(root)
   while(n!==root&&(n.children.length||n.keys.length)<2){
    const p=path.pop(),i=p.children.indexOf(n),l=p.children[i-1],r=p.children[i+1],field=n.children.length?'children':'keys'
    let peer=l?.[field].length>2?l:r?.[field].length>2?r:l||r
    visit(peer);snap('页内不足两项，检查相邻的同父页能否借出一项。',n)
    if(peer[field].length>2){
     if(peer===l)n[field].unshift(peer[field].pop());else n[field].push(peer[field].shift())
     refresh(root);snap('从兄弟页借一项，修正父页的分隔键。',n);break
    }
    const keep=l||n;keep[field].push(...(l?n:r)[field]);p.children.splice(l?i:i+1,1);n=p
    if(n===root&&n.children.length===1){root=n=n.children[0]}
    refresh(root);snap('合并相邻页，移除多余指针。根只剩一个孩子时降低树高。',n)
   }
   snap('删除完成，剩余 '+leaves(root).flatMap(x=>x.keys).length+' 个键。',n)
  }
 }
 return {root,steps,splits}
}
const TreeLab={
 template:tpl.tree,
 data:()=>({root:sample(),mode:0,a:45,b:65,steps:[],pos:0,playing:false,speed:1,err:'',timer:null,stats:[],zoom:1}),
 computed:{
  s(){return this.steps[this.pos]},g(){return layout(this.s?.root||this.root)},
  active(){return this.s?.path||[]},
  hit(){return this.s?.hits||[]}
 },
 mounted(){this.run(false);this.pos=this.steps.length-1},
 beforeUnmount(){this.stop()},
 methods:{
  stop(){clearTimeout(this.timer);this.playing=false},
  tick(){clearTimeout(this.timer);if(this.pos>=this.steps.length-1){this.stop();return}
   this.playing=true;this.timer=setTimeout(()=>{this.pos++;this.tick()},1250/this.speed)},
  jump(i){this.stop();this.pos=i},
  toggle(){if(this.playing)return this.stop();if(!this.steps.length)return this.run();if(this.pos===this.steps.length-1)this.pos=0;this.tick()},
  clear(){this.stop();this.steps=[];this.pos=0;this.err='';this.stats=[]},
  select(i){this.clear();this.mode=i;this.a=[45,15,48,45][i];this.b=50},
  reset(){this.root=sample();this.select(0);this.run(false);this.pos=this.steps.length-1;this.zoom=1},
  run(play=true){
   this.clear()
   if(![this.a,...(this.mode===1?[this.b]:[])].every(x=>Number.isInteger(x)&&x>=0&&x<=999)||this.mode===1&&this.a>this.b){this.err='请输入 0 至 999 的整数，左端点不能超过右端点。';return}
   if(this.mode===2&&leaves(this.root).flatMap(n=>n.keys).length>=40){this.err='演示上限为 40 个键，请先删除或重置。';return}
   const out=simulate(this.root,this.mode,this.a,this.b);this.steps=out.steps;this.root=out.root
   if(play)this.tick()
  },
  batch(random){
   this.clear();const nums=Array.from({length:24},(_,i)=>i+1)
   let seed=137
   const shuffle=nums.slice()
   for(let i=23;i;i--){seed=seed*16807%2147483647;const j=seed%(i+1);[shuffle[i],shuffle[j]]=[shuffle[j],shuffle[i]]}
   const all=[nums,shuffle].map(list=>{
    let r=page(),s=0,trace=[]
    for(const k of list){let o=simulate(r,2,k);s+=o.splits;r=o.root;trace.push(...o.steps.filter(x=>x.t.includes('溢出')), {...o.steps.at(-1),t:'写入 '+k+' 后累计分裂 '+s+' 次。'})}
    return {r,s,trace,count:leaves(r).length}
   })
   this.stats=all.map(x=>x.s+' 次分裂 / '+x.count+' 个叶页')
   let result=all[+random];this.root=result.r;this.steps=result.trace;this.pos=this.steps.length-1;this.mode=2
  },
  path(p,c){return 'M'+p.x+' '+(p.y+18)+' V'+(p.y+34)+' Q'+p.x+' '+(p.y+41)+' '+(p.x+Math.sign(c.x-p.x)*7)+' '+(p.y+41)+' H'+(c.x-Math.sign(c.x-p.x)*7)+' Q'+c.x+' '+(p.y+41)+' '+c.x+' '+(p.y+48)+' V'+(c.y-19)}
 }
}