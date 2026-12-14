# 缓存分析优化实施方案

## Primary goal

让用户快速看到可信、可解释的可清理空间，并且只清理自己明确选择且确认安全的内容；扫描不完整时不能伪装成“没有缓存”。

## Phase 0：现状与允许使用的项目能力

**How this serves the primary goal:** 锁定现有扫描、清理、路径和交互能力，避免误删或引入不符合项目架构的方案。

### Allowed APIs

- `CacheCleaner.instance.analyze()`：现有四类缓存分析，参考 `lib/services/sync/cache_cleaner.dart:35-130`。
- `CacheCleaner.instance.clean()`：清理前重新收集数据库引用，参考 `lib/services/sync/cache_cleaner.dart:13-33`。
- `CacheCleaner.instance.getAllDbImagePaths()`：构造受保护图片集合，参考 `lib/services/sync/cache_cleaner.dart:227-381`。
- `CacheCleaner.isMooknoteTempFile(String name)`：临时文件识别入口，参考 `lib/services/sync/cache_cleaner.dart:408-488`。
- `CacheScanResult`、`CacheCleanResult`：现有统计模型，参考 `lib/services/sync/cache_cleaner.dart:531-583`。
- `ImageAssetDao.deleteOrphans(...)`：图片标题元数据清理，参考 `lib/data/gallery/image_asset_dao.dart:109-124`。
- 破坏性操作确认弹窗模式：复制 `lib/pages/settings/debug_log_page.dart:153-176`。
- 文件系统测试框架：复制 `test/gallery_dao_test.dart:21-43`。

### Anti-pattern guards

- 不把整个 `app_webview` 静默定义为安全缓存，其中可能包含会话和站点数据。
- 不使用页面上的旧扫描结果直接删除；保留清理前重新计算保护集合。
- 不在 `list(recursive: true)` 后再次对子目录递归，避免重复计数。
- 不吞掉异常后显示 `0 B`；必须标记“扫描不完整”或失败。
- 不新增数据库或迁移。

### Verification checklist

- [ ] 确认上述 API 签名仍然存在。
- [ ] Android 真机记录 cache、临时目录和 app_webview 的实际子目录。
- [ ] 明确软删除章节、剧集、关卡是否可恢复；未明确前一律保护附件。

## Phase 1：修复统计准确性和清理边界（P0）

**How this serves the primary goal:** 用户必须先能相信“多少文件、多少空间、会删什么”。

### What to implement

1. 改成单次后序目录遍历，每个文件只统计一次，同时得到文件数、字节数和清理后可为空的目录数。
2. 修复 `_countFilesRecursive(...)` 的重复计数，统一分析数量与清理结果。
3. 统一空目录的分析与清理语义，子目录为空后父目录也应计入。
4. 补齐实际存在的临时文件前缀：`game_poster_`、`playlist_poster_`、`journal_poster_`、`excerpt_share_`。
5. 对 `mooknote_restore_*` 递归统计真实文件数和大小。
6. Excel 导出端改用固定 `mooknote_export_` 前缀，不依赖本地化文件名猜测。
7. 收窄系统缓存：默认只清理明确可再生成的 cache/code-cache/WebView cache 子目录，不清 cookies、Local Storage、IndexedDB 和登录态。
8. Windows 路径比较增加大小写归一化；相对路径先转为应用目录下的规范绝对路径。
9. 产品规则明确前，软删除章节、剧集、关卡的附件继续进入保护集合。
10. 将 `ImageAssetDao.deleteOrphans(...)` 的删除数量纳入结果并明确披露。

### Documentation references

- 扫描清理主体：`lib/services/sync/cache_cleaner.dart:35-225`。
- 临时文件生产者：`lib/pages/game/game_share_page.dart:834-852`、`lib/pages/playlist/playlist_share_page.dart:279-282`、`lib/pages/book/book_excerpt_share_page.dart:253-255`、`lib/pages/explore/journal_poster_page.dart:1465-1467`、`lib/utils/excel_exporter.dart:418-426`。

### Verification checklist

- [ ] 深层目录每个文件只计一次，分析数量与清理结果一致。
- [ ] 恢复暂存目录的文件数和大小准确。
- [ ] 四种新增临时文件前缀都能识别。
- [ ] Windows 大小写不同的同一路径不会误判为孤立图片。
- [ ] WebView 登录态和站点数据不在默认清理范围。
- [ ] 软删除记录附件不会误删。

### Anti-pattern guards

- 不用模糊前缀扩大删除范围。
- 不删除应用目录外且无固定前缀的临时文件。
- 不把访问失败目录视为空目录。

## Phase 2：增加选择、风险分级和确认（P0）

**How this serves the primary goal:** 用户明确控制清理范围，并在不可逆删除前知道风险和预计释放空间。

### What to implement

1. 分类改为可选择卡片：默认选中明确临时文件、可再生成缓存、空目录；“孤立图片”默认不选中。
2. 每类说明来源、是否可再生成、可能影响。
3. 清理前显示确认弹窗：选中类别、预计文件数、预计释放空间。
4. 清理 API 接收类别集合，例如 `clean(Set<CacheCategory> categories)`；清理前仍重新扫描所选类别并重建保护集合。
5. 结果区分成功删除、失败、跳过保护和元数据清理；部分失败不得显示成完整成功。
6. 清理中禁用返回和重复点击，完成后重扫受影响类别。

### Documentation references

- 当前页面和按钮：`lib/pages/profile/cache_cleaner_page.dart:53-103`。
- 分类与 Hero：`lib/pages/profile/cache_cleaner_page.dart:105-240`。
- 确认弹窗：`lib/pages/settings/debug_log_page.dart:153-176`。

### Verification checklist

- [ ] 未选类别不会被清理，孤立图片默认未选中。
- [ ] 取消确认时文件系统无变化。
- [ ] 单文件失败显示“部分完成”。
- [ ] 连续点击不会启动两个清理任务。

### Anti-pattern guards

- 不提供无确认的一键全清。
- UI 不直接删除文件，策略集中在 `CacheCleaner`。
- 不展示完整私人路径，只显示类别和脱敏样例。

## Phase 3：减少重复扫描并展示进度（P1）

**How this serves the primary goal:** 大图库用户不再面对长时间无解释的转圈，页面能尽快显示可信的阶段结果。

### What to implement

1. 扫描拆成阶段：收集数据库引用、图片、临时文件、系统缓存、汇总。
2. 使用 `Stream<CacheScanProgress>` 或回调更新进度，不引入新状态管理框架。
3. 单次遍历同时计算类别、大小和空目录，避免同一路径重复扫描。
4. 文件属性读取使用小规模有限并发，不使用无上限 `Future.wait`。
5. 大规模 JSON 解码和路径整理可用项目已有的 `compute()` 模式；先基准测试再决定是否迁移文件扫描。
6. 页面显示骨架和当前阶段，不再用全屏 spinner 替换全部内容。
7. 增加完整、部分完成、失败三种结果状态和“重新分析”。
8. 页面退出后停止 UI 更新。

### Documentation references

- 当前生命周期：`lib/pages/profile/cache_cleaner_page.dart:7-51`。
- 当前重复遍历：`lib/services/sync/cache_cleaner.dart:35-225`。
- `compute()` 模式：影视、书籍、游戏表单中的唯一值收集调用。

### Verification checklist

- [ ] 1 万个测试文件下结果正确且同一根目录只遍历一次。
- [ ] 页面显示阶段和已扫描文件数。
- [ ] 权限错误显示“部分完成”，而不是 `0 B`。
- [ ] 页面退出后无 `setState() called after dispose`。
- [ ] Android 中端设备记录优化前后耗时和卡顿。

### Anti-pattern guards

- 不使用无上限并发。
- 不向 isolate 传递不可发送的 Database/File 对象。
- 不缓存跨会话扫描结果作为删除依据。

## Phase 4：优化信息架构（P1）

**How this serves the primary goal:** 用户知道每类空间来自哪里、是否安全，并能按需查看判定原因。

### What to implement

1. 设置入口改为“分析并清理临时文件、可再生成缓存和未引用图片”。
2. 顶部显示可释放空间、项目数、上次分析时间和扫描完整性。
3. 分类按风险分组：可放心清理（临时文件、可再生成缓存、空目录）与建议检查（孤立图片）。
4. 分类详情只读展示来源、数量、大小、少量脱敏样例和判定原因。
5. 增加 AppBar 刷新；失败显示错误卡和重试。
6. 清理结果在页面内保留摘要，Toast 仅作辅助反馈。
7. 新增中文文案同步补到 `lib/l10n/en/en_profile.dart` 等对应英文文件。

### Documentation references

- 设置入口：`lib/pages/profile/settings_page.dart:153-171`。
- 页面视觉结构：`lib/pages/profile/cache_cleaner_page.dart:141-240`。
- 英文文案：`lib/l10n/en/en_profile.dart:145-167,204-214`、`lib/l10n/en/en_widgets.dart:137-139`。

### Verification checklist

- [ ] 扫描中、空、部分、失败、清理中和部分成功均有独立状态。
- [ ] 无需进入详情即可区分安全缓存和待检查图片。
- [ ] TalkBack 能读出类别、选择、数量和大小。
- [ ] 320dp 和大字体无溢出。
- [ ] 新增中文 key 均有英文翻译。

### Anti-pattern guards

- 详情样例限量并懒加载，不展示完整海量列表。
- 不用“垃圾”“无用”等绝对文案描述孤立图片。
- 不只依靠颜色表达风险。

## Phase 5：测试与最终验证

**How this serves the primary goal:** 用可重复场景证明统计可信、保护规则有效、清理行为可控。

### What to implement

1. 新建 `test/cache_cleaner_test.dart`，复制 `test/gallery_dao_test.dart:21-43` 的临时目录、PathProvider mock 和 SQLite FFI 框架。
2. 新建 `test/cache_cleaner_page_test.dart`，覆盖分类选择、确认、错误、重试和部分成功。
3. 平台目录策略提取成可测试的纯函数或小型策略对象。
4. 增加深层嵌套、海量小文件、不可访问目录、软删除引用、Windows 大小写差异和恢复暂存目录夹具。

### Verification checklist

- [ ] referenced/orphan 分类、软删除保护、固定前缀和一小时边界测试通过。
- [ ] 符号链接不跟随、分析/清理数量一致、WebView 持久数据排除测试通过。
- [ ] 选择性清理和取消确认 Widget 测试通过。
- [ ] `flutter analyze` 和完整测试集通过。
- [ ] Android 真机验证扫描、后台切换、取消、部分失败和清理后重扫。

### Anti-pattern guards

- 核心行为必须用真实临时目录验证，不能只做源码字符串断言。
- 测试不得访问开发机真实缓存目录。
- 不以“没有抛异常”代替文件保留/删除断言。

## 推荐实施顺序

- 第一轮：Phase 1 + Phase 2 + 核心测试，先解决误报、漏报、误删和无确认。
- 第二轮：Phase 3，解决大图库扫描慢和无反馈。
- 第三轮：Phase 4 + 完整可访问性和真机验证。

## 本轮不做

不新增数据库表或同步字段；不做自动定时/后台静默清理；不分析云端缓存；不开放任意目录扫描；不使用 AI 判断文件是否有用。
