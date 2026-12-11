# 自定义详情页实施计划

## Primary goal

Android 手机版用户可以分别为影视、书籍、游戏创建多套详情页方案，为方案中的各个模块选择显示样式、顺序和显隐状态，并且每一类媒体在任意时刻只使用一套激活方案；进入任意详情页时都稳定呈现该类别当前激活方案。

## 范围与假设

- 只改手机项目 `mooknote`，不改 `mooknote_pad`，不新增 iOS 专属实现。
- 侧边栏新增的是“自定义详情页”管理入口，不是现有 `CustomModuleDetailPage`（后者是“自定义分类”的条目详情页）。
- 第一版仅支持 `movie`、`book`、`game`。
- 方案由名称、媒体类型、模块配置和激活状态组成；模块配置至少包含顺序、显隐和样式。
- 模块样式以现有“默认样式 / 浅色极简 / 豆瓣风格”为视觉来源。现有豆瓣风格只有头部是独立视觉、下方模块复用默认布局，因此不能假设每个模块已经具备三套组件。
- 保留现有四种整页样式值：`0` 默认、`1` 毛玻璃、`2` 浅色极简、`3` 豆瓣。没有自定义方案时继续使用旧设置；新模块样式首版只提供需求指定的默认、浅色极简、豆瓣三种。
- 一个类别可以有多套方案。首套自动激活；已有方案时新建不抢占；删除当前激活方案前必须先激活同类另一套。
- 方案存入现有应用数据库的新表，不新建数据库。复用现有通用域实体 API，不新增公开 HTTP 路由。

## Phase 0：文档与现有实现基线

**How this serves the primary goal:** 先固定真实存在的样式、模块、菜单、存储和同步契约，避免按不存在的抽象设计。

### 已确认事实

1. 三类详情页分别为：
   - `lib/pages/movies/movie_detail_page.dart`
   - `lib/pages/book/book_detail_page.dart`
   - `lib/pages/game/game_detail_page.dart`
2. 三页通过 `UserPrefs.detailPageStyleForType(type)` 读取类型独立样式，并分派到默认、毛玻璃、浅色极简、豆瓣四个私有 builder。
3. 现有内容模块 ID：`credits`、`genres`、`characters`、`people`、`summary`、`reviews`、`extra`。
4. `extra` 子入口按类型分别为影视 `progress/posters`、书籍 `progress/excerpts`、游戏 `progress/screenshots`。
5. “自定义分类”的管理模式是：管理页 → 方案列表 → 新建设计 → 首套自动激活 → DAO 统一切换激活项。
6. 侧边栏“自定义分类”入口在 `lib/widgets/custom_drawer.dart:744-757`。
7. 当前数据库版本 62；迁移和新库建表集中于 `lib/data/database_helper.dart`。
8. 通用云端资源 CRUD 已由 `CloudDomainDataService` 与后端 `SyncTableRegistry` 提供。

### Allowed APIs / patterns

- 旧设置兼容：`detailPageStyleForType`、`getDetailModules`、`getDetailExtraItems`。
- UI：`appModalBottomSheet`、`appDialog`、`SlideUpPageRoute`。
- ID：`const Uuid().v4()`。
- DAO 负责 SQLite / cloud mode 分流，Widget 不直接写存储。
- 云端复用现有 `domain-entities` CRUD；增量同步和备份沿用 `IncEntitySpec`、`BackupService`。
- 中文 key 使用 `.tr`，英文加入 l10n 文件。

### Anti-pattern guards

- 不把已有 `CustomModuleDetailPage` 当成本需求。
- 不引用不存在的 `DetailPageStyle` enum、`DetailStyleProvider` 或公共样式组件。
- 不把整页 style 整数直接当成“每个模块已有三套样式”。
- 不删除旧 `detailPageStyle_*` 偏好。
- 不新建第二个数据库。

### Verification checklist

- 实施前重新确认上述函数名、模块 ID 和样式值未漂移。
- 记录 `flutter analyze` 和现有测试基线。

## Phase 1：定义方案模型与模块样式契约

**How this serves the primary goal:** 让方案、模块和模块样式成为明确、可校验的数据，从而支持创建、编辑、激活和稳定渲染。

### What to implement

1. 在 `lib/models/data_models.dart` 增加 `DetailPageDesign`：
   - `id`、`mediaType`、`name`、`modules`、`isActive`、`createdAt`、`updatedAt`、`isDeleted`。
2. 增加 `DetailPageModuleConfig`：
   - `id`、`visible`、`style`；style 仅允许 `standard | minimal | douban`。
3. 除现有七个内容模块外，增加明确的 `header` 模块。豆瓣与极简的主要差异位于头部；不建此模块就无法真正逐模块选择样式。
4. 数组顺序即显示顺序，不再额外存模块 `sortOrder`。
5. 新建方案可从默认、浅色极简、豆瓣三个起始模板预填，之后允许逐模块修改。
6. JSON 解析兼容：未知 style 回退 `standard`；重复模块去重；缺少标准模块时由规范化函数补齐；未知模块不渲染但不破坏读取。

### Documentation references

- 模型 JSON 与时间模式：`lib/models/data_models.dart:2399-2500`。
- 模块定义：`lib/utils/user_prefs.dart:202-247`。
- 模块分支：
  - `movie_detail_page.dart:115-203`
  - `book_detail_page.dart:113-235`
  - `game_detail_page.dart:148-243`
- 三种视觉参考：
  - 影视：`movie_detail_page.dart:205-273,370-549`
  - 书籍：`book_detail_page.dart:237-275,377-527`
  - 游戏：`game_detail_page.dart:343-410,509-694`

### Verification checklist

- 模型 JSON round-trip 覆盖三种类型和三种样式。
- 非法类型、未知 style、缺模块、重复 ID 都有确定结果。
- 三种模板均生成 `header + 7` 个标准模块。

### Anti-pattern guards

- 不为三种媒体复制三套模型。
- 不用用户可见名称作稳定 ID。
- 不用 magic int 作为新模块样式协议。
- 第一版不加入颜色、字号、尺寸或脚本化布局。

## Phase 2：同库持久化、单激活约束与同步

**How this serves the primary goal:** 可靠保存方案，并保证每类媒体只有一个激活方案，避免详情页读到冲突状态。

### What to implement

1. 在现有 SQLite 新增 `detail_page_designs` 表：
   - `id TEXT PRIMARY KEY`
   - `media_type TEXT NOT NULL`
   - `name TEXT NOT NULL`
   - `modules_json TEXT NOT NULL`
   - `is_active INTEGER NOT NULL DEFAULT 0`
   - `created_at TEXT NOT NULL`
   - `updated_at TEXT NOT NULL`
   - `is_deleted INTEGER NOT NULL DEFAULT 0`
2. 数据库版本升一版，同时覆盖升级迁移和 `_createDB` 新装路径。
3. 建立媒体类型索引；在可用时增加“未删除激活项按媒体类型唯一”的 partial unique index。无论是否有索引，DAO 都必须事务维护约束。
4. 新增 `DetailPageDesignDao`：
   - `getDesignsForType`
   - `getActiveDesign`
   - `createDesign`
   - `updateDesign`
   - `setActiveDesign`
   - `deleteDesign`
5. `setActiveDesign(mediaType, designId)` 验证类型，并在单个 SQLite 事务内清除同类旧激活项、激活目标、更新时间。
6. 首套自动激活；后续新建不激活。普通更新不得直接把 `isActive` 改为 true。
7. 非激活方案可软删除；激活方案必须先完成同类切换再删除。
8. 同步接入沿现有模式：后端同名表、`SyncTableRegistry` 注册、客户端复用 `/app/domain-entities/{resource}`、加入增量同步与备份恢复列表。
9. 云端不能依赖多次 HTTP 更新后“自然唯一”。同步合并后按 `media_type + updated_at + id` 确定性归一化冲突，客户端读到历史冲突也按同一规则选取并修复。

### Documentation references

- 同库迁移：`lib/data/database_helper.dart:515-518,736-781,1616-1617`。
- 单激活事务模板：`lib/data/custom_module/custom_module_design_dao.dart:102-157`。
- 通用 CRUD：`lib/services/cloud/cloud_domain_data_service.dart:218-248`。
- 增量注册：`lib/services/sync/incremental/inc_entities.dart:129-137`。
- 备份恢复：`lib/services/sync/backup_service.dart:136-138,279-281,1063-1091,1276-1296`。
- 后端注册：`my_sys_back_front/IDEA/api/src/main/java/top/iletter/app/sync/SyncTableRegistry.java:158-169`。
- 通用域实体路由：`AppDomainController.java:289-364`。

### Verification checklist

- 不同类型可各有一个激活项；同类型不能有两个有效激活项。
- 首套自动激活、第二套不抢占、显式切换正确清除旧项。
- 类型不匹配的激活请求被拒绝。
- 删除激活项保护有测试。
- v62 升级与全新安装表结构一致。
- 验证新资源 CRUD、增量同步、备份恢复；两设备并发激活最终收敛。

### Anti-pattern guards

- 不只在 UI 层保证单激活。
- 不照搬现有云端逐条切换并忽略中途失败。
- 不新增公开路由。
- 不只改 SQLite 而遗漏同步与备份。

## Phase 3：侧边栏入口与方案管理

**How this serves the primary goal:** 提供与“自定义分类”一致、容易找到的创建、编辑、激活和删除闭环。

### What to implement

1. 在 `CustomDrawer._buildToolsCard` 中将“自定义详情页”紧跟“自定义分类”。
2. 修正工具卡外层 `showTools` 条件，把 `showSidebarCustomModule` 及新入口纳入判断，避免只开启这些入口时整卡消失。
3. 第一版入口默认显示，不额外增加开关；若明确要求可隐藏，再沿 `showSidebarCustomModule` 增加独立偏好。
4. 新管理页首屏固定展示影视、书籍、游戏，每项显示当前激活方案和方案数量。
5. 类型入口进入共用方案列表页，支持新建、编辑、激活、重命名、删除。
6. 新建时输入名称并选起始模板；创建后进入编辑页。
7. 编辑页使用可排序模块列表，每行提供拖动、显隐、样式选择及简短预览说明。
8. `header` 不允许隐藏，避免标题和主操作消失；其他内容模块可隐藏。
9. 激活状态明确显示三类独立；切换后刷新管理页及详情页状态源。
10. 增加中英文文案。

### Documentation references

- 侧边栏：`lib/widgets/custom_drawer.dart:721-835`。
- 管理页模式：`lib/pages/custom_module/custom_module_manage_page.dart`。
- 方案列表与激活：`lib/pages/custom_module/custom_module_design_list_page.dart:323-385`。
- 拖动配置：`lib/pages/custom_module/custom_module_design_page.dart`。
- l10n：`lib/l10n/en/en_custom_module.dart`、`lib/l10n/app_strings.dart:24-36`。

### Verification checklist

- 侧边栏顺序正确，只保留该入口时工具卡仍显示。
- 三类方案完全隔离。
- 首套自动激活；第二套不抢占；切换只影响当前类别。
- 重启后名称、顺序、显隐、样式和激活状态保留。
- 空状态、删除保护和错误提示有 Widget Test。

### Anti-pattern guards

- 不把入口放进深层“布局设置”，因为需求明确指定侧边栏位置。
- 不复制三个管理页，媒体类型作为参数传入共用页面。
- 不在 Widget 中自行清除激活状态。
- 不把豆瓣风格描述为调用豆瓣接口。

## Phase 4：详情页模块组件化与方案渲染

**How this serves the primary goal:** 让激活方案真正控制全部详情入口，并使各模块能独立选择样式。

### What to implement

1. 提取共享方案解析层：输入媒体类型，输出规范化的激活模块配置；无方案时输出旧设置兼容结果。
2. 对三个详情页做最小职责拆分：
   - 页面外壳保留 Scaffold、顶栏、滚动、FAB、编辑/删除动作；
   - `header` 负责封面、标题、评分、状态和关键元信息；
   - 七个内容模块保留原业务逻辑，只按 style 分派视觉包装。
3. 建立统一模块分派入口，以 `moduleId + style + mediaType + entity` 为输入；内部可继续调用现有私有构件，不做无关的大型泛型框架。
4. 样式实现：
   - `standard` 复制默认样式对应模块；
   - `minimal` 复制极简样式的留白、扁平分区和头部；
   - `douban` 的 `header` 复制模糊背景和上叠结构；普通内容模块遵循当前豆瓣页实际复用的默认内容表现，仅保留豆瓣内容容器风格。
5. 三类详情页优先读取该类激活方案；找不到时保持 `detailPageStyleForType` 的当前行为。
6. 激活新方案后，新打开页面立即使用；已打开页面在管理页返回或轻量版本通知后重读。无需把完整方案列表放进 `AppProvider`。
7. 现有详情页 tune 选择器：
   - 无自定义方案时保留四选一；
   - 有激活方案时显示当前方案名称和“管理详情页方案”入口，避免旧设置与新方案争夺优先级。
8. 所有主页、日历、搜索、片单、人物等详情入口继续构造同一详情页，因此不逐个改调用点。

### Documentation references

- style switch：
  - `movie_detail_page.dart:98-113`
  - `book_detail_page.dart:96-111`
  - `game_detail_page.dart:131-146`
- 模块分派：
  - `movie_detail_page.dart:115-203`
  - `book_detail_page.dart:113-235`
  - `game_detail_page.dart:148-243`
- 页面内选择器：
  - `movie_detail_page.dart:1066-1152`
  - `book_detail_page.dart:1287-1374`
  - `game_detail_page.dart:1887-1966`

### Verification checklist

- 同类媒体从任何入口进入都显示同一激活方案。
- 验证混合方案，例如“豆瓣头部 + 极简简介 + 默认评价”。
- 排序、显隐和样式逐项符合方案，三类字段仍正确。
- 编辑实体后页面仍由 `AppProvider` 正常刷新。
- 无方案用户视觉不变，包括旧毛玻璃样式。
- 有方案时 tune 入口不会出现“切换了但不生效”。

### Anti-pattern guards

- 不重写评价、角色、人物、进度、海报、摘抄或截图业务。
- 不为消除重复做无关的大规模重构。
- 不在 build 中发起数据库写入。
- 不引用不存在的 `layout == 3`；当前豆瓣正文使用默认布局。

## Phase 5：旧设置迁移与兼容

**How this serves the primary goal:** 让现有用户升级后不丢布局、不突然换视觉，同时平滑创建第一套方案。

### What to implement

1. 数据库升级时不自动创建方案；无方案继续代表使用旧设置。
2. 无方案时继续读取 `detailPageStyle_<type>`、`getDetailModules(type)` 和 `getDetailExtraItems(type)`。
3. 首次为某类型创建方案时，以该类型当前旧配置初始化：
   - 复制模块顺序和显隐；
   - 旧 style `0/2/3` 映射到 `standard/minimal/douban`；
   - 旧 style `1` 毛玻璃不强行映射，创建弹窗默认建议“默认样式”，且取消创建后仍保持毛玻璃。
4. 首套激活后，新方案成为该类型渲染来源；旧偏好保留作无方案回退。
5. 损坏或不完整的 `modules_json` 经规范化补全，不能让详情页空白。

### Documentation references

- 旧类型键与全局回退：`lib/utils/user_prefs.dart:189-200`。
- 旧模块迁移：`lib/utils/user_prefs.dart:31-99,202-247`。
- 更多入口：`lib/utils/user_prefs.dart:273-313`。
- 测试模式：`test/user_prefs_review_settings_test.dart:7-87`、`test/user_prefs_character_settings_test.dart:7-78`。

### Verification checklist

- 四种旧 style × 三种类型在无方案时视觉不变。
- 首次创建正确复制旧模块顺序与显隐。
- 毛玻璃用户未创建方案前仍是毛玻璃。
- 无方案时能安全回退旧设置。
- 损坏 JSON、缺模块和未知 style 不崩溃、不空白。

### Anti-pattern guards

- 不批量覆盖旧偏好。
- 不把毛玻璃静默映射成豆瓣或极简。
- 不在数据库迁移中依赖 UI 或 Provider。
- 不删除旧键。

## Phase 6：验证与交付

**How this serves the primary goal:** 证明方案管理、单激活、兼容回退和三类详情渲染形成完整闭环。

### What to implement / verify

1. 单元测试：模型 JSON、规范化、DAO CRUD、单激活、首套激活、删除保护、类型隔离、旧配置初始化。
2. Widget Test：侧边栏入口、三类管理页、创建/激活/删除、编辑页拖动/显隐/样式、三详情页混合方案、tune 兼容行为。
3. 数据库测试：v62 升级、新库建表、索引、默认值和软删除。
4. 同步测试：通用资源 CRUD、增量推拉、备份恢复和并发激活收敛。
5. 运行 `flutter analyze`、`flutter test`；搜索确认 Widget 未直写数据库、没有第二数据库、没有普通更新直接激活。
6. Android 验收矩阵：三类各建两套方案、分别激活、测试三种头部和混合模块、从不同入口进入、重启保持、编辑后刷新、浅色/暗色与常见手机宽度无溢出。
7. 更新 `CLAUDE.md` / `AGENTS.md` 中“详情样式仅为全局设置”的过时说明。

### Documentation references

- 测试初始化：`test/user_prefs_review_settings_test.dart`、`test/user_prefs_character_settings_test.dart`。
- 手机断点：`lib/utils/responsive.dart:3-18`。
- 详情路由：`lib/utils/app_router.dart:63-90,117-129`。

### Verification checklist

- 新增与既有测试全部通过，`flutter analyze` 无新增问题。
- Android 手机完成验收矩阵。
- 数据库升级不丢旧设置或媒体数据。
- 三类媒体各自最多一个，且存在方案时恰好一个激活项。
- 无方案用户保持当前四种整页样式行为。

### Anti-pattern guards

- 不以“页面能打开”代替持久化、迁移和冲突测试。
- 不只验证影视而遗漏书籍、游戏。
- 不只测管理页而不测详情入口。
- 未运行测试和 Android 实测时不宣称完成。

## 明确暂不纳入第一版

- iOS 专属适配和 `mooknote_pad` 改造。
- 用户自定义颜色、字号、圆角、间距、背景图或任意布局参数。
- 方案 JSON 导入/导出、方案市场和跨用户分享。
- 影视、书籍、游戏之外的类型。
- 对现有详情业务组件做无关重写或全局设计系统重构。

## 实施记录与计划偏差（2026-12-09）

- SQLite 版本实际升至 **63**，新增 `detail_page_designs`，并接入云端通用域实体、增量/LAN 同步、备份恢复及后端注册。
- 为降低三个大型详情页的重构风险，**header 固定在页面顶部、不参与排序**；编辑器将其单独固定第一行并禁用拖动。七个内容模块仍可排序、显隐和逐模块选择样式。
- 豆瓣内容模块沿用现有豆瓣页的默认正文布局；极简模块复用现有浅色极简构件。
- 无激活方案时继续使用旧整页样式、旧模块顺序/显隐和旧更多入口配置。
- 验证：`flutter test --no-pub` 84 项全部通过；相关改动文件 `dart analyze` 无问题；`flutter build apk --debug` 成功。后端 JDK 17 编译及 5 个锁/写入入口测试通过。真实 Android 视觉/拖动手势、真实云/WebDAV/LAN 和 MySQL 并发集成仍待外部环境验收。
