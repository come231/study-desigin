"""Assemble a standalone file. All runtime dependencies are local."""
import json, re, shutil
from pathlib import Path
root=Path(__file__).resolve().parent
src=root/'src'
assets=src/'vendor'
assets.mkdir(exist_ok=True)
deps=root.parent/'frontend/node_modules'
def read(p):return p.read_text(encoding='utf8')
def write(p,s):p.write_text(s,encoding='utf8')
if not (assets/'vue.js').exists():
    shutil.copyfile(deps/'vue/dist/vue.global.prod.js',assets/'vue.js')
    write(assets/'LICENSE.txt',read(deps/'vue/LICENSE')+'\n\n'+read(deps/'lucide-vue-next/LICENSE'))
if not (assets/'icons.json').exists():
    icons={}
    for name in 'activity align-left arrow-left arrow-right arrow-right-left book-open book-marked bookmark bookmark-check boxes brain-circuit building-2 chart-column check check-check chevron-down chevron-left chevron-right chevrons-left circle-check circle-help circle-dot circle-x clipboard-check code-xml compass copy database database-zap download ellipsis expand eye file-text flask-conical focus gauge git-branch graduation-cap hard-drive highlighter history house info keyboard layers layers-3 layout-grid lightbulb list list-checks map menu message-circle moon network panel-left panel-left-close panel-right pause play plus refresh-cw rotate-ccw route scan-search search server settings settings-2 shuffle sliders-horizontal sparkle sparks sparkles star step-back step-forward sun table-2 tags target terminal timer trash-2 tree-deciduous triangle-alert type upload user-round wand-sparkles workflow x zap zoom-in zoom-out alarm-clock clock binary bug circle-play list-tree square-terminal folder-open square-chevron-right notebook-pen library-big braces git-fork mouse-pointer-click minimize maximize'.split():
        p=deps/f'lucide-vue-next/dist/esm/icons/{name}.js'
        if not p.exists():continue
        data=read(p).split('createLucideIcon(',1)[1].split(',',1)[1].split(');',1)[0]
        data=re.sub(r'([,{]\s*)(\w+):',r'\1"\2":',data)
        paths=json.loads(re.sub(r',\s*([\]}])',r'\1',data))
        icons[name]=''.join('<'+tag+' '+' '.join(k+'="'+v+'"' for k,v in attrs.items() if k!='key')+' />' for tag,attrs in paths)
    write(assets/'icons.json',json.dumps(icons,ensure_ascii=False))
js='const icons='+read(assets/'icons.json')+';\n'
js+='const tpl='+json.dumps({p.stem:read(p) for p in sorted(src.glob("*.htm"))},ensure_ascii=False)+';\n'
js+='\n'.join(read(src/(x+'.js')) for x in 'content library cases questions tree labs app'.split())
html="""<!doctype html><html lang="zh-CN"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<title>DB Insight · 数据库原理与架构实验室</title><style>"""+read(src/'style.css')+'</style></head><body><div id="app"></div>\n<!--\n'+read(assets/'LICENSE.txt')+'\n-->\n'
for body in [read(assets/'vue.js'),js]:
    html+='<script>'+body.replace('</script','<\\/script')+'</script>\n'
write(root/'DB Insight.html',html+'</body></html>')
print('Built DB Insight.html',len(html.encode()),'bytes')