# 知径学习 · 个性化智能学习系统

**基于大语言模型与混合推荐算法的个性化智能学习系统设计与实现**

当前交付为第 3 至 6 步的设计、可复现实验和可交互原型，以及第 7 步第一批已联调的前后端功能。完整毕业设计仍有待实现项。

[直接打开离线交互版](prototype/知径学习-交互版.html)　·　[阅读实验结果](reports/实验记录.md)　·　[查看验证记录](reports/验证说明.md)

![学习者首页](reports/首页预览.png)

## 在本机运行

当前工作区已安装项目内依赖并生成带界面的 Java 包。直接双击 HTML 可离线演示。如需完整调用链，在项目根目录运行下列命令。

```powershell
python tools/run.py
```

打开 [本机学习工作台](http://127.0.0.1:8080)。Python 监听回环地址的 8000 端口。启动脚本每次生成随机服务密钥，按 Ctrl+C 同时结束两个进程。启动日志在 .run 目录。默认使用独立 H2 内存库，每次启动重置联机演示状态，离线 HTML 的本地存储与它互相独立。

| 角色 | 登录名 | 本地演示密码 | 可尝试 |
|---|---|---|---|
| 学习者 | student | student123 | 选兴趣、查看推荐、搜索、收藏、屏蔽、阅读资料、计划打卡 |
| 教师 | teacher | teacher123 | 管理样例练习上下架、预览知识资料 |
| 管理员 | admin | admin123 | 查看模拟评测报告、调整三路权重 |

也可自行注册学习者。演示账号和公开练习只用于本机，不可直接公网部署。用户切换需退出登录。下架后刷新页面以取得最新列表。

## 从源码重建

本机验证环境为 Windows、JDK 21（编译目标 17）、Maven 3.9.11、Node 22、Python 3.13 和 Edge。Java 采用本机可用的 Spring Boot 3.3.5 和 JDBC。脚本使用 Java 环境变量 JAVA_HOME，若缺省则尝试 PATH。项目内 Python 依赖目录为 .local/python，与全局环境隔离。

```powershell
python -m pip install --target .local/python -r ai/requirements.txt playwright==1.52.0
$env:PYTHONPATH = "$PWD/.local/python"
$env:OPENBLAS_NUM_THREADS = '1'
python data/generate.py
python ai/evaluate.py
npm.cmd --prefix frontend ci
./tools/build.ps1
python tools/run.py
```

重新打包前先结束本项目的运行进程，避免 Windows 占用 JAR。build.ps1 按顺序导出教材 SQL、生成 H2 兼容结构、编译 Vue、复制单文件原型并打包 Java。Maven 依赖已在本机缓存时可使用 `mvn.cmd -o -f backend/pom.xml package`。如需热更新另运行 `npm.cmd --prefix frontend run dev`，Vite 将业务请求转发至 8080。

### 数据库与模型选项

- 缺省不连接本机 MySQL、Redis 或外部模型。MySQL 使用新的独立演示库，依次执行 [schema.sql](database/schema.sql)、[init_data.sql](database/init_data.sql)、[catalog.sql](database/catalog.sql)。第二份包含早期占位元数据，第三份才是编号 1001 至 1300 的站内练习。禁止在有业务数据的旧库直接套用种子。仅建表脚本使用 IF NOT EXISTS，不提供旧库升级。
- MySQL 模式需设置 DB_URL（JDBC URL）、DB_USER、DB_PASSWORD 后重启。该路径尚未在真实 MySQL 上联调。应用只读取本项目公开练习目录，其他资源管理留待后续实现。Redis 尚未接入。当前会话是 2 小时随机令牌，重启失效，非正式版 JWT。
- 默认嵌入采用本地字符二元组 TF-IDF。若已有本地句向量模型，可在同一 Python 环境安装 sentence-transformers，并设置 LOCAL_SENTENCE_MODEL 为本地模型目录。再运行实验和启动脚本。默认结果没有使用 BGE 或 FAISS。
- 无密钥时问答显示获准原文和文档出处。如要使用兼容模型，显式设置 LLM_CHAT_URL 为完整 HTTPS 对话地址、LLM_MODEL 和 LLM_KEY。开启后会向所选提供方发送用户提问及一个命中片段，只可使用获准外发的内容。测试脚本主动清除这些参数。请勿将密钥写入源码或前端。
- 首版联机推荐使用预载模拟共现矩阵和当前账号近期行为。离线评测使用时间切分后的独立训练数据。管理员看到随前端打包的报告，修改线上权重不会重新运行离线评测。

## 已接通的接口

| 路径 | 范围 |
|---|---|
| POST /api/auth/register、/api/auth/login、/api/auth/logout | 学习者注册和兴趣初始化，角色登录、连续失败锁定、退出 |
| GET /api/workspace、PUT /api/user/profile | 本人状态、手选兴趣与目标。兴趣传标签名称 |
| POST /api/workspace/actions | 以 op、id 和 key 处理 view、favorite、hide、task、finish、publish。重复请求复用同一个 key |
| GET /api/recommendations | Java 取画像和近期行为，Python 排序，Java 复核屏蔽、完成和下架，故障时按本地兴趣补足 |
| POST /api/ai/chat | 授权范围内找资料、读取片段、依据回查，生成失败保留原文 |
| PUT /api/admin/weights | 管理员修改三路整数百分比，合计须为 100 |
| POST /internal/ai/recommend、/internal/ai/rag/search、/internal/ai/chat | 仅供 Java 携带服务凭证和身份调用 |

## 设计、数据与验证导航

1. [需求与功能范围](docs/需求与功能范围.md)
2. [总体架构与双后端数据交换](docs/总体架构与双后端数据交换.md)
3. [推荐算法与实验设计](docs/推荐算法与实验设计.md)
4. [数据库与接口落地清单](docs/数据库与接口落地清单.md) 和 [补充操作清单](docs/operations.csv)
5. [样本来源、生成方法与限制](data/README.md)
6. [页面原型与交互流程](docs/原型与交互流程.md)
7. [完整接口设计草案](docs/api-design.md) 和 [验证说明](reports/验证说明.md)

## 尚未完成的需求

后续优先接入真实数据源和句向量模型，补全个人画像持久化重算、曝光及点击归属、资料上传与动态索引、AI 计划生成和教师分析。当前目标挑选和计划安排使用本地规则，支持单个任务打卡。还需邮箱验证与找回、站内播放、点赞评分、相关推荐、管理端异步任务、模型发布与回退、真实运营看板、Redis、正式鉴权及持续压测。首批工程通过的测试仅覆盖已接通场景，不代表申请表 43 项已全部验收。
