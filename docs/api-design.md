# 接口文档

> 系统：个性化智能学习系统
> 第 4 步补充了[操作清单](operations.csv)和[数据库约束](数据库与接口落地清单.md)。本文件描述目标设计。第 7 步可调用的首批接口和演示差异见[工程说明](../README.md)。
> 版本 v1.0 设计草案。需求与角色权限以[需求与功能范围](需求与功能范围.md)为准，接口补全安排在第 4 步。
> 数据归属、任务发布与故障处理见[总体架构与双后端数据交换](总体架构与双后端数据交换.md)。
> 涉及两个服务：Spring Boot 业务后端（对外）、FastAPI AI 服务（仅内网）

---

## 一、通用约定

### 1.1 地址与端口

| 服务 | 地址 | 可见性 |
|---|---|---|
| 业务后端 | `http://localhost:8080/api` | 公网/前端可访问 |
| AI 服务 | `http://127.0.0.1:8000/internal/ai` | **仅内网**，不对外暴露 |
| 前端 | `http://localhost:5173` | 开发期 Vite 代理 `/api` 到 8080 |

**前端永远不直连 AI 服务。** 所有 AI 请求都经 Spring Boot 鉴权后转发。

### 1.2 鉴权

- 登录成功后返回 JWT，前端存 `localStorage`，后续请求头携带：
  ```
  Authorization: Bearer <token>
  ```
- Token 有效期 2 小时，过期返回 `401`，前端跳登录页。
- 角色权限在服务端用 `@PreAuthorize` 校验，前端隐藏菜单不作为安全边界。

### 1.3 统一响应体

```json
{
  "code": 0,
  "message": "ok",
  "data": {},
  "traceId": "8f3a1c2e4b5d4e6f"
}
```

| code | 含义 | HTTP 状态 |
|---|---|---|
| 0 | 成功 | 200 |
| 400 | 参数校验失败 | 400 |
| 401 | 未登录 / Token 失效 | 401 |
| 403 | 无权限 | 403 |
| 404 | 资源不存在 | 404 |
| 429 | 请求过于频繁 | 429 |
| 500 | 服务器内部错误 | 500 |

### 1.4 分页约定

请求：`?pageNum=1&pageSize=10`（`pageNum` 从 1 开始）

响应：
```json
{
  "code": 0,
  "data": {
    "total": 128,
    "pageNum": 1,
    "pageSize": 10,
    "list": []
  }
}
```

### 1.5 时间与命名

- 时间统一 `yyyy-MM-dd HH:mm:ss`，日期 `yyyy-MM-dd`。
- JSON 字段一律小驼峰；数据库下划线在 VO 层转换。
- ID 前端按字符串处理，避免 JS 大整数精度丢失。

---

## 二、认证模块 `/api/auth`

| 方法 | 路径 | 说明 | 权限 |
|---|---|---|---|
| POST | `/auth/register` | 注册（含兴趣标签） | 公开 |
| POST | `/auth/login` | 登录 | 公开 |
| POST | `/auth/logout` | 退出（Token 加入 Redis 黑名单） | 登录 |
| GET  | `/auth/me` | 获取当前用户信息与角色 | 登录 |
| POST | `/auth/password` | 修改密码 | 登录 |

### POST /auth/register

```json
{
  "username": "yangyifan",
  "password": "Abc123456",
  "confirmPassword": "Abc123456",
  "nickname": "杨同学",
  "email": "yyf@example.com",
  "interestTagIds": [1, 4, 11],
  "learningLevel": "BEGINNER",
  "learningGoal": "半年内达到 Java 后端实习水平"
}
```
`interestTagIds` 至少 3 个（冷启动依据）。成功返回 `data.userId`。

### POST /auth/login

```json
{ "username": "student", "password": "student123" }
```

```json
{
  "code": 0,
  "data": {
    "token": "eyJhbGciOiJIUzI1NiJ9...",
    "expiresIn": 7200,
    "user": {
      "id": "3",
      "username": "student",
      "nickname": "杨同学",
      "avatar": null,
      "roles": ["STUDENT"]
    }
  }
}
```

失败：用户名或密码错误返回 `400 { "message": "用户名或密码错误" }`；
连续 5 次失败锁定 15 分钟，返回 `429 { "message": "尝试次数过多，请 15 分钟后再试" }`。

---

## 三、用户与画像 `/api/user`

| 方法 | 路径 | 说明 | 权限 |
|---|---|---|---|
| GET | `/user/profile` | 获取学习画像 | 登录 |
| PUT | `/user/profile` | 修改画像（水平/目标/时长） | 登录 |
| GET | `/user/interests` | 我的兴趣标签与权重 | 登录 |
| PUT | `/user/interests` | 更新兴趣标签 | 登录 |
| GET | `/user/statistics` | 学习统计（时长/完成数/连续天数） | 登录 |
| GET | `/user/favorites` | 我的收藏（分页） | 登录 |
| GET | `/user/history` | 学习历史（分页） | 登录 |

### GET /user/profile 响应

```json
{
  "code": 0,
  "data": {
    "userId": "3",
    "learningLevel": "INTERMEDIATE",
    "learningGoal": "半年内达到 Java 后端开发实习水平",
    "dailyMinutes": 120,
    "interests": [
      { "tagId": "1", "tagName": "Spring Boot", "weight": 0.85 },
      { "tagId": "4", "tagName": "MySQL", "weight": 0.70 }
    ],
    "preferredResourceType": ["VIDEO", "COURSE"],
    "profileSummary": "中级水平，主攻 Java 后端……",
    "behaviorCount": 12,
    "updateTime": "2026-12-10 10:20:00"
  }
}
```

---

## 四、学习资源 `/api/resources`

| 方法 | 路径 | 说明 | 权限 |
|---|---|---|---|
| GET | `/resources` | 资源列表（分类/难度/类型筛选 + 分页） | 公开 |
| GET | `/resources/search` | 关键词搜索（`?keyword=`） | 公开 |
| GET | `/resources/{id}` | 资源详情（浏览量+1） | 公开 |
| POST | `/resources` | 新增资源 | TEACHER |
| PUT | `/resources/{id}` | 修改资源 | TEACHER |
| DELETE | `/resources/{id}` | 逻辑删除 | TEACHER |
| PUT | `/resources/{id}/status` | 上下架 | TEACHER/ADMIN |
| GET  | `/categories/tree` | 分类树 | 公开 |
| POST/PUT/DELETE | `/categories/**` | 分类维护（FR-B7） | TEACHER/ADMIN |
| GET  | `/tags` | 标签列表 | 公开 |
| POST/PUT/DELETE | `/tags/**` | 标签维护 | TEACHER/ADMIN |

### GET /resources?categoryId=2&difficulty=2&pageNum=1&pageSize=10

```json
{
  "code": 0,
  "data": {
    "total": 8,
    "pageNum": 1,
    "pageSize": 10,
    "list": [
      {
        "id": "1",
        "title": "Spring Boot 入门到实战",
        "description": "从零搭建 REST 接口……",
        "coverUrl": "/covers/springboot.png",
        "resourceType": "COURSE",
        "difficulty": 2,
        "duration": 600,
        "score": 4.6,
        "viewCount": 1280,
        "tags": ["Spring Boot", "项目实战"]
      }
    ]
  }
}
```

### POST /resources（教师新增）

```json
{
  "title": "Redis 缓存设计实战",
  "description": "缓存穿透、击穿、雪崩的处理方案",
  "categoryId": "5",
  "resourceType": "VIDEO",
  "resourceUrl": "https://example.com/v/redis",
  "coverUrl": "/covers/redis.png",
  "difficulty": 3,
  "duration": 240,
  "tagIds": ["4", "5"]
}
```

---

## 五、行为与反馈 `/api/behaviors`

| 方法 | 路径 | 说明 | 权限 |
|---|---|---|---|
| POST | `/behaviors` | 上报行为 | 登录 |
| POST | `/behaviors/batch` | 批量上报（前端定时合并） | 登录 |
| POST | `/feedback` | 不感兴趣/屏蔽 | 登录 |
| DELETE | `/feedback/{resourceId}` | 取消反馈 | 登录 |

### POST /behaviors

```json
{
  "resourceId": "1",
  "behaviorType": "PLAY",
  "duration": 320,
  "behaviorValue": 1
}
```

| behaviorType | 含义 | 参考权重 |
|---|---|---|
| VIEW | 浏览详情 | 1 |
| PLAY | 播放/阅读 | 2 |
| LIKE | 点赞 | 3 |
| FAVORITE | 收藏 | 4 |
| RATE | 评分（`behaviorValue` 1~5） | 5 |
| COMPLETE | 完成学习 | 5 |

同一用户对同一资源的 `VIEW` 30 分钟内只记一次（Redis 去重）。

### POST /feedback

```json
{ "resourceId": "7", "feedbackType": "NOT_INTERESTED", "reason": "太难了" }
```
写入后 30 天内该资源不再出现在推荐结果中（`expire_time` 控制）。

---

## 六、推荐 `/api/recommendations`

| 方法 | 路径 | 说明 | 权限 |
|---|---|---|---|
| GET | `/recommendations` | 首页猜你喜欢 Top10 | 登录 |
| GET | `/recommendations/similar/{resourceId}` | 相似资源 5 条 | 公开 |
| POST | `/recommendations/click` | 按 exposureId 确认点击，重复上报不重复计数 | 登录 |

每次下发为每项分配独立展示编号。前端确认实际可见才计入展示量，点击先到时同时确认展示。展示确认接口及归属校验在第 4 步细化。

### GET /recommendations?scene=HOME&size=10

```json
{
  "code": 0,
  "data": {
    "scene": "HOME",
    "requestId": "req-1",
    "modelVersion": "rec-12",
    "configVersion": "cfg-4",
    "degraded": false,
    "list": [
      {
        "resourceId": "1",
        "title": "Spring Boot 入门到实战",
        "coverUrl": "/covers/springboot.png",
        "exposureId": "exp-1",
        "score": 0.865,
        "scores": { "cf": 0.82, "content": 0.91, "semantic": 0.88 },
        "reason": "与你收藏的《Java 集合框架原理精讲》相似"
      }
    ]
  }
}
```

**降级行为**　首次联调给 Python 推荐调用 300 ms 预算，超时不重试。Java 按兴趣和热门补足，复核发布状态和屏蔽项，返回 `data.degraded = true`。正常冷启动单独标记。

---

## 七、AI 助手 `/api/ai`

| 方法 | 路径 | 说明 | 权限 |
|---|---|---|---|
| POST | `/ai/chat` | 普通问答（一次性返回） | 登录 |
| POST | `/ai/chat/stream` | 流式问答（SSE） | 登录 |
| GET  | `/ai/conversations` | 会话列表 | 登录 |
| GET  | `/ai/conversations/{id}/messages` | 会话历史 | 登录 |
| DELETE | `/ai/conversations/{id}` | 删除会话 | 登录 |
| POST | `/ai/search-resources` | 自然语言找资源 | 登录 |
| POST | `/ai/summarize` | 资料总结与知识点提取（FR-D7，P0） | 登录且有资料访问权 |

### POST /ai/chat

```json
{
  "conversationId": null,
  "message": "MySQL 索引为什么用 B+ 树？",
  "useKnowledgeBase": true,
  "useProfile": true
}
```

```json
{
  "code": 0,
  "data": {
    "conversationId": "1001",
    "messageId": "5021",
    "answer": "B+ 树的非叶子节点只存键，扇出大……",
    "references": [
      {
        "documentId": "1",
        "documentName": "MySQL 索引与执行计划.md",
        "chunkId": "2301",
        "sectionTitle": "2.1 B+ 树结构",
        "score": 0.8421
      }
    ],
    "intent": "KNOWLEDGE_QA",
    "degraded": false
  }
}
```

**规则**：检索最高分低于阈值（建议 0.35）时，`answer` 明确说明"知识库中未找到相关依据"，不编造引用。

### POST /ai/chat/stream（SSE）

`Content-Type: text/event-stream`

```
event: meta
data: {"conversationId":"1001","references":[...]}

event: delta
data: {"content":"B+ 树的"}

event: done
data: {"messageId":"5021","tokenUsage":312}
```

流式为 P1。首字超时 10 秒则提示未完成，保留仍可访问的引用，不重复发起生成。

---

## 八、知识库 `/api/knowledge`

| 方法 | 路径 | 说明 | 权限 |
|---|---|---|---|
| POST | `/knowledge/documents` | 上传文档（multipart） | TEACHER |
| GET  | `/knowledge/documents` | 文档列表（含解析/索引状态） | TEACHER |
| GET  | `/knowledge/documents/{id}/chunks` | 查看切片 | TEACHER |
| POST | `/knowledge/documents/{id}/reindex` | 重新索引 | TEACHER |
| DELETE | `/knowledge/documents/{id}` | 删除文档及向量 | TEACHER |
| POST | `/knowledge/documents/{id}/analyze` | 提取标签、知识点和难度建议，教师确认后应用（FR-D8） | TEACHER |

上传限制：`pdf/docx/txt/md`，单文件 ≤ 20MB。

### 解析、索引与发布

| 对象 | 状态及含义 |
|---|---|
| 解析状态 | 0 待解析、1 解析中、2 成功、3 失败 |
| 索引状态 | 0 未索引、1 索引中、2 成功、3 失败 |
| 对外可检索 | Java 核对本次任务、片段清单和权限，提交生效修订号后才可检索 |

前端向 Java 查询文档状态。Java 按任务号向 Python 查询进度。新版本构建失败可重试，已撤销资料不能因重试而恢复可见。

---

## 九、学习计划 `/api/learning`

| 方法 | 路径 | 说明 | 权限 |
|---|---|---|---|
| POST | `/learning/goals` | 创建学习目标 | 登录 |
| GET  | `/learning/goals` | 目标列表 | 登录 |
| PUT  | `/learning/goals/{id}` | 修改目标 | 登录 |
| POST | `/learning/plans` | 手动创建计划 | 登录 |
| POST | `/learning/plans/generate` | **AI 生成计划** | 登录 |
| GET  | `/learning/plans` | 计划列表 | 登录 |
| GET  | `/learning/plans/{id}` | 计划详情（含任务） | 登录 |
| PUT  | `/learning/plans/{id}` | 修改计划 | 登录 |
| DELETE | `/learning/plans/{id}` | 删除计划 | 登录 |
| PUT  | `/learning/tasks/{id}` | 更新任务（改期/改名） | 登录 |
| PUT  | `/learning/tasks/{id}/finish` | 任务打卡 | 登录 |

### POST /learning/plans/generate

```json
{
  "goalId": "1",
  "goalText": "30 天内掌握 Spring Boot，能独立完成一个后端项目",
  "dailyMinutes": 120,
  "preferResourceTypes": ["VIDEO", "COURSE"]
}
```

```json
{
  "code": 0,
  "data": {
    "planId": "1",
    "planName": "30 天 Spring Boot 学习计划",
    "startDate": "2026-12-10",
    "endDate": "2027-01-08",
    "aiGenerated": true,
    "stages": [
      {
        "stageName": "第一阶段：基础准备",
        "items": [
          {
            "itemName": "Java 基础复习",
            "itemDesc": "回顾集合、异常、IO",
            "resourceId": "2",
            "planDate": "2026-12-10",
            "expectedMinutes": 60
          }
        ]
      }
    ]
  }
}
```

**保存前校验**　任务日期在计划区间内，时长为正整数，每日之和不超过当日预算。允许无资源任务，有关联时必须属于本次可见候选。校验失败在剩余时间内至多修正一次，模板须标记 `fallback = true` 并通过相同校验。

### PUT /learning/tasks/{id}/finish

```json
{ "actualMinutes": 75 }
```
仅首次完成时重算进度，空计划显示未开始。只有关联资源且达到资源完成条件才登记一次 `COMPLETE`，无资源任务只更新进度。

---

## 十、管理端 `/api/admin`

| 方法 | 路径 | 说明 | 权限 |
|---|---|---|---|
| GET | `/admin/users` | 用户列表（搜索/分页） | ADMIN |
| PUT | `/admin/users/{id}/status` | 禁用/启用 | ADMIN |
| PUT | `/admin/users/{id}/roles` | 分配角色 | ADMIN |
| PUT | `/admin/users/{id}/password` | 重置密码 | ADMIN |
| GET | `/admin/recommend-config` | 获取推荐参数 | ADMIN |
| PUT | `/admin/recommend-config/{id}` | 修改 α/β/γ 与策略 | ADMIN |
| POST | `/admin/evaluation/run` | **跑离线评测** | ADMIN |
| GET | `/admin/evaluation/results` | 评测结果历史 | ADMIN |
| GET | `/admin/dashboard/overview` | 看板总览 | ADMIN |
| GET | `/admin/dashboard/behavior-trend` | 行为趋势（7/30 天） | ADMIN |
| GET | `/admin/ai-logs` | AI 调用日志 | ADMIN |

### POST /admin/evaluation/run

提交与结果查询分开。以下第一段是提交参数，第二段是任务完成后读取历史结果的示例。提交成功先返回任务号和等待状态。

```json
{ "algorithmGroup": ["ITEM_CF", "CONTENT", "SEMANTIC", "HYBRID"], "k": 10, "evalRatio": 0.2 }
```

```json
{
  "code": 0,
  "data": {
    "taskId": "ev_20261210_01",
    "results": [
      { "algorithm": "ITEM_CF",  "precision": 0.1240, "recall": 0.0860, "f1": 0.1012, "ndcg": 0.1530, "coverage": 0.6120 },
      { "algorithm": "CONTENT",  "precision": 0.1180, "recall": 0.0790, "f1": 0.0947, "ndcg": 0.1420, "coverage": 0.8840 },
      { "algorithm": "SEMANTIC", "precision": 0.1310, "recall": 0.0900, "f1": 0.1069, "ndcg": 0.1610, "coverage": 0.9210 },
      { "algorithm": "HYBRID",   "precision": 0.1580, "recall": 0.1120, "f1": 0.1307, "ndcg": 0.1890, "coverage": 0.8730 }
    ]
  }
}
```
上表为**字段格式示例**，数值由实际运行产生，不得直接写入论文。

---

## 十一、内部 AI 服务接口（FastAPI，仅内网）

前缀 `/internal/ai`。服务凭证和链路号由 Java 传入，个人请求另带 `X-User-Id`。业务编号为字符串。内部时间带时区。以下为第 2 步的交换约定，任务与版本的正式字段、分页及管理操作在第 4 步补齐。

| 方法 | 路径 | 用途 | 初始等待预算 |
|---|---|---|---|
| POST | `/recommend` | 指定模型版本与当前权重，返回候选证据 | 300 ms，不自动重试 |
| POST | `/recommend/semantic` | 语义找资源 | 3 秒 |
| POST | `/profile/analyze` | 画像计算建议，Java 比较输入版本后保存 | 15 秒 |
| POST | `/rag/search` | 限定已授权文档修订，返回片段定位信息 | 3 秒 |
| POST | `/chat` | 仅用本次核验过的片段生成带引用的回答 | 含检索共 30 秒 |
| POST | `/chat/stream` | P1 流式对话 | 首字 10 秒，总计 120 秒 |
| POST | `/embedding` | 独立文本向量化 | 5 秒 |
| POST | `/plan/generate` | 按允许的候选生成草案 | 60 秒 |
| POST | `/document/summarize` | 摘要与知识点 | 60 秒 |
| POST | `/rag/ingest` | 文档原件、修订和切片参数 | 异步 |
| POST | `/recommend/build` | 推荐模型快照构建 | 异步 |
| POST | `/evaluate` | 仅对冻结实验数据运行评测 | 异步 |
| GET | `/tasks/{taskId}` | 查询三类后台任务状态 | 3 秒 |
| GET | `/tasks/{taskId}/result` | 按任务分批取回结果清单、片段或报告 | 每次传输 60 秒 |

### POST /recommend

```json
{
  "scene": "HOME",
  "limit": 30,
  "modelVersion": "rec-12",
  "configVersion": "cfg-4",
  "weights": {"cf": 0.4, "content": 0.3, "semantic": 0.3},
  "profile": {
    "revision": "p-9",
    "level": "BEGINNER",
    "goal": "学习 Java 服务端开发",
    "interests": [{"tagId": "4", "weight": 0.85}]
  },
  "recent": [{"resourceId": "2", "type": "FAVORITE", "at": "2026-12-10T09:00:00+08:00"}],
  "excludeIds": ["7"]
}
```

```json
{
  "code": 0,
  "message": "ok",
  "traceId": "demo-001",
  "data": {
    "modelVersion": "rec-12",
    "configVersion": "cfg-4",
    "list": [{
      "resourceId": "1",
      "resourceRevision": "r-3",
      "score": 0.865,
      "scores": {"cf": 0.82, "content": 0.91, "semantic": 0.88},
      "evidence": {"kind": "SIMILAR_FAVORITE", "resourceId": "2"}
    }]
  }
}
```

### POST /rag/search

```json
{
  "query": "MySQL 索引为什么用 B+ 树",
  "allowedDocuments": [{"documentId": "1", "revision": "d-2"}],
  "topK": 5,
  "minScore": 0.35
}
```

```json
{
  "code": 0,
  "message": "ok",
  "traceId": "demo-002",
  "data": {
    "hits": [{"documentId": "1", "revision": "d-2", "chunkIndex": 3, "score": 0.8421}]
  }
}
```

Java 依据文档、修订和片段序号查询已授权原文，映射到外部引用编号。缺少允许列表拒绝请求，空列表直接无命中。索引不可用与正常无命中分别处理。

### 后台任务传输

Java 使用 multipart 上传元数据和实际文件，不发送需要 Python 访问的本机路径。下例为 `/rag/ingest` 的元数据部分，实际请求还包含文件和完整摘要。

```json
{
  "taskId": "ing-101",
  "documentId": "1",
  "revision": "d-2",
  "fileType": "md",
  "chunkSize": 450,
  "overlap": 60
}
```

同号同摘要返回原任务。Python 返回任务号后，Java 轮询统一任务接口并校验结果。重建模型和评测分别使用在线快照和冻结的实验数据。

## 十二、跨服务错误码

| code | 含义 | Spring 侧处理 |
|---|---|---|
| 0 | 成功 | 校验返回结果和版本后组装业务响应 |
| 1001 | 参数校验失败 | 转 400，返回字段错误 |
| 2001 | 知识库无命中 | 200，前端展示"未找到依据" |
| 2002 | 向量索引未就绪 | 200，提示"知识库索引构建中" |
| 3001 | 模型超时/限流 | 降级：返回检索原文摘要 + 提示 |
| 3002 | 模型返回格式非法 | 剩余预算内最多修正一次，失败后按场景提示或提供已校验的模板 |
| 4001 | 服务间鉴权失败 | 内部返回 401，Java 记录告警，对外提示依赖不可用，不触发用户重新登录 |
| 5000 | 内部异常 | 记录 traceId，按场景降级或返回暂时不可用 |

---

## 十三、联调注意事项（踩坑清单）

1. **用户身份**　仅 Java 写入 `X-User-Id`，拒绝请求体内指定当前用户的 `userId`。访客只允许请求公开范围的相关推荐。
2. **超时**：Spring 调用 Python 必须显式设置连接/读超时，不要用默认值（默认可能无限等待）。
3. **SSE**：`/api/ai/chat/stream` 要关闭 Nginx 缓冲（`proxy_buffering off`），否则前端收不到实时分片。
4. **大整数**：所有 ID 序列化为字符串返回，避免前端精度问题。
5. **幂等**　外部操作按身份、操作与 `Idempotency-Key` 去重。内部按任务号与输入摘要去重，同号不同内容拒绝。
6. **上传**：文件类型白名单 + 大小限制 + 存储路径不使用原始文件名（防路径穿越）。
7. **日志**：AI 请求日志只记 token、耗时、状态，不记用户提问原文。

---

## 十四、与代码的对应关系

| 文档章节 | Spring 包 | FastAPI 模块 |
|---|---|---|
| 二、认证 | `com.learning.auth` | — |
| 三、用户画像 | `com.learning.user`、`com.learning.profile` | `app/profile` |
| 四、资源 | `com.learning.resource` | — |
| 五、行为 | `com.learning.behavior` | — |
| 六、推荐 | `com.learning.recommend` | `app/recommendation` |
| 七、AI | `com.learning.ai` | `app/agents`、`app/rag` |
| 八、知识库 | `com.learning.knowledge` | `app/rag` |
| 九、学习计划 | `com.learning.learning` | `app/learning_plan` |
| 十、管理端 | `com.learning.admin` | `app/evaluation` |
