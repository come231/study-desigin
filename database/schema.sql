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
