/// 英文翻译 - 主页域
const Map<String, String> enHome = {
  '确认退出': 'Confirm exit',
  '确定要退出应用吗？': 'Are you sure you want to exit the app?',
  '继续操作退出软件': 'Press back again to exit',
  '退出': 'Exit',
  '返回主页': 'Back to home',
  '打开{name}': 'Open {name}',
  // ── 底部导航 / 首页概览 ──
  '首页': 'Home',
  '日历': 'Calendar',
  '回收': 'Bin',
  '备份': 'Backup',
  '已复制': 'Copied',
  '关闭': 'Close',
  '随机': 'Random',
  '暂无': 'None',

  // ── 分享二维码扫码导入 ──
  '扫描分享二维码': 'Scan share QR code',
  '相机权限说明': 'Camera permission',
  '扫描分享二维码需要使用相机。仅在扫描页面打开相机并识别二维码，不会拍照、保存或上传相机画面；您也可以取消并从相册选择二维码。':
      'The camera is needed to scan a shared QR code. It is used only on the scanner page to recognize the code; camera images are not photographed, saved, or uploaded. You can also cancel and choose a QR code from your gallery.',
  '继续扫描': 'Continue',
  '切换闪光灯': 'Toggle flashlight',
  '将 MookNote 分享二维码放入框内': 'Place a MookNote share QR code in the frame',
  '从相册选择二维码': 'Choose QR code from gallery',
  '正在识别二维码…': 'Scanning QR code…',
  '图片中未识别到二维码': 'No QR code was found in the image',
  '无法识别所选图片': 'Could not scan the selected image',
  '扫描到{name}分享': '{name} share found',
  '本地已有同名内容，将作为新条目添加。':
      'An item with the same title already exists. This will be added as a new item.',
  '添加到{name}': 'Add to {name}',
  '已添加到{name}': 'Added to {name}',
  '正在添加分享内容…': 'Adding shared content…',
  '添加失败：{e}': 'Could not add: {e}',

  // ── BUG 反馈 ──
  '作者邮箱': 'Author Email',
  'QQ 群': 'QQ Group',

  // ── 问候（桌面主页） ──
  '夜深了': 'Burning the midnight oil',
  '早上好': 'Good morning',
  '下午好': 'Good afternoon',
  '晚上好': 'Good evening',
  '{greeting}，{name}': '{greeting}, {name}',
  '相遇第 {n} 天': 'Day {n} together',

  // ── 模块卡片统计 ──
  '已看 {n}': 'Watched {n}',
  '已读 {n}': 'Read {n}',
  '通关 {n}': 'Completed {n}',

  // ── 相遇 / 日期 ──
  '{y1}年{m1}月{d1}日 — {y2}年{m2}月{d2}日':
      '{m1}/{d1}/{y1} — {m2}/{d2}/{y2}',
  '删除于 {y}.{m}.{d}': 'Deleted {y}.{m}.{d}',

  // ── 习惯洞察（桌面主页） ──
  '每月 {n} 条': '{n} per month',
  '{n} 天/部': '{n} days/movie',
  '{n} 天/本': '{n} days/book',
  '{n} 天/款': '{n} days/game',
  '游戏节奏': 'Game Pace',

  // ── 榜单 / 图表 ──
  '导演 TOP 5': 'Top 5 Directors',
  '作者 TOP 5': 'Top 5 Authors',
  '{n}部': '{n}',
  '{n}本': '{n}',
  '{s}星 {n}个': '{s}-star · {n}',
  '{label} {n}': '{label} {n}',
  '趣味统计': 'Fun Stats',

  // ── 排序与筛选（桌面列表面板） ──
  '排序与筛选': 'Sort & Filter',
  '排序': 'Sort',
  '状态筛选': 'Status Filter',
  '按更新时间': 'By update time',
  '按创建时间': 'By date created',
  '按评分': 'By rating',
  '按观看日期': 'By watch date',
  '按上映时间': 'By release date',
  '按开始阅读时间': 'By date started',
  '按出版时间': 'By publication date',
  '按发售时间': 'By launch date',
  '本地搜索': 'Local Search',
  '搜索...': 'Search...',
  '未找到相关结果': 'No results found',

  // ── 长按排序菜单（移动端） ──
  '影视墙排序': 'Movie Wall Sort',
  '影视排序': 'Movie Sort',
  '书架排序': 'Bookshelf Sort',
  '书籍排序': 'Book Sort',
  '笔记排序': 'Note Sort',
  '游戏墙排序': 'Game Wall Sort',
  '游戏排序': 'Game Sort',

  // ── 标签管理 ──
  '添加影视类型': 'Add Movie Genre',
  '添加书籍类型': 'Add Book Genre',
  '添加笔记标签': 'Add Note Tag',
  '添加游戏类型': 'Add Game Genre',
  '已使用': 'Used',
  '未使用': 'Unused',
  '{tag}（{n}）': '{tag} ({n})',

  // ── 删除确认 ──
  '确定要删除「{title}」吗？': 'Delete "{title}"?',
  '所有项目将被彻底删除，此操作不可恢复。':
      'All items will be permanently deleted. This cannot be undone.',
  '该操作会覆盖远程数据，请谨慎操作':
      'This will overwrite remote data. Proceed with caution.',
  '该操作会拉取远程数据覆盖本地数据，请谨慎操作':
      'This will pull remote data and overwrite local data. Proceed with caution.',
  '{label}已恢复': '{label} restored',

  // ── 云备份弹窗 ──
  '同步失败': 'Sync failed',
  '请先配置 WebDAV 服务器': 'Please configure the WebDAV server first.',
  '上传数据': 'Upload Data',
  '下载数据': 'Download Data',
  '从云端恢复数据到本地': 'Restore data from the cloud to this device',
  'WebDAV 设置': 'WebDAV Settings',
  '配置服务器地址与认证信息': 'Configure server URL and credentials',
  '上传文件': 'Uploaded files',
  '下载文件': 'Downloaded files',
  '{n} 个': '{n}',
};
