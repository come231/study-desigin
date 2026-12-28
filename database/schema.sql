-- =============================================================
-- 个性化智能学习系统 数据库建表脚本
-- 数据库：intelligent_learning    MySQL 8.0    InnoDB    utf8mb4
-- 说明：
--   1. 面向新库，现有库先核对差异再迁移。共 31 张业务表，变更说明见 docs/数据库与接口落地清单.md
--   2. 不建物理外键：业务层用逻辑删除 + 事务保证一致性，
--      便于后面分表与数据迁移（答辩时按此口径解释）
--   3. 所有时间统一 DATETIME，应用层写入，避免时区歧义
--   4. 向量不进 MySQL：user_profile.interest_vector 只存画像摘要，
--      knowledge_chunk.vector_id 只存向量索引中的标识
-- =============================================================

CREATE DATABASE IF NOT EXISTS intelligent_learning
    DEFAULT CHARACTER SET utf8mb4
    DEFAULT COLLATE utf8mb4_0900_ai_ci;

USE intelligent_learning;

SET NAMES utf8mb4;


-- -------------------------------------------------------------
-- 一、用户与权限（3 张）
-- -------------------------------------------------------------

CREATE TABLE IF NOT EXISTS sys_role (
    id          BIGINT       NOT NULL AUTO_INCREMENT COMMENT '主键',
    role_code   VARCHAR(50)  NOT NULL COMMENT '角色编码：STUDENT/TEACHER/ADMIN',
    role_name   VARCHAR(50)  NOT NULL COMMENT '角色名称',
    description VARCHAR(255) DEFAULT NULL COMMENT '角色描述',
    sort        INT          NOT NULL DEFAULT 0 COMMENT '排序',
    create_time DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
    PRIMARY KEY (id),
    UNIQUE KEY uk_role_code (role_code)
) ENGINE = InnoDB DEFAULT CHARSET = utf8mb4 COMMENT = '角色表';

CREATE TABLE IF NOT EXISTS sys_user (
    id              BIGINT       NOT NULL AUTO_INCREMENT COMMENT '主键',
    username        VARCHAR(50)  NOT NULL COMMENT '登录名',
    password        VARCHAR(255) NOT NULL COMMENT 'BCrypt 加密后的密码',
    nickname        VARCHAR(50)  DEFAULT NULL COMMENT '昵称',
    email           VARCHAR(100) DEFAULT NULL COMMENT '邮箱',
    phone           VARCHAR(20)  DEFAULT NULL COMMENT '手机号',
    avatar          VARCHAR(500) DEFAULT NULL COMMENT '头像地址',
    status          TINYINT      NOT NULL DEFAULT 1 COMMENT '状态：1 正常 0 禁用',
    login_fail_count INT         NOT NULL DEFAULT 0 COMMENT '连续登录失败次数（Redis 为主，此处兜底）',
    last_login_time DATETIME     DEFAULT NULL COMMENT '最后登录时间',
    deleted         TINYINT      NOT NULL DEFAULT 0 COMMENT '逻辑删除：0 正常 1 已删',
    create_time     DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
    update_time     DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '更新时间',
    email_verified TINYINT NOT NULL DEFAULT 0,
    session_version BIGINT NOT NULL DEFAULT 0,
    locked_until DATETIME DEFAULT NULL,
    PRIMARY KEY (id),
    UNIQUE KEY uk_username (username),
    UNIQUE KEY uk_email (email),
    KEY idx_status (status)
) ENGINE = InnoDB DEFAULT CHARSET = utf8mb4 COMMENT = '用户表';

CREATE TABLE IF NOT EXISTS sys_user_role (
    id          BIGINT   NOT NULL AUTO_INCREMENT COMMENT '主键',
    user_id     BIGINT   NOT NULL COMMENT '用户 ID',
    role_id     BIGINT   NOT NULL COMMENT '角色 ID',
    create_time DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
    PRIMARY KEY (id),
    UNIQUE KEY uk_user_role (user_id, role_id),
    KEY idx_role_id (role_id)
) ENGINE = InnoDB DEFAULT CHARSET = utf8mb4 COMMENT = '用户角色关联表';

-- -------------------------------------------------------------
-- 二、用户画像（2 张）
-- -------------------------------------------------------------

CREATE TABLE IF NOT EXISTS user_profile (
    id                      BIGINT       NOT NULL AUTO_INCREMENT COMMENT '主键',
    user_id                 BIGINT       NOT NULL COMMENT '用户 ID',
    learning_level          VARCHAR(30)  DEFAULT 'BEGINNER' COMMENT '学习水平：BEGINNER/INTERMEDIATE/ADVANCED',
    learning_goal           VARCHAR(500) DEFAULT NULL COMMENT '学习目标（自然语言）',
    daily_minutes           INT          NOT NULL DEFAULT 60 COMMENT '每日可投入学习时长（分钟）',
    interest_vector         JSON         DEFAULT NULL COMMENT '兴趣画像摘要（标签→权重，非高维向量）',
    preferred_resource_type VARCHAR(100) DEFAULT NULL COMMENT '偏好资源类型，逗号分隔',
    profile_summary         TEXT         DEFAULT NULL COMMENT '画像文本摘要，用于拼 Prompt',
    behavior_count          INT          NOT NULL DEFAULT 0 COMMENT '累计行为条数，用于触发画像重算',
    update_time             DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '更新时间',
    profile_revision BIGINT NOT NULL DEFAULT 1,
    through_event_id BIGINT DEFAULT NULL,
    PRIMARY KEY (id),
    UNIQUE KEY uk_user_id (user_id)
) ENGINE = InnoDB DEFAULT CHARSET = utf8mb4 COMMENT = '用户学习画像表';

CREATE TABLE IF NOT EXISTS user_interest (
    id              BIGINT       NOT NULL AUTO_INCREMENT COMMENT '主键',
    user_id         BIGINT       NOT NULL COMMENT '用户 ID',
    tag_id          BIGINT       NOT NULL COMMENT '兴趣标签 ID',
    interest_weight DECIMAL(5,4) NOT NULL DEFAULT 0.5000 COMMENT '兴趣权重 0~1',
    source          VARCHAR(30)  NOT NULL DEFAULT 'MANUAL' COMMENT '来源：MANUAL 主动选择 / BEHAVIOR 行为分析',
    update_time     DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '更新时间',
    PRIMARY KEY (id),
    UNIQUE KEY uk_user_tag (user_id, tag_id),
    KEY idx_tag_id (tag_id)
) ENGINE = InnoDB DEFAULT CHARSET = utf8mb4 COMMENT = '用户兴趣标签表';

-- -------------------------------------------------------------
-- 三、学习资源（4 张）
-- -------------------------------------------------------------

CREATE TABLE IF NOT EXISTS resource_category (
    id          BIGINT       NOT NULL AUTO_INCREMENT COMMENT '主键',
    parent_id   BIGINT       NOT NULL DEFAULT 0 COMMENT '父级分类 ID，0 为一级',
    name        VARCHAR(100) NOT NULL COMMENT '分类名称',
    description VARCHAR(255) DEFAULT NULL COMMENT '分类描述',
    icon        VARCHAR(100) DEFAULT NULL COMMENT '图标',
    sort        INT          NOT NULL DEFAULT 0 COMMENT '排序',
    status      TINYINT      NOT NULL DEFAULT 1 COMMENT '状态：1 启用 0 停用',
    create_time DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
    PRIMARY KEY (id),
    KEY idx_parent_sort (parent_id, sort)
) ENGINE = InnoDB DEFAULT CHARSET = utf8mb4 COMMENT = '资源分类表';

CREATE TABLE IF NOT EXISTS learning_resource (
    id            BIGINT       NOT NULL AUTO_INCREMENT COMMENT '主键',
    title         VARCHAR(200) NOT NULL COMMENT '资源标题',
    description   TEXT         DEFAULT NULL COMMENT '资源简介（自写，不复制原文）',
    category_id   BIGINT       NOT NULL COMMENT '分类 ID',
    resource_type VARCHAR(30)  NOT NULL DEFAULT 'VIDEO' COMMENT '类型：VIDEO/DOC/BOOK/COURSE/LINK/EXERCISE',
    resource_url  VARCHAR(500) DEFAULT NULL COMMENT '资源地址（外链或文件地址）',
    cover_url     VARCHAR(500) DEFAULT NULL COMMENT '封面图',
    difficulty    TINYINT      NOT NULL DEFAULT 2 COMMENT '难度：1 入门 2 初级 3 中级 4 高级 5 专家',
    duration      INT          NOT NULL DEFAULT 0 COMMENT '学习时长（分钟）',
    language      VARCHAR(20)  NOT NULL DEFAULT 'zh' COMMENT '语言',
    status        TINYINT      NOT NULL DEFAULT 0 COMMENT '状态：0 待审核 1 已发布 2 下架',
    uploader_id   BIGINT       DEFAULT NULL COMMENT '上传者（教师）ID',
    view_count    INT          NOT NULL DEFAULT 0 COMMENT '浏览量',
    like_count    INT          NOT NULL DEFAULT 0 COMMENT '点赞数',
    favorite_count INT         NOT NULL DEFAULT 0 COMMENT '收藏数',
    score         DECIMAL(3,2) NOT NULL DEFAULT 0.00 COMMENT '平均评分 0~5',
    rate_count    INT          NOT NULL DEFAULT 0 COMMENT '评分人数',
    deleted       TINYINT      NOT NULL DEFAULT 0 COMMENT '逻辑删除',
    create_time   DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
    update_time   DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '更新时间',
    revision BIGINT NOT NULL DEFAULT 1,
    knowledge_points JSON DEFAULT NULL,
    PRIMARY KEY (id),
    KEY idx_category_status (category_id, status),
    KEY idx_uploader (uploader_id),
    KEY idx_status_time (status, create_time),
    KEY idx_difficulty (difficulty),
    FULLTEXT KEY ft_title_desc (title, description) WITH PARSER ngram
) ENGINE = InnoDB DEFAULT CHARSET = utf8mb4 COMMENT = '学习资源表';

CREATE TABLE IF NOT EXISTS resource_tag (
    id          BIGINT       NOT NULL AUTO_INCREMENT COMMENT '主键',
    name        VARCHAR(50)  NOT NULL COMMENT '标签名',
    tag_type    VARCHAR(30)  NOT NULL DEFAULT 'KNOWLEDGE' COMMENT '标签类别：KNOWLEDGE 知识点 / TECH 技术栈 / LEVEL 层次',
    description VARCHAR(255) DEFAULT NULL COMMENT '标签描述',
    use_count   INT          NOT NULL DEFAULT 0 COMMENT '被引用次数（排序与热门用）',
    create_time DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
    PRIMARY KEY (id),
    UNIQUE KEY uk_name (name),
    KEY idx_type (tag_type)
) ENGINE = InnoDB DEFAULT CHARSET = utf8mb4 COMMENT = '资源标签表';

CREATE TABLE IF NOT EXISTS resource_tag_rel (
    id          BIGINT       NOT NULL AUTO_INCREMENT COMMENT '主键',
    resource_id BIGINT       NOT NULL COMMENT '资源 ID',
    tag_id      BIGINT       NOT NULL COMMENT '标签 ID',
    weight      DECIMAL(5,4) NOT NULL DEFAULT 1.0000 COMMENT '标签权重（AI 自动打标可低于 1）',
    source      VARCHAR(20)  NOT NULL DEFAULT 'MANUAL' COMMENT '来源：MANUAL/AI',
    create_time DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
    PRIMARY KEY (id),
    UNIQUE KEY uk_resource_tag (resource_id, tag_id),
    KEY idx_tag_id (tag_id)
) ENGINE = InnoDB DEFAULT CHARSET = utf8mb4 COMMENT = '资源标签关联表';

-- -------------------------------------------------------------
-- 四、行为数据（2 张）—— 推荐算法的数据基础
-- -------------------------------------------------------------

CREATE TABLE IF NOT EXISTS user_behavior (
    id             BIGINT       NOT NULL AUTO_INCREMENT COMMENT '主键',
    user_id        BIGINT       NOT NULL COMMENT '用户 ID',
    resource_id    BIGINT       NOT NULL COMMENT '资源 ID',
    behavior_type  VARCHAR(30)  NOT NULL COMMENT 'VIEW/PLAY/CLICK/LIKE/UNLIKE/FAVORITE/UNFAVORITE/RATE/COMPLETE',
    behavior_value DECIMAL(8,4) NOT NULL DEFAULT 1.0000 COMMENT '行为数值（评分 1~5，其余为时长或 1）',
    duration       INT          NOT NULL DEFAULT 0 COMMENT '本次学习时长（秒）',
    source         VARCHAR(20)  NOT NULL DEFAULT 'REAL' COMMENT '数据来源：REAL 真实 / SIMULATED 模拟（实验用）',
    create_time    DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '行为发生时间',
    event_key VARCHAR(80) DEFAULT NULL,
    UNIQUE KEY uk_event (user_id,event_key),
    PRIMARY KEY (id),
    KEY idx_user_time (user_id, create_time),
    KEY idx_resource_type_time (resource_id, behavior_type, create_time),
    KEY idx_type_time (behavior_type, create_time)
) ENGINE = InnoDB DEFAULT CHARSET = utf8mb4 COMMENT = '用户行为记录表';

CREATE TABLE IF NOT EXISTS user_feedback (
    id            BIGINT       NOT NULL AUTO_INCREMENT COMMENT '主键',
    user_id       BIGINT       NOT NULL COMMENT '用户 ID',
    resource_id   BIGINT       NOT NULL COMMENT '资源 ID',
    feedback_type VARCHAR(30)  NOT NULL DEFAULT 'NOT_INTERESTED' COMMENT '类型：NOT_INTERESTED/DISLIKE/BLOCK',
    reason        VARCHAR(255) DEFAULT NULL COMMENT '用户填写的原因',
    expire_time   DATETIME     DEFAULT NULL COMMENT '失效时间，NULL 表示永久',
    create_time   DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
    PRIMARY KEY (id),
    UNIQUE KEY uk_user_resource_type (user_id, resource_id, feedback_type),
    KEY idx_user_expire (user_id, expire_time)
) ENGINE = InnoDB DEFAULT CHARSET = utf8mb4 COMMENT = '用户负反馈表';

-- -------------------------------------------------------------
-- 五、知识库（2 张）—— RAG 的数据基础
-- -------------------------------------------------------------

CREATE TABLE IF NOT EXISTS knowledge_document (
    id           BIGINT       NOT NULL AUTO_INCREMENT COMMENT '主键',
    resource_id  BIGINT       DEFAULT NULL COMMENT '关联学习资源 ID，可空',
    uploader_id  BIGINT       DEFAULT NULL COMMENT '上传者 ID',
    document_name VARCHAR(200) NOT NULL COMMENT '文档名称',
    file_url     VARCHAR(500) NOT NULL COMMENT '文件地址',
    file_type    VARCHAR(20)  NOT NULL COMMENT '文件格式：pdf/docx/txt/md',
    file_size    BIGINT       NOT NULL DEFAULT 0 COMMENT '文件大小（字节）',
    parse_status TINYINT      NOT NULL DEFAULT 0 COMMENT '解析状态：0 待解析 1 解析中 2 成功 3 失败',
    index_status TINYINT      NOT NULL DEFAULT 0 COMMENT '索引状态：0 未索引 1 索引中 2 已索引 3 失败',
    chunk_count  INT          NOT NULL DEFAULT 0 COMMENT '切片数量',
    error_msg    VARCHAR(500) DEFAULT NULL COMMENT '失败原因',
    deleted      TINYINT      NOT NULL DEFAULT 0 COMMENT '逻辑删除',
    create_time  DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '上传时间',
    update_time  DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '更新时间',
    active_revision BIGINT DEFAULT NULL,
    requested_revision BIGINT NOT NULL DEFAULT 1,
    access_scope VARCHAR(20) NOT NULL DEFAULT 'OWNER',
    PRIMARY KEY (id),
    KEY idx_resource (resource_id),
    KEY idx_status (parse_status, index_status)
) ENGINE = InnoDB DEFAULT CHARSET = utf8mb4 COMMENT = '知识库文档表';

CREATE TABLE IF NOT EXISTS knowledge_chunk (
    id            BIGINT       NOT NULL AUTO_INCREMENT COMMENT '主键',
    document_id   BIGINT       NOT NULL COMMENT '文档 ID',
    resource_id   BIGINT       DEFAULT NULL COMMENT '冗余资源 ID，便于按资源过滤召回',
    chunk_index   INT          NOT NULL COMMENT '片段序号，从 0 开始',
    chunk_content TEXT         NOT NULL COMMENT '片段正文',
    page_number   INT          DEFAULT NULL COMMENT '所属页码（PDF）',
    section_title VARCHAR(200) DEFAULT NULL COMMENT '所属章节标题，用于生成引用',
    vector_id     VARCHAR(100) NOT NULL COMMENT '向量索引中的标识（FAISS 行号或 UUID）',
    token_count   INT          NOT NULL DEFAULT 0 COMMENT 'Token 数（近似）',
    embedding_model VARCHAR(100) DEFAULT NULL COMMENT '生成该向量的模型名，换模型时用于判断是否失效',
    create_time   DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
    revision BIGINT NOT NULL DEFAULT 1,
    PRIMARY KEY (id),
    UNIQUE KEY uk_doc_chunk (document_id, revision, chunk_index),
    KEY idx_vector_id (vector_id),
    KEY idx_resource (resource_id)
) ENGINE = InnoDB DEFAULT CHARSET = utf8mb4 COMMENT = '知识片段表';

-- -------------------------------------------------------------
-- 六、AI 会话（2 张）
-- -------------------------------------------------------------

CREATE TABLE IF NOT EXISTS ai_conversation (
    id                BIGINT       NOT NULL AUTO_INCREMENT COMMENT '主键',
    user_id           BIGINT       NOT NULL COMMENT '用户 ID',
    title             VARCHAR(200) NOT NULL DEFAULT '新的对话' COMMENT '会话标题',
    conversation_type VARCHAR(30)  NOT NULL DEFAULT 'QA' COMMENT '类型：QA 问答 / SEARCH 找资源 / PLAN 规划',
    message_count     INT          NOT NULL DEFAULT 0 COMMENT '消息条数',
    deleted           TINYINT      NOT NULL DEFAULT 0 COMMENT '逻辑删除',
    create_time       DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
    update_time       DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '更新时间',
    PRIMARY KEY (id),
    KEY idx_user_time (user_id, update_time)
) ENGINE = InnoDB DEFAULT CHARSET = utf8mb4 COMMENT = 'AI 会话表';

CREATE TABLE IF NOT EXISTS ai_message (
    id              BIGINT   NOT NULL AUTO_INCREMENT COMMENT '主键',
    conversation_id BIGINT   NOT NULL COMMENT '会话 ID',
    role            VARCHAR(20) NOT NULL COMMENT '角色：user/assistant/tool',
    content         TEXT     NOT NULL COMMENT '消息内容',
    tool_name       VARCHAR(100) DEFAULT NULL COMMENT '工具调用名（role=tool 时）',
    reference_data  JSON     DEFAULT NULL COMMENT '引用来源：文档名/片段 ID/相似度',
    token_usage     INT      NOT NULL DEFAULT 0 COMMENT 'Token 消耗',
    latency_ms      INT      NOT NULL DEFAULT 0 COMMENT '耗时（毫秒）',
    create_time     DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
    PRIMARY KEY (id),
    KEY idx_conversation (conversation_id, id)
) ENGINE = InnoDB DEFAULT CHARSET = utf8mb4 COMMENT = 'AI 消息表';

-- -------------------------------------------------------------
-- 七、学习计划（3 张）
-- -------------------------------------------------------------

CREATE TABLE IF NOT EXISTS learning_goal (
    id           BIGINT       NOT NULL AUTO_INCREMENT COMMENT '主键',
    user_id      BIGINT       NOT NULL COMMENT '用户 ID',
    goal_name    VARCHAR(200) NOT NULL COMMENT '目标名称',
    goal_desc    VARCHAR(500) DEFAULT NULL COMMENT '目标描述',
    target_date  DATE         DEFAULT NULL COMMENT '期望完成日期',
    status       TINYINT      NOT NULL DEFAULT 1 COMMENT '状态：1 进行中 2 已完成 3 已放弃',
    create_time  DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
    update_time  DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '更新时间',
    daily_minutes INT NOT NULL DEFAULT 60,
    PRIMARY KEY (id),
    KEY idx_user_status (user_id, status)
) ENGINE = InnoDB DEFAULT CHARSET = utf8mb4 COMMENT = '学习目标表';

CREATE TABLE IF NOT EXISTS learning_plan (
    id           BIGINT       NOT NULL AUTO_INCREMENT COMMENT '主键',
    user_id      BIGINT       NOT NULL COMMENT '用户 ID',
    goal_id      BIGINT       DEFAULT NULL COMMENT '关联目标 ID',
    plan_name    VARCHAR(200) NOT NULL COMMENT '计划名称',
    start_date   DATE         NOT NULL COMMENT '开始日期',
    end_date     DATE         NOT NULL COMMENT '结束日期',
    total_items  INT          NOT NULL DEFAULT 0 COMMENT '任务总数（冗余，避免每次 count）',
    done_items   INT          NOT NULL DEFAULT 0 COMMENT '已完成任务数',
    progress     DECIMAL(5,2) NOT NULL DEFAULT 0.00 COMMENT '完成率 0~100',
    plan_status  TINYINT      NOT NULL DEFAULT 1 COMMENT '状态：1 进行中 2 已完成 3 已放弃',
    ai_generated TINYINT      NOT NULL DEFAULT 0 COMMENT '是否由 AI 生成：0 手动 1 AI',
    deleted      TINYINT      NOT NULL DEFAULT 0 COMMENT '逻辑删除',
    create_time  DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
    update_time  DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '更新时间',
    generation_key VARCHAR(80) DEFAULT NULL,
    generation_source VARCHAR(16) NOT NULL DEFAULT 'MANUAL',
    UNIQUE KEY uk_plan_request (user_id,generation_key),
    PRIMARY KEY (id),
    KEY idx_user_status (user_id, plan_status),
    KEY idx_goal (goal_id)
) ENGINE = InnoDB DEFAULT CHARSET = utf8mb4 COMMENT = '学习计划表';

CREATE TABLE IF NOT EXISTS learning_plan_item (
    id               BIGINT       NOT NULL AUTO_INCREMENT COMMENT '主键',
    plan_id          BIGINT       NOT NULL COMMENT '计划 ID',
    stage_name       VARCHAR(100) DEFAULT NULL COMMENT '所属阶段名（如"基础准备"）',
    item_name        VARCHAR(200) NOT NULL COMMENT '任务名称',
    item_desc        VARCHAR(500) DEFAULT NULL COMMENT '任务说明',
    resource_id      BIGINT       DEFAULT NULL COMMENT '关联学习资源',
    plan_date        DATE         NOT NULL COMMENT '计划日期',
    expected_minutes INT          NOT NULL DEFAULT 60 COMMENT '预计时长（分钟）',
    actual_minutes   INT          NOT NULL DEFAULT 0 COMMENT '实际时长（分钟）',
    status           TINYINT      NOT NULL DEFAULT 0 COMMENT '状态：0 未开始 1 进行中 2 已完成 3 已跳过',
    sort             INT          NOT NULL DEFAULT 0 COMMENT '同日排序',
    finish_time      DATETIME     DEFAULT NULL COMMENT '完成时间',
    create_time      DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
    PRIMARY KEY (id),
    KEY idx_plan_date (plan_id, plan_date),
    KEY idx_resource (resource_id)
) ENGINE = InnoDB DEFAULT CHARSET = utf8mb4 COMMENT = '学习任务表';

-- -------------------------------------------------------------
-- 八、推荐与系统（4 张）
-- -------------------------------------------------------------

CREATE TABLE IF NOT EXISTS recommendation_config (
    id          BIGINT       NOT NULL AUTO_INCREMENT COMMENT '主键',
    config_name VARCHAR(100) NOT NULL COMMENT '配置名',
    alpha_cf    DECIMAL(5,4) NOT NULL DEFAULT 0.4000 COMMENT '协同过滤权重 α',
    beta_content DECIMAL(5,4) NOT NULL DEFAULT 0.3000 COMMENT '内容推荐权重 β',
    gamma_semantic DECIMAL(5,4) NOT NULL DEFAULT 0.3000 COMMENT '语义推荐权重 γ',
    top_n       INT          NOT NULL DEFAULT 10 COMMENT '返回条数',
    cold_start_strategy VARCHAR(50) NOT NULL DEFAULT 'TAG' COMMENT '冷启动策略：HOT/TAG',
    is_active   TINYINT      NOT NULL DEFAULT 1 COMMENT '是否启用：1 是 0 否',
    remark      VARCHAR(255) DEFAULT NULL COMMENT '备注',
    create_time DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
    update_time DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '更新时间',
    config_version VARCHAR(50) NOT NULL UNIQUE,
    CHECK(alpha_cf >= 0 AND beta_content >= 0 AND gamma_semantic >= 0 AND alpha_cf+beta_content+gamma_semantic=1),
    PRIMARY KEY (id),
    KEY idx_active (is_active)
) ENGINE = InnoDB DEFAULT CHARSET = utf8mb4 COMMENT = '推荐参数配置表';

CREATE TABLE IF NOT EXISTS recommendation_log (
    id                BIGINT       NOT NULL AUTO_INCREMENT COMMENT '主键',
    user_id           BIGINT       NOT NULL COMMENT '用户 ID',
    resource_id       BIGINT       NOT NULL COMMENT '推荐资源 ID',
    recommend_scene   VARCHAR(30)  NOT NULL DEFAULT 'HOME' COMMENT '场景：HOME/SIMILAR/AI_SEARCH',
    rank_no           INT          NOT NULL DEFAULT 0 COMMENT '本次推荐中的排名',
    cf_score          DECIMAL(8,4) NOT NULL DEFAULT 0.0000 COMMENT '协同过滤得分',
    content_score     DECIMAL(8,4) NOT NULL DEFAULT 0.0000 COMMENT '内容推荐得分',
    semantic_score    DECIMAL(8,4) NOT NULL DEFAULT 0.0000 COMMENT '语义得分',
    final_score       DECIMAL(8,4) NOT NULL DEFAULT 0.0000 COMMENT '融合后得分',
    reason            VARCHAR(255) DEFAULT NULL COMMENT '推荐理由文本',
    algorithm_version VARCHAR(50)  NOT NULL DEFAULT 'v1' COMMENT '算法版本，便于对比实验',
    config_id         BIGINT       DEFAULT NULL COMMENT '使用的配置 ID',
    clicked           TINYINT      NOT NULL DEFAULT 0 COMMENT '是否被点击：0 否 1 是（线上点击率）',
    create_time       DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '推荐时间',
    request_id VARCHAR(64) NOT NULL,
    exposure_id VARCHAR(64) NOT NULL,
    shown_at DATETIME DEFAULT NULL,
    clicked_at DATETIME DEFAULT NULL,
    degraded TINYINT NOT NULL DEFAULT 0,
    UNIQUE KEY uk_exposure (exposure_id),
    UNIQUE KEY uk_request_resource (request_id,resource_id),
    PRIMARY KEY (id),
    KEY idx_user_time (user_id, create_time),
    KEY idx_scene_time (recommend_scene, create_time),
    KEY idx_resource (resource_id)
) ENGINE = InnoDB DEFAULT CHARSET = utf8mb4 COMMENT = '推荐结果日志表';

CREATE TABLE IF NOT EXISTS ai_call_log (
    id                BIGINT       NOT NULL AUTO_INCREMENT COMMENT '主键',
    user_id           BIGINT       DEFAULT NULL COMMENT '用户 ID',
    scene             VARCHAR(50)  NOT NULL COMMENT '场景：CHAT/EMBED/SUMMARY/PLAN/SEARCH',
    model_name        VARCHAR(100) DEFAULT NULL COMMENT '模型名',
    prompt_tokens     INT          NOT NULL DEFAULT 0 COMMENT '输入 token',
    completion_tokens INT          NOT NULL DEFAULT 0 COMMENT '输出 token',
    latency_ms        INT          NOT NULL DEFAULT 0 COMMENT '总耗时',
    first_token_ms    INT          NOT NULL DEFAULT 0 COMMENT '首 token 耗时（流式）',
    status            TINYINT      NOT NULL DEFAULT 1 COMMENT '状态：1 成功 0 失败',
    error_msg         VARCHAR(500) DEFAULT NULL COMMENT '失败原因',
    trace_id          VARCHAR(64)  DEFAULT NULL COMMENT '链路追踪 ID',
    create_time       DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '调用时间',
    PRIMARY KEY (id),
    KEY idx_scene_time (scene, create_time),
    KEY idx_user (user_id),
    KEY idx_trace (trace_id)
) ENGINE = InnoDB DEFAULT CHARSET = utf8mb4 COMMENT = 'AI 调用日志表（不含用户原文，防隐私泄露）';

CREATE TABLE IF NOT EXISTS system_operation_log (
    id          BIGINT       NOT NULL AUTO_INCREMENT COMMENT '主键',
    user_id     BIGINT       DEFAULT NULL COMMENT '操作人 ID',
    username    VARCHAR(50)  DEFAULT NULL COMMENT '操作人用户名',
    module      VARCHAR(50)  NOT NULL COMMENT '模块：AUTH/RESOURCE/KNOWLEDGE/USER/CONFIG',
    action      VARCHAR(100) NOT NULL COMMENT '操作：LOGIN/CREATE/UPDATE/DELETE/EVALUATE',
    request_uri VARCHAR(255) DEFAULT NULL COMMENT '请求地址',
    request_method VARCHAR(10) DEFAULT NULL COMMENT '请求方法',
    params      JSON         DEFAULT NULL COMMENT '请求参数（脱敏后）',
    result      TINYINT      NOT NULL DEFAULT 1 COMMENT '结果：1 成功 0 失败',
    ip          VARCHAR(64)  DEFAULT NULL COMMENT '客户端 IP',
    cost_ms     INT          NOT NULL DEFAULT 0 COMMENT '耗时',
    create_time DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '操作时间',
    PRIMARY KEY (id),
    KEY idx_user_time (user_id, create_time),
    KEY idx_module_time (module, create_time)
) ENGINE = InnoDB DEFAULT CHARSET = utf8mb4 COMMENT = '系统操作日志表';



-- =============================================================
-- 原有表清单（22 张，另见下方新增的 9 张）
--   用户权限：sys_user、sys_role、sys_user_role
--   用户画像：user_profile、user_interest
--   资源管理：learning_resource、resource_category、resource_tag、resource_tag_rel
--   行为数据：user_behavior、user_feedback
--   知识库：  knowledge_document、knowledge_chunk
--   AI 会话： ai_conversation、ai_message
--   学习计划：learning_goal、learning_plan、learning_plan_item
--   推荐系统：recommendation_config、recommendation_log
--   系统管理：ai_call_log、system_operation_log
-- =============================================================

-- 九、当前状态、任务与版本。历史事件只追加，撤销不抹除历史。
CREATE TABLE IF NOT EXISTS resource_interaction (
    user_id BIGINT NOT NULL, resource_id BIGINT NOT NULL,
    liked TINYINT NOT NULL DEFAULT 0, favorite TINYINT NOT NULL DEFAULT 0,
    rating TINYINT DEFAULT NULL, completed TINYINT NOT NULL DEFAULT 0,
    updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY(user_id,resource_id), CHECK(rating BETWEEN 1 AND 5),
    KEY idx_favorites(user_id,favorite,updated_at)
) ENGINE=InnoDB;
CREATE TABLE IF NOT EXISTS verification_challenge (
    id VARCHAR(64) PRIMARY KEY, user_id BIGINT NOT NULL, purpose VARCHAR(24) NOT NULL,
    code_digest CHAR(64) NOT NULL, expires_at DATETIME NOT NULL, consumed_at DATETIME,
    attempts INT NOT NULL DEFAULT 0, KEY idx_verification(user_id,purpose,expires_at)
) ENGINE=InnoDB;
CREATE TABLE IF NOT EXISTS knowledge_revision (
    document_id BIGINT NOT NULL, revision BIGINT NOT NULL, file_ref VARCHAR(500) NOT NULL,
    sha256 CHAR(64) NOT NULL, embedding_model VARCHAR(120) NOT NULL, dimension INT,
    chunk_count INT DEFAULT 0, status VARCHAR(24) NOT NULL, created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY(document_id,revision)
) ENGINE=InnoDB;
CREATE TABLE IF NOT EXISTS async_task (
    task_id VARCHAR(64) PRIMARY KEY, actor_id BIGINT NOT NULL, operation VARCHAR(32) NOT NULL,
    request_key VARCHAR(80) NOT NULL, target_id VARCHAR(64), target_revision BIGINT,
    input_digest CHAR(64), input_ref VARCHAR(500), result_ref VARCHAR(500), retry_of VARCHAR(64),
    status VARCHAR(24) NOT NULL, progress INT DEFAULT 0, error_message VARCHAR(500),
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP, updated_at DATETIME DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    UNIQUE KEY uk_request(actor_id,operation,request_key), KEY idx_pending(status,updated_at)
) ENGINE=InnoDB;
CREATE TABLE IF NOT EXISTS data_snapshot (
    snapshot_id VARCHAR(64) PRIMARY KEY, purpose VARCHAR(16) NOT NULL, source VARCHAR(16) NOT NULL,
    cutoff_at DATETIME NOT NULL, manifest JSON NOT NULL, digest CHAR(64) NOT NULL, file_ref VARCHAR(500) NOT NULL
) ENGINE=InnoDB;
CREATE TABLE IF NOT EXISTS model_release (
    version_id VARCHAR(64) PRIMARY KEY, snapshot_id VARCHAR(64) NOT NULL, task_id VARCHAR(64) UNIQUE NOT NULL,
    algorithm VARCHAR(64) NOT NULL, status VARCHAR(20) NOT NULL, artifact_digest CHAR(64) NOT NULL,
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP
) ENGINE=InnoDB;
CREATE TABLE IF NOT EXISTS service_version (
    scene VARCHAR(40) PRIMARY KEY, active_version VARCHAR(64), previous_version VARCHAR(64),
    pending_task_id VARCHAR(64), revision BIGINT NOT NULL DEFAULT 0
) ENGINE=InnoDB;
CREATE TABLE IF NOT EXISTS ai_model_config (
    alias_name VARCHAR(64) PRIMARY KEY, model_name VARCHAR(120) NOT NULL, purpose VARCHAR(32) NOT NULL,
    secret_ref VARCHAR(100), enabled TINYINT NOT NULL DEFAULT 0, revision BIGINT NOT NULL DEFAULT 1,
    checked_at DATETIME, last_status VARCHAR(24)
) ENGINE=InnoDB;
CREATE TABLE IF NOT EXISTS evaluation_result (
    task_id VARCHAR(64) NOT NULL, algorithm VARCHAR(64) NOT NULL, k_value INT NOT NULL,
    snapshot_id VARCHAR(64) NOT NULL, version_id VARCHAR(64) NOT NULL, parameters JSON NOT NULL,
    metrics JSON NOT NULL, evaluated_users INT NOT NULL, created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY(task_id,algorithm,k_value), KEY idx_eval(snapshot_id,created_at)
) ENGINE=InnoDB;
