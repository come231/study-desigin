-- =============================================================
-- 个性化智能学习系统 初始化数据脚本
-- 依赖：先执行 schema.sql
-- 用途：开发/演示环境的基础字典数据 + 少量示例数据
-- 注意：
--   1. 账号密码为 BCrypt(10) 加密，明文见下表，正式上线必须修改
--   2. 示例资源只保存元数据与外链，不存储受版权保护的原文
-- =============================================================

USE intelligent_learning;
SET NAMES utf8mb4;

-- -------------------------------------------------------------
-- 1. 角色
-- -------------------------------------------------------------
INSERT INTO sys_role (id, role_code, role_name, description, sort) VALUES
(1, 'STUDENT', '普通学习者', '浏览资源、获取推荐、使用 AI 助手与学习计划', 1),
(2, 'TEACHER', '教师/内容运营', '管理学习资源、分类标签与知识库', 2),
(3, 'ADMIN',   '系统管理员',   '用户权限、推荐配置、模型管理、评测与看板', 3);

-- -------------------------------------------------------------
-- 2. 演示账号（明文：admin123 / teacher123 / student123）
-- -------------------------------------------------------------
INSERT INTO sys_user (id, username, password, nickname, email, status) VALUES
(1, 'admin',   '$2b$10$CrPb7ZJkw/QNBhC4/GNgtO36o8AUvwDSIfqFGrxMEpep6/gwmQLaG', '系统管理员', 'admin@example.com',   1),
(2, 'teacher', '$2b$10$2cFije42k3o3gW/ou8L4qeekvLmjCikkfKh1RJJOFs8nKRqnKDwZC', '王老师',     'teacher@example.com', 1),
(3, 'student', '$2b$10$arFKIG5qRCRcVMS8p9/eW.lZ7togirw/i0cov.Gf5muMz4g2XR69m', '杨同学',     'student@example.com', 1);

INSERT INTO sys_user_role (user_id, role_id) VALUES (1, 3), (2, 2), (3, 1);

-- -------------------------------------------------------------
-- 3. 分类（两级）
-- -------------------------------------------------------------
INSERT INTO resource_category (id, parent_id, name, description, sort, status) VALUES
(1,  0, '编程开发', '编程语言与工程实践', 1, 1),
(2,  1, 'Java',     'Java 语言与生态',     1, 1),
(3,  1, 'Python',   'Python 语言与数据方向', 2, 1),
(4,  1, 'Web 前端', 'HTML/CSS/JS 与框架',  3, 1),
(5,  1, '数据库',   'MySQL、Redis 等',      4, 1),
(6,  0, '考研学习', '考研公共课与专业课',   2, 1),
(7,  6, '考研数学', '高数、线代、概率',     1, 1),
(8,  6, '考研英语', '词汇、阅读、写作',     2, 1),
(9,  0, '外语学习', '通用外语能力',         3, 1),
(10, 9, '英语四六级', 'CET-4 / CET-6',      1, 1);

-- -------------------------------------------------------------
-- 4. 标签
-- -------------------------------------------------------------
INSERT INTO resource_tag (id, name, tag_type, description) VALUES
(1,  'Spring Boot',  'TECH',      'Spring 全家桶快速开发'),
(2,  'Spring',       'TECH',      'Spring 核心容器'),
(3,  'MyBatis',      'TECH',      '持久层框架'),
(4,  'MySQL',        'TECH',      '关系型数据库'),
(5,  'Redis',        'TECH',      '内存缓存'),
(6,  'Vue',          'TECH',      '前端框架'),
(7,  'Java 基础',    'KNOWLEDGE', '语法、集合、异常'),
(8,  '集合框架',     'KNOWLEDGE', 'List/Map/Set 原理'),
(9,  'JVM',          'KNOWLEDGE', '内存模型与垃圾回收'),
(10, '并发编程',     'KNOWLEDGE', '线程、锁、线程池'),
(11, '数据结构',     'KNOWLEDGE', '线性表、树、图'),
(12, '算法',         'KNOWLEDGE', '排序、查找、动态规划'),
(13, '项目实战',     'LEVEL',     '完整项目案例'),
(14, '入门',         'LEVEL',     '零基础可学'),
(15, '面试',         'LEVEL',     '求职面试相关'),
(16, '数据库设计',   'KNOWLEDGE', '范式、索引、事务');

-- -------------------------------------------------------------
-- 5. 推荐参数默认配置
-- -------------------------------------------------------------
INSERT INTO recommendation_config
(id, config_name, alpha_cf, beta_content, gamma_semantic, top_n, cold_start_strategy, is_active, config_version, remark)
VALUES
(1, '默认配置', 0.4000, 0.3000, 0.3000, 10, 'TAG', 1, 'cfg-1', '论文实验基线：ItemCF 0.4 / 内容 0.3 / 语义 0.3');

-- -------------------------------------------------------------
-- 6. 示例资源（仅元数据 + 外链，不存原文）
-- -------------------------------------------------------------
INSERT INTO learning_resource
(id, title, description, category_id, resource_type, resource_url, difficulty, duration, status, uploader_id, view_count, score) VALUES
(1, 'Spring Boot 入门到实战', '从零搭建 REST 接口，覆盖自动配置、依赖注入与分层开发。', 2, 'COURSE', 'https://example.com/c/springboot', 2, 600, 1, 2, 1280, 4.60),
(2, 'Java 集合框架原理精讲', 'ArrayList、HashMap、ConcurrentHashMap 的底层实现与常见面试题。', 2, 'VIDEO',  'https://example.com/v/java-collection', 3, 300, 1, 2, 960, 4.70),
(3, 'MySQL 索引与执行计划',  'B+ 树索引结构、最左前缀、EXPLAIN 实战调优。', 5, 'DOC',    'https://example.com/d/mysql-index', 3, 180, 1, 2, 870, 4.50),
(4, 'Redis 缓存设计实战',    '缓存穿透、击穿、雪崩的处理方案与代码实现。', 5, 'VIDEO',  'https://example.com/v/redis', 3, 240, 1, 2, 640, 4.40),
(5, 'Vue 3 组合式 API 教程', 'setup 语法、响应式原理与组件通信。', 4, 'COURSE', 'https://example.com/c/vue3', 2, 420, 1, 2, 730, 4.30),
(6, '数据结构与算法基础',    '线性表、树、排序、动态规划的系统梳理。', 2, 'COURSE', 'https://example.com/c/ds', 2, 900, 1, 2, 1520, 4.80),
(7, 'Java 后端面试 100 题',  '覆盖 JVM、并发、框架、数据库的高频面试题解析。', 2, 'DOC',    'https://example.com/d/java-interview', 4, 200, 1, 2, 2100, 4.60),
(8, '考研数学高数强化',      '极限、导数、积分的题型归纳与真题讲解。', 7, 'VIDEO',  'https://example.com/v/math', 4, 1200, 1, 2, 890, 4.40);

INSERT INTO resource_tag_rel (resource_id, tag_id) VALUES
(1, 1), (1, 2), (1, 3), (1, 13), (1, 14),
(2, 7), (2, 8), (2, 15),
(3, 4), (3, 16),
(4, 5), (4, 4),
(5, 6), (5, 14),
(6, 11), (6, 12), (6, 14),
(7, 9), (7, 10), (7, 15),
(8, 12);

-- -------------------------------------------------------------
-- 7. 演示用户画像与兴趣
-- -------------------------------------------------------------
INSERT INTO user_profile
(user_id, learning_level, learning_goal, daily_minutes, interest_vector, preferred_resource_type, profile_summary, behavior_count)
VALUES
(3, 'INTERMEDIATE', '半年内达到 Java 后端开发实习水平', 120,
 JSON_OBJECT('Java 后端', 0.85, '数据库', 0.70, '数据结构', 0.55, '前端开发', 0.30),
 'VIDEO,COURSE',
 '中级水平，主攻 Java 后端，近期关注 Spring Boot 项目实战，偏好视频与实战类资源。', 0);

INSERT INTO user_interest (user_id, tag_id, interest_weight, source) VALUES
(3, 1, 0.8500, 'MANUAL'),
(3, 4, 0.7000, 'MANUAL'),
(3, 11, 0.5500, 'MANUAL'),
(3, 7, 0.8000, 'BEHAVIOR'),
(3, 8, 0.6200, 'BEHAVIOR');

-- -------------------------------------------------------------
-- 8. 示例学习目标与计划
-- -------------------------------------------------------------
INSERT INTO learning_goal (id, user_id, goal_name, goal_desc, target_date, status) VALUES
(1, 3, '30 天掌握 Spring Boot', '能独立完成一个带登录鉴权的后端项目', DATE_ADD(CURDATE(), INTERVAL 30 DAY), 1);

INSERT INTO learning_plan (id, user_id, goal_id, plan_name, start_date, end_date, total_items, done_items, progress, plan_status, ai_generated,generation_source) VALUES
(1, 3, 1, '30 天 Spring Boot 学习计划', CURDATE(), DATE_ADD(CURDATE(), INTERVAL 30 DAY), 4, 0, 0.00, 1, 0,'MANUAL');

INSERT INTO learning_plan_item (plan_id, stage_name, item_name, item_desc, resource_id, plan_date, expected_minutes, status, sort) VALUES
(1, '第一阶段：基础准备', 'Java 基础复习', '回顾集合、异常、IO', 2, CURDATE(), 60, 0, 1),
(1, '第二阶段：框架学习', 'Spring 核心概念', 'IoC、AOP、Bean 生命周期', 1, DATE_ADD(CURDATE(), INTERVAL 7 DAY), 90, 0, 2),
(1, '第三阶段：项目实践', 'REST 接口开发', '完成增删改查与统一响应', 1, DATE_ADD(CURDATE(), INTERVAL 16 DAY), 120, 0, 3),
(1, '第四阶段：综合项目', '综合项目联调', '完成登录鉴权与部署', 3, DATE_ADD(CURDATE(), INTERVAL 25 DAY), 150, 0, 4);

-- -------------------------------------------------------------
-- 9. 示例知识库文档（占位，需教师端上传真实文件）
-- -------------------------------------------------------------
INSERT INTO knowledge_document
(id, resource_id, uploader_id, document_name, file_url, file_type, file_size, parse_status, index_status, chunk_count)
VALUES
(1, 1, 2, 'Spring Boot 核心笔记.md', '/files/kb/springboot-core.md', 'md', 0, 0, 0, 0);

-- 完成
SELECT '初始化数据导入完成' AS result;
