/// 英文翻译 - 在线搜索/快速添加/同步域
const Map<String, String> enSearchSync = {
  // ── 本地搜索 search_page ──
  '搜索': 'Search',
  '搜索标题、作者、标签...': 'Search titles, authors, tags...',
  '影视': 'Movies',
  '书籍': 'Books',
  '笔记': 'Notes',
  '游戏': 'Games',
  '自定义': 'Custom',
  '(无标题)': '(Untitled)',
  '输入关键词搜索': 'Enter a keyword to search',
  '支持标题、导演、作者、标签、简介': 'Supports titles, directors, authors, tags, summaries',
  '未找到相关内容': 'No results found',
  '换个关键词试试': 'Try a different keyword',
  '标签 "{tag}" 共 {n} 条': 'Tag "{tag}": {n} items',
  '找到 {n} 条结果': '{n} results found',
  '匹配标签': 'Matching tags',
  '清除筛选': 'Clear filter',
  '分类筛选': 'Category filter',
  '时间筛选': 'Date filter',
  '评分筛选': 'Rating filter',
  '评分区间': 'Rating range',
  '指定评分': 'Exact rating',
  '最低评分': 'Minimum rating',
  '最高评分': 'Maximum rating',
  '至': 'to',
  '评分 {n}': 'Rating {n}',
  '{min}–{max} 分': '{min}–{max}',
  '请输入 1–10 之间的评分': 'Enter a rating from 1 to 10',
  '最低评分不能高于最高评分': 'The minimum rating cannot exceed the maximum rating',
  '评分范围为 1–10，未评分内容不会显示':
      'Ratings range from 1 to 10; unrated items will be hidden',
  '时间字段': 'Date field',
  '固定日期': 'Specific date',
  '通用': 'General',
  '(无内容)': '(No content)',
  '已看': 'Watched',
  '在看': 'Watching',
  '想看': 'Want to watch',
  '弃游': 'Dropped',

  // ── 搜索 hub ──
  '本地': 'Local',
  '在线': 'Online',
  '本地搜索': 'Local search',
  '增强': 'Enhanced',
  '返回搜索来源': 'Back to search sources',
  '筛选搜索来源': 'Filter search sources',
  '没有匹配的搜索来源': 'No matching search sources',

  // ── 在线搜索 online_search_page ──
  '在线搜索': 'Online Search',
  '知道了': 'Got it',
  '请先在设置中配置影视搜索 Token': 'Configure the movie search Token in Settings first',
  '搜索超时，请稍后重试': 'Search timed out, please try again later',
  '搜索失败，请检查网络': 'Search failed, please check your network',
  '搜索影视、书籍...': 'Search movies, books...',
  'Token 已过期': 'Token expired',
  '当前 Token 已过期，请重新获取': 'The current Token has expired, please get a new one',
  '搜索你想看的影视作品': 'Search for movies you want to watch',
  '填入 Token 后可正常使用该功能': 'Enter a Token to use this feature',
  '已完结': 'Completed',
  '连载中': 'Ongoing',
  '官方优化': 'Official optimized',
  '搜索你想看的书籍': 'Search for books you want to read',
  '未找到相关书籍': 'No books found',
  '出版年份 {y}': 'Published: {y}',
  'ISBN {i}': 'ISBN {i}',
  '正在搜索...': 'Searching...',
  '加载中...': 'Loading...',
  '已经是所有数据啦，要是没有的话，请联系开发者添加哦~':
      "That's all the data. If something is missing, ask the developer to add it",
  '搜索你想看的影视/书籍作品': 'Search for movies/books you want',
  '搜索历史': 'Search history',
  '清空搜索记录': 'Clear search history',
  '确定删除全部搜索记录？': 'Delete all search history?',
  '取消': 'Cancel',
  '清空': 'Clear',
  '删除搜索记录': 'Delete search history',
  '确定删除「{kw}」？': 'Delete "{kw}"?',
  '删除': 'Delete',
  '输入关键词后点击搜索': 'Enter a keyword and tap Search',

  // ── 在线搜索 API 聚合入口 ──
  '在线搜索 API': 'Online Search APIs',
  '增强搜索、TMDB、Bangumi 数据源配置': 'Enhanced Search, TMDB and Bangumi data sources',
  '选择数据源进行配置': 'Choose  data source to configure',

  // ── 测试/保存/代理（TMDB/Bangumi 共用）──
  '测试连接': 'Test Connection',
  '测试成功，可以保存': 'Connection OK, ready to save',
  '网络不通，无法连接 TMDB 服务器': 'Network unreachable, cannot connect to TMDB server',
  '网络不通，无法连接 Bangumi 服务器':
      'Network unreachable, cannot connect to Bangumi server',
  'HTTP 代理地址（选填）': 'HTTP proxy address (optional)',
  '如 127.0.0.1:7890（仅支持 HTTP 代理）': 'e.g. 127.0.0.1:7890 (HTTP proxy only)',
  '无法直连时，可填写本地 HTTP 代理地址，仅对 TMDB 接口生效（不支持 SOCKS5）':
      'If direct access fails, enter a local HTTP proxy; TMDB API only (SOCKS5 not supported)',
  '无法直连时，可填写本地 HTTP 代理地址，仅对 Bangumi 接口生效（不支持 SOCKS5）':
      'If direct access fails, enter a local HTTP proxy; Bangumi API only (SOCKS5 not supported)',

  // ── 增强搜索设置 ──
  '该 Token 可能是书籍类型，请检查是否填错位置':
      'This Token may be a book-type Token; check that it is in the right field',
  '验证失败': 'Verification failed',
  '该 Token 可能是影视类型，请检查是否填错位置':
      'This Token may be a movie-type Token; check that it is in the right field',
  '增强搜索': 'Enhanced Search',
  '刷新验证': 'Re-verify',
  '影视增强搜索 Token': 'Movie enhanced search Token',
  '输入影视搜索 Token': 'Enter movie search Token',
  '书籍增强搜索 Token': 'Book enhanced search Token',
  '输入书籍搜索 Token': 'Enter book search Token',
  '已开启': 'Enabled',
  '未开启': 'Disabled',
  '增强搜索已开启': 'Enhanced search is enabled',
  '填写 Token 后开启增强搜索': 'Enter a Token to enable enhanced search',
  'Token 有效': 'Token is valid',
  'Token 无效': 'Token is invalid',
  '验证中...': 'Verifying...',
  '保存并验证': 'Save and verify',
  '获取Token': 'Get Token',
  '影视在线搜索 Token': 'Movie online search Token',
  '书籍在线搜索 Token': 'Book online search Token',
  '正在校验影视在线搜索 Token...': 'Checking movie online search Token...',
  '影视在线搜索 Token 有效，可开启或关闭详情页入口':
      'The movie online search Token is valid; the detail-page entry can be toggled',
  '影视在线搜索 Token 无效或未配置，无法开启；详情页入口已自动隐藏':
      'The movie online search Token is invalid or missing; the detail-page entry is hidden',
  '在线搜索已开启': 'Online search is enabled',
  '填写 Token 后开启在线搜索': 'Enter a Token to enable online search',
  '在线搜索可检索影视和书籍的详细信息':
      'Online search finds detailed information for movies and books',
  '在线搜索 Token 可在 QQ 群获取': 'Get the online search Token from the QQ group',
  '点击获取 Token': 'Tap to get a Token',
  '说明': 'Notes',
  '增强搜索可在线检索影视和书籍的详细信息':
      'Enhanced search looks up detailed movie and book information online',
  'Token 过期或失效后需重新获取并填写':
      'Get and enter a new Token after the old one expires or becomes invalid',
  '作者会在 QQ 群不定期发放增强搜索的token':
      'The author gives out enhanced search Tokens in the QQ group from time to time',

  // ── TMDB 搜索 ──
  'TMDB 搜索': 'TMDB Search',
  '使用 TMDB API 搜索电影和剧集': 'Search movies and TV shows via TMDB API',
  '请输入 API Token': 'Enter an API Token',
  '测试成功，Token 已保存': 'Test passed, Token saved',
  'Token 无效，未保存': 'Invalid Token, not saved',
  '网络不通，无法连接 TMDB 服务器，未保存':
      'Network unreachable, cannot connect to TMDB server, not saved',
  '已清除 TMDB Token': 'TMDB Token cleared',
  'TMDB 搜索已开启': 'TMDB search is enabled',
  '填写 API Token 并测试成功后开启': 'Enter an API Token and pass the test to enable',
  'TMDB API Token': 'TMDB API Token',
  '输入 API Token 或 API Key': 'Enter API Token or API Key',
  '测试中...': 'Testing...',
  '清除已保存的 Token': 'Clear saved Token',
  '在 themoviedb.org 注册账号后，于 设置 → API 页面申请 Token':
      'Register at themoviedb.org, then apply for a Token under Settings → API',
  '支持 API Read Access Token 和 API Key，会自动识别':
      'Supports API Read Access Token and API Key, auto-detected',
  '需要设备能正常访问 TMDB 服务器': 'Requires network access to TMDB servers',
  'Token 仅保存在本地，用于搜索电影和剧集信息':
      'Token is stored locally only, used to search movies and TV shows',
  '请先在设置中配置 TMDB Token': 'Configure the TMDB Token in Settings first',
  '搜索电影、剧集...': 'Search movies, TV shows...',
  'Token 已失效，请前往设置重新验证': 'Token expired, re-verify in Settings',
  '剧集': 'TV Show',
  '已在本地库中': 'Already in library',
  '获取详情失败，请检查网络': 'Failed to get details, please check your network',
  '搜索你想看的电影或剧集': 'Search for movies or TV shows',
  '已经是所有数据啦': "That's all the data",
  '电影详情': 'Movie Details',
  '剧集详情': 'TV Show Details',
  '季': 'S',
  '集': 'E',
  '主创': 'Created by',
  '已砍': 'Canceled',
  '制作中': 'In Production',
  '制片': 'Producer',
  '个人简介': 'Biography',
  '代表作品': 'Known For',
  '同步到本地人物库': 'Sync to local people library',
  '选择要更新的人物': 'Select the person to update',
  '已更新「{name}」': 'Updated "{name}"',
  '已添加「{name}」': 'Added "{name}"',

  // ── Bangumi 搜索 ──
  'Bangumi 搜索': 'Bangumi Search',
  '使用 Bangumi API 搜索动画、书籍和游戏': 'Search anime, books and games via Bangumi API',
  '请输入 Access Token': 'Enter an Access Token',
  '网络不通，无法连接 Bangumi 服务器，未保存':
      'Network unreachable, cannot connect to Bangumi server, not saved',
  '已清除 Bangumi Token': 'Bangumi Token cleared',
  'Bangumi 搜索已开启': 'Bangumi search is enabled',
  '未填写 Token，可匿名搜索（不含观看记录）':
      'No token set: anonymous search available (no watch records)',
  'Bangumi Access Token（选填）': 'Bangumi Access Token (optional)',
  '输入 Access Token': 'Enter Access Token',
  '在 bgm.tv 登录后，于 设置 → 开发者 → Access Token 页面创建令牌':
      'Log in at bgm.tv, then create a token under Settings → Developer → Access Token',
  '支持搜索动画、书籍、游戏、三次元条目':
      'Supports searching anime, book, game and live-action entries',
  '需要设备能正常访问 Bangumi 服务器': 'Requires network access to Bangumi servers',
  'Token 仅保存在本地，用于搜索条目信息':
      'Token is stored locally only, used to search entry information',
  '不填 Token 也可搜索与入库（含每集时长），仅无法导入你在 Bangumi 的分集观看记录':
      'Works without a token for search and import (including episode duration); only your Bangumi episode watch records cannot be imported',
  'Token 无效：请在设置中修正，或清空 Token 匿名使用':
      'Invalid token: fix it in Settings, or clear it to use anonymously',
  '搜索动画、书籍、游戏...': 'Search anime, books, games...',
  '搜索你想找的动画、书籍或游戏': 'Search for anime, books or games',
  '动画': 'Anime',
  '音乐': 'Music',
  '音乐条目暂不支持入库': 'Music entries cannot be added to the library yet',
  '三次元': 'Live-action',
  '条目详情': 'Entry Details',
  '话': 'ep',
  '卷': 'vol',
  '信息': 'Info',

  // ── Bangumi 角色/人物 ──
  '角色介绍': 'Characters',
  '制作人员': 'Staff',
  '更多角色': 'More',
  '共 {n} 个': '{n} in total',
  '角色': 'Character',
  '配音': 'Voice Actor',
  '保存角色到作品': 'Save character to work',
  '角色已保存': 'Character saved',
  '角色已存在': 'Character already exists',
  '加入人物收藏': 'Add to People',
  '已收藏，点击关联': 'Saved. Tap to link',
  '已收藏并关联': 'Saved & linked',
  '已关联「{name}」': 'Linked "{name}"',
  '收藏 CV {name}': 'Save CV {name}',
  '{cv} 饰 {name}': '{cv} as {name}',
  '更多': 'More',
  '批量添加': 'Batch Add',
  '全选': 'Select All',
  '已选 {n} 个': '{n} selected',
  '同时收藏 CV 人物': 'Also save CV to People',
  '已保存 {n} 个角色': 'Saved {n} characters',
  '正在获取中文名称 {n}/{N}': 'Fetching Chinese names {n}/{N}',
  '添加后打开编辑页': 'Open editor after adding',
  '点击想看/在看/看过后，直接弹出自动填好的编辑表单':
      'Tap Want/Watching/Watched to open the pre-filled edit form directly',

  // ── 人物收藏覆盖选择 ──
  '更新': 'Update',
  '头像': 'Avatar',
  '生日': 'Birthday',
  '更新「{name}」': 'Update "{name}"',
  '本地已有信息，勾选要用 Bangumi 覆盖的字段':
      'Local info found. Tick the fields to overwrite with Bangumi',
  '替换为 Bangumi 头像': 'Replace with Bangumi avatar',
  '本地 {a} 字 → Bangumi {b} 字': 'Local {a} chars → Bangumi {b} chars',

  // ── 在线影视详情 ──
  '加载失败': 'Load failed',
  '网络错误': 'Network error',
  '已添加到{status}': 'Added to {status}',
  '添加到': 'Add to',
  '已存在同名影视「{title}」，请选择继续新增或覆盖旧数据。':
      'A movie named "{title}" already exists. Add another or overwrite it.',
  '已存在同名书籍「{title}」，请选择继续新增或覆盖旧数据。':
      'A book named "{title}" already exists. Add another or overwrite it.',
  '已存在同名游戏「{title}」，请选择继续新增或覆盖旧数据。':
      'A game named "{title}" already exists. Add another or overwrite it.',
  '覆盖旧数据': 'Overwrite existing data',
  '正在添加，请稍候': 'Adding, please wait',
  '网络较慢时可能需要更长时间': 'This may take longer on a slow network',
  '取消添加': 'Cancel adding',
  '重试': 'Retry',
  '评分来源于网络资源收集，并非官方评分':
      'Ratings are collected from online sources and are not official ratings',
  '概要': 'Overview',
  '演职人员': 'Cast & Crew',
  '已在本地 · {label}': 'In local library · {label}',
  '导演': 'Director',
  '主演': 'Starring',
  '语言': 'Language',
  '时长': 'Runtime',
  '上映': 'Released',
  '收起': 'Collapse',
  '展开全文': 'Read more',
  '暂无演职信息': 'No cast information',

  // ── 在线书籍详情 ──
  '已读': 'Read',
  '在读': 'Reading',
  '想读': 'Want to read',
  '出版年份：{y}': 'Published: {y}',
  'ISBN：{i}': 'ISBN: {i}',
  '页数：{p}': 'Pages: {p}',
  '基础信息': 'Basic Info',
  '国图信息': 'Library Info',
  '网购地址': 'Purchase Links',
  '书籍目录': 'Table of Contents',
  '分类': 'Category',
  '标签': 'Tags',
  '内容简介': 'Synopsis',
  '暂无该信息数据': 'No data for this field',
  '暂无国图信息': 'No library information',
  '暂无网购地址': 'No purchase links',
  '暂无目录信息': 'No table of contents available',
  '最新章节': 'Latest chapter',
  '最新章节：{c}': 'Latest: {c}',
  '更新：{t}': 'Updated: {t}',
  '题名': 'Title',
  '作者': 'Author',
  '出版社': 'Publisher',
  '出版日期': 'Publish date',
  'ISBN': 'ISBN',
  '中图分类号': 'CLC classification',
  '主题词': 'Subjects',

  // ── 快捷添加 ──
  '快捷添加': 'Quick Add',
  '搜索添加': 'Search to Add',
  '更多来源': 'More Sources',
  '更多来源暂未开放': 'More sources are not available yet',
  '影视 / 书籍 / 游戏': 'Movies / Books / Games',
  '影视/书籍/游戏': 'Movies / Books / Games',
  '影视条目': 'Movie & TV entries',
  '动画/书籍/游戏': 'Anime / Books / Games',
  '影视/书籍': 'Movies / Books',
  '需代理': 'Proxy required',
  '部分网络需代理': 'Proxy may be required',
  '粘贴链接，快速添加': 'Paste a link to quick add',
  '打开网页后，可选择添加类型和解析规则':
      'Open the page, then choose an entry type and parsing rule',
  '粘贴网页链接': 'Paste a web page link',
  '打开网页': 'Open Page',
  '支持以下来源的链接': 'Supports links from the following sources',
  '链接可能已失效，请在微信读书中打开该书 → 分享 → 复制链接':
      'The link may be invalid. Open the book in WeChat Read, tap Share, then Copy Link',
  '目录': 'Contents',
  '共 {n} 章': '{n} chapters',
  '推荐值': 'Recommendation',
  '正在打开...': 'Opening...',
  '豆瓣': 'Douban',
  '输入豆瓣链接，自动解析并填充信息': 'Enter a Douban link to auto-parse and fill in info',
  '番茄阅读': 'Fanqie Reading',
  '输入番茄小说链接，自动解析并填充信息':
      'Enter a Fanqie Novel link to auto-parse and fill in info',
  '解析中...': 'Parsing...',
  '解析': 'Parse',
  '开始解析': 'Parse Link',
  '粘贴豆瓣影视 / 书籍 / 游戏链接，自动解析填充':
      'Paste a Douban movie / book / game link to auto-parse and fill in info',
  '粘贴番茄小说链接，自动解析填充': 'Paste a Fanqie Novel link to auto-parse and fill in info',
  '粘贴 Steam 商店 app 链接，自动解析填充':
      'Paste a Steam store app link to auto-parse and fill in info',
  '请输入豆瓣链接': 'Please enter a Douban link',
  '请输入番茄小说链接': 'Please enter a Fanqie Novel link',

  // ── Steam 搜索 ──
  'Steam 商店': 'Steam store',
  'Steam 搜索': 'Steam Search',
  '搜索 Steam 商店游戏，免登录': 'Search Steam store games without signing in',
  '免登录，无需 API Key': 'No sign-in or API key required',
  '搜索 Steam 游戏...': 'Search Steam games...',
  '输入游戏名称搜索 Steam 商店': 'Search the Steam store by game name',
  '去设置代理': 'Configure proxy',
  '部分网络无法直连 Steam 商店，可配置代理后重试':
      'Some networks cannot reach the Steam store directly. Configure a proxy and retry',
  'Steam 商店无需登录即可搜索，无需 API Key':
      'Steam store search needs no sign-in and no API key',
  '代理仅对搜索接口生效，封面图片仍走直连（不支持 SOCKS5）':
      'The proxy only applies to search APIs; cover images still load directly '
          '(SOCKS5 is not supported)',
  'Steam 未公开开放搜索接口，页面结构变化时可能解析失败':
      'Steam does not officially expose a search API; parsing may break if the '
          'page structure changes',
  '连接正常': 'Connection OK',
  '游戏预览': 'Game Preview',
  '评测': 'Reviews',
  '发售日期': 'Release date',
  '游戏类型': 'Genres',
  '游戏平台': 'Platforms',
  '选择入库状态': 'Choose library status',
  '添加到游戏库': 'Add to game library',
  '正在添加...': 'Adding...',
  '游戏已在本地库中': 'This game is already in your library',
  '封面下载失败，请检查网络': 'Failed to download the cover; check your connection',

  // ── 微信读书搜索 ──
  '电子书/网文': 'E-books / Web novels',
  '搜索微信读书书籍...': 'Search WeRead books...',
  '按书名或作者搜索微信读书': 'Search WeRead by title or author',
  '微信读书最多展示前 3 页结果': 'WeRead shows at most the first 3 pages',
  '已下架': 'Unavailable',

  // ── WebDAV 同步 ──
  '请输入服务器地址': 'Please enter the server URL',
  '请输入用户名': 'Please enter the username',
  '请输入密码': 'Please enter the password',
  '连接成功，配置已保存': 'Connected, configuration saved',
  '连接失败，请检查配置': 'Connection failed, please check the configuration',
  '连接失败: {e}': 'Connection failed: {e}',
  '正在打包数据...': 'Packing data...',
  '正在上传到云端...': 'Uploading to cloud...',
  '正在从云端下载...': 'Downloading from cloud...',
  '创建备份失败': 'Failed to create backup',
  '上传: {files} 文件, {images} 图片\n下载: {dfiles} 文件, {dimages} 图片':
      'Uploaded: {files} files, {images} images\nDownloaded: {dfiles} files, {dimages} images',
  '数据已更新，正在重新加载...': 'Data updated, reloading...',
  '同步成功': 'Sync succeeded',
  '同步失败: {e}': 'Sync failed: {e}',
  '确定': 'OK',
  '清除': 'Clear',
  '确认上传': 'Confirm upload',
  '该操作会覆盖掉远程数据，请谨慎操作，点击确定继续上传':
      'This will overwrite remote data. Proceed with caution; tap OK to continue',
  '确认下载': 'Confirm download',
  '该操作会拉取远程数据覆盖掉本地数据，请谨慎操作，点击确定将数据拉取到本地':
      'This will pull remote data and overwrite local data. Proceed with caution; tap OK to pull data to this device',
  '清除配置': 'Clear configuration',
  '确定要清除 WebDAV 配置吗？': 'Clear the WebDAV configuration?',
  '配置已清除': 'Configuration cleared',
  'WebDAV 备份': 'WebDAV Backup',
  '服务器配置': 'Server configuration',
  '服务器地址，如 https://dav.example.com': 'Server URL, e.g. https://dav.example.com',
  '用户名': 'Username',
  '密码': 'Password',
  '同步路径，如 /mooknote': 'Sync path, e.g. /mooknote',
  '测试并保存': 'Test and save',
  '已连接': 'Connected',
  '暂无备份文件': 'No backup file yet',
  '云端备份': 'Cloud backup',
  '上传时间': 'Upload time',
  '文件大小': 'File size',
  '上传': 'Upload',
  '下载': 'Download',
  '支持的服务': 'Supported services',
  '坚果云、Nextcloud、OpenList 等 WebDAV 服务':
      'WebDAV services such as Jianguoyun, Nextcloud and OpenList',
  '服务器地址需包含 https://': 'The server URL must include https://',
  '首次同步可能需要较长时间': 'The first sync may take a while',

  // ── WebDAV 增量备份 ──
  '全量备份': 'Full backup',
  '增量备份': 'Incremental',
  '尚未建立': 'Not created',
  '暂无记录': 'No record',
  '基线版本': 'Baseline version',
  '上次同步': 'Last sync',
  '立即同步': 'Sync now',
  '正在同步数据...': 'Syncing data...',
  '强制推送': 'Force push',
  '正在强制推送...': 'Force pushing...',
  '推送完成': 'Push complete',
  '从云端恢复': 'Restore from cloud',
  '正在从云端恢复...': 'Restoring from cloud...',
  '恢复完成': 'Restore complete',
  '重新同步': 'Re-sync',
  '正在重新同步...': 'Re-syncing...',
  '同步完成': 'Sync complete',
  '没有新的变更': 'No new changes',
  '自动同步': 'Auto sync',
  '每隔 {t} 自动同步一次': 'Auto sync every {t}',
  '开启后按设定间隔自动同步': 'When enabled, syncs automatically at the set interval',
  '{m}分钟': '{m} min',
  '推送本地变更到云端，并拉取云端变更与本地合并（同一条记录以最后修改为准）':
      'Pushes local changes to the cloud and pulls cloud changes to merge locally (last write wins per record)',
  '推送本地变更到云端，并拉取云端变更与本地合并（同一条记录以最后修改为准），点击确定继续':
      'Pushes local changes to the cloud and pulls cloud changes to merge locally (last write wins per record). Tap OK to continue',
  '以本机数据为准覆盖云端：云端将被重建为本机当前状态，其他设备尚未同步到本机的变更会丢失。确定继续？':
      'Overwrite the cloud with this device\'s data: the cloud will be rebuilt to match this device, and changes from other devices not yet synced here will be lost. Continue?',
  '重新从云端完整拉取一遍数据。本地较新的修改不会被覆盖。当同步结果不正常、拉取不到其他设备的数据时使用。':
      'Pulls a full copy from the cloud again. Newer local changes will not be overwritten. Use when sync misbehaves or data from other devices is missing.',
  '以云端数据为准覆盖本机：删除过的内容会重新回来，本地的旧内容被云端版本覆盖。本地新增且未上传的数据会保留。确定继续？':
      'Overwrite this device with cloud data: deleted items will come back and older local items will be replaced by cloud versions. New local items not yet uploaded are kept. Continue?',
  '上传: {rec} 记录, {img} 图片（去重 {dedup}）\n下载: {drec} 记录, {dimg} 图片':
      'Uploaded: {rec} records, {img} images ({dedup} deduped)\nDownloaded: {drec} records, {dimg} images',
  '上传: {rec} 记录, {img} 图片': 'Uploaded: {rec} records, {img} images',
  '下载: {drec} 记录, {dimg} 图片': 'Downloaded: {drec} records, {dimg} images',
  '恢复: {drec} 记录, {dimg} 图片': 'Restored: {drec} records, {dimg} images',
  '同步正在进行中，请稍后再试': 'A sync is in progress, please try again later',
  '云端没有增量基线数据': 'No incremental baseline data in the cloud',
  '无法读取远程增量列表，同步中止': 'Could not read the remote delta list; sync aborted',
  '恢复失败: {e}': 'Restore failed: {e}',
  '上传基线失败': 'Failed to upload baseline',
  '推送失败: {e}': 'Push failed: {e}',
  'delta 上传失败': 'Failed to upload delta',

  // ── 云备份入口 ──
  '云备份': 'Cloud Backup',
  '选择备份方式': 'Choose a backup method',
  '通过 WebDAV 协议备份到个人云盘': 'Back up to a personal cloud drive via WebDAV',
  '数据上云，同步更简单，操作更方便':
      'Put your data in the cloud for easier, more convenient syncing',
  '使用说明': 'Instructions',
  'WebDAV 备份：将数据备份到支持 WebDAV 的云盘':
      'WebDAV Backup: back up to a WebDAV-enabled cloud drive',
  '建议定期备份到本地或云盘':
      'Regular backups to local storage or a cloud drive are recommended',

  // ── S3 备份 ──
  'S3 备份': 'S3 Backup',
  '备份到自己的 S3 兼容存储': 'Back up to your own S3-compatible storage',
  '只备份本机数据库及关联图片，不包含仅在线的云端数据、电子书文件或播放器独立数据。备份文件未加密，请使用私有桶和专用密钥。':
      'Backs up the local database and linked images, not cloud-only data, ebook files, or separate player data. Archives are not encrypted. Use a private bucket and dedicated credentials.',
  '存储配置': 'Storage settings',
  '已配置': 'Configured',
  '连接信息': 'Connection details',
  '填写服务地址和访问密钥': 'Enter the endpoint and access keys',
  '服务地址，如 http://192.168.1.10:9000': 'Endpoint, e.g. http://192.168.1.10:9000',
  'HTTP 会明文传输访问密钥和备份内容，仅建议在可信内网使用；公网请使用 HTTPS。':
      'HTTP sends access keys and backup content unencrypted. Use it only on a trusted private network; use HTTPS for public networks.',
  '区域 Region（可选，MinIO 可留空）': 'Region (optional; leave blank for MinIO)',
  '最多保留最新 5 个全量备份，新备份上传成功后自动删除最旧的备份。':
      'Keeps the latest 5 full backups. The oldest backups are deleted after a new backup uploads successfully.',
  '备份上传成功，最多保留最新 5 个备份': 'Backup uploaded. Keeps up to 5 latest backups.',
  '新备份已上传，但旧备份清理失败，请检查读取和删除权限或网络后重试':
      'New backup uploaded, but older backups could not be cleaned up. Check list/delete permissions and your connection, then try again.',
  '旧备份不会自动清理，需要手动删除。': 'Older backups are kept until you delete them manually.',
  '尚未配置': 'Not configured',
  '服务地址 Endpoint': 'Service endpoint',
  '存储桶 Bucket': 'Bucket',
  '区域 Region': 'Region',
  'Access Key ID': 'Access Key ID',
  'Secret Access Key': 'Secret Access Key',
  '备份目录 Prefix': 'Backup prefix',
  '路径式寻址': 'Path-style addressing',
  '开启：服务地址/桶名；关闭：桶名.服务地址': 'On: endpoint/bucket; off: bucket.endpoint',
  '区域可选：MinIO 可留空，默认使用 us-east-1；其他服务请按服务商要求填写。测试连接只验证目录读取权限。单个备份不超过 2 GB。':
      'Region is optional for MinIO. Leave it blank to use us-east-1 for signing; otherwise use the region required by your provider. Connection tests check listing permission only. Backups are limited to 2 GB.',
  '配置已修改，请先保存再操作备份': 'Save your changed settings before using backups',
  '显示密钥': 'Show secret key',
  '隐藏密钥': 'Hide secret key',
  '正在保存配置...': 'Saving settings...',
  '配置已安全保存；可测试连接或刷新备份列表':
      'Settings saved securely. Test the connection or refresh the backup list.',
  '目录读取成功；尚未验证上传、下载和删除权限，配置不会自动保存':
      'Listing succeeded. Upload, download and delete permissions have not been verified. Settings are not saved automatically.',
  '正在读取备份列表...': 'Loading backups...',
  '备份列表已更新': 'Backup list updated',
  '清除 S3 配置': 'Clear S3 settings',
  '只清除本机配置和密钥，不删除云端备份。':
      'Only local settings and credentials will be cleared. Cloud backups will not be deleted.',
  '正在清除配置...': 'Clearing settings...',
  'S3 配置已清除': 'S3 settings cleared',
  '创建备份失败，请检查本地存储空间':
      'Could not create a backup. Check available local storage.',
  '正在上传到 S3...': 'Uploading to S3...',
  '备份上传成功；旧备份未删除': 'Backup uploaded. Older backups were not deleted.',
  '恢复 S3 备份': 'Restore S3 backup',
  '将使用所选备份覆盖本机数据库及相关图片，不会与本机数据合并。恢复前会创建本地保护备份；请保持应用在前台。':
      'The selected backup will replace the local database and related images, not merge with them. A local safety backup will be created first. Keep the app in the foreground.',
  '正在下载备份...': 'Downloading backup...',
  '正在校验备份...': 'Validating backup...',
  '正在创建恢复前保护备份...': 'Creating a local safety backup...',
  '无法创建保护备份，已取消恢复': 'Could not create a safety backup. Restore cancelled.',
  '恢复未完成，请使用本地保护备份恢复并重试':
      'Restore did not complete. Use the local safety backup to recover, then try again.',
  '数据已恢复，但界面刷新失败，请重启应用':
      'Data restored, but the display could not refresh. Restart the app.',
  '恢复完成，本机 S3 配置已保留': 'Restore complete. Local S3 settings were preserved.',
  '删除云端备份': 'Delete cloud backup',
  '仅删除所选备份，不影响本机数据。此操作不可撤销。':
      'Only the selected backup will be deleted. Local data is unaffected. This cannot be undone.',
  '正在删除备份...': 'Deleting backup...',
  '所选备份已删除': 'Selected backup deleted',
  '请保持应用在前台，操作完成前请勿退出':
      'Keep the app in the foreground until the operation finishes',
  '恢复前保护备份：{path}\n可在本地备份的自动备份列表中查看；卸载应用会删除本机备份。':
      'Safety backup: {path}\nAvailable in Local Backup’s automatic backup list. Uninstalling the app removes local backups.',
  '当前目录还没有备份，点击“立即备份”创建第一份':
      'No backups in this directory. Tap Back up now to create your first.',
  '保存配置后点击刷新，查看已有备份':
      'Save your settings, then refresh to view existing backups',
  '请输入 HTTP 或 HTTPS 服务地址，不含桶名路径、查询参数或账号':
      'Enter an HTTP or HTTPS endpoint without a bucket path, query parameters or user information',
  '请输入有效的存储桶名称（3–63 位小写字母、数字、点或短横线）':
      'Enter a valid bucket name (3–63 lowercase letters, digits, dots or hyphens)',
  '请填写 Access Key ID 和 Secret Access Key':
      'Enter the Access Key ID and Secret Access Key',
  '备份目录无效，请使用普通目录名和正斜杠':
      'Invalid prefix. Use directory names separated by forward slashes.',
  '无法读取安全存储，请清除 S3 配置后重新填写':
      'Could not read secure storage. Clear S3 settings and configure again.',
  '无法保存到安全存储，配置未保存': 'Could not write secure storage. Settings were not saved.',
  '无法清除安全存储，请重试': 'Could not clear secure storage. Please retry.',
  '只能操作当前目录内由 S3 备份创建的文件':
      'Only S3 backup files in the configured directory can be accessed',
  '存储服务返回了无效的分页结果，请检查 S3 兼容性':
      'The service returned invalid pagination. Check S3 compatibility.',
  '首版支持大于 0 且不超过 2 GB 的备份文件':
      'This version supports non-empty backup files up to 2 GB',
  '下载目标已存在，请重试': 'Download destination already exists. Please retry.',
  '云端文件已变化，请刷新备份列表后重试':
      'The remote file has changed. Refresh the list and retry.',
  '云端文件大小不符，已停止下载': 'Remote file size mismatch. Download stopped.',
  '备份下载不完整，请重试': 'Incomplete backup download. Please retry.',
  '请求超时，请检查网络后重试': 'Request timed out. Check your connection and retry.',
  'HTTPS 证书验证失败，请检查服务地址和证书':
      'HTTPS certificate verification failed. Check the endpoint and certificate.',
  '无法连接存储服务，请检查网络和服务地址':
      'Could not connect to storage. Check the network and endpoint.',
  '无法读写本地备份文件，请检查可用空间':
      'Could not read or write the backup file. Check available storage.',
  '访问被拒绝，请检查密钥及当前操作权限':
      'Access denied. Check credentials and permissions for this operation.',
  '认证失败，请检查密钥、区域、服务地址和设备时间':
      'Authentication failed. Check credentials, region, endpoint and device time.',
  '存储桶不存在，请检查桶名和服务地址': 'Bucket not found. Check the bucket name and endpoint.',
  '备份已不存在，请刷新列表': 'Backup no longer exists. Refresh the list.',
  'S3 操作失败，请检查配置、权限及服务兼容性':
      'S3 operation failed. Check settings, permissions and service compatibility.',
  '备份缺少 data.json 或数据文件超过 64 MB':
      'Backup is missing data.json or its data file exceeds 64 MB',
  '备份解压体积超过安全限制': 'Expanded backup exceeds the safety limit',
  '备份包含不安全的文件路径': 'Backup contains unsafe file paths',
  '备份格式或版本不受支持，未修改本地数据':
      'Unsupported backup format or version. Local data was not changed.',
  '备份数据结构不完整，未修改本地数据':
      'Incomplete backup structure. Local data was not changed.',
  '备份校验失败，文件可能已损坏': 'Backup validation failed. The file may be damaged.',

  '同步未完成：部分数据或图片下载失败，请检查网络后重试':
      'Sync is incomplete: some data or images could not be downloaded. Check your connection and retry.',
  '正在增量同步...': 'Syncing incrementally...',
  '开始增量同步': 'Start incremental sync',
  '将上传本机变更，并下载、合并云端变更；同一记录按最后修改时间处理。它不是可选择历史版本的 ZIP 备份。确定继续？':
      'Local changes will be uploaded and remote changes downloaded and merged using the latest modification time. This is not a ZIP backup with selectable historical versions. Continue?',
  '按记录最后修改时间双向合并，不生成历史版本；首次同步会建立云端清单和数据分片。':
      'Bidirectional record-level merge by latest modification time. No historical versions are created. The first sync builds the remote manifest and data chunks.',

  // ── 服务器云同步账号 ──
  '服务器云同步说明': 'About server cloud sync',
  '开启服务器云同步需注册账号，您的影视、阅读、游戏、笔记等全部数据将上传至云端服务器存储，用于多设备间数据同步，并支持未来微信小程序、Windows、macOS、iOS 端在线使用。确认开启即表示您已知晓并同意。':
      'To enable server cloud sync, you need to register an account. All your data, including movies, books, games, and notes, will be uploaded to and stored on the cloud server for syncing across devices and may be used online on the future WeChat Mini Program, Windows, macOS, and iOS clients. Tapping confirm means you have read and agreed to this notice.',
  '同意并继续': 'Agree and continue',
  '登录': 'Sign in',
  '注册': 'Register',
  '用户名/手机号/邮箱': 'Username / mobile / email',
  '可使用用户名、手机号或邮箱登录': 'Sign in with username, mobile number, or email',
  '确认密码': 'Confirm password',
  '手机号': 'Mobile number',
  '邮箱': 'Email',
  '图形验证码': 'Captcha',
  '4-20位字母、数字或下划线': '4-20 letters, digits, or underscores',
  '6-20位密码': '6-20 characters',
  '请再次输入密码': 'Re-enter your password',
  '请输入手机号': 'Enter your mobile number',
  '请输入邮箱': 'Enter your email',
  '请输入验证码': 'Enter the captcha',
  '邀请码': 'Invitation code',
  '请输入邀请码': 'Enter the invitation code',
  '请填写邀请码': 'Please enter the invitation code',
  '请填写完整信息': 'Please fill in all fields',
  '用户名为4-20位字母、数字或下划线': 'Username must be 4-20 letters, digits, or underscores',
  '密码长度为6-20位': 'Password must be 6-20 characters',
  '两次输入的密码不一致': 'The passwords do not match',
  '请输入正确的手机号': 'Please enter a valid mobile number',
  '请输入正确的邮箱': 'Please enter a valid email address',
  '注册成功': 'Registered successfully',
  '登录成功': 'Signed in successfully',
  '操作失败，请稍后再试': 'Operation failed, please try again later',
  '注册并登录': 'Register & sign in',
  '网络连接失败，请稍后再试': 'Network connection failed, please try again later',
  '已登录云同步账号': 'Signed in to cloud sync',
  '已登录至云服务器': 'Signed in to the cloud server',
  '昵称': 'Nickname',
  '可与他人重复，留空默认同用户名': 'Can be duplicated; defaults to username if left empty',
  '退出登录': 'Sign out',
  '编辑信息': 'Edit profile',
  '点击更换头像': 'Tap to change avatar',
  '头像不能超过10MB': 'Avatar must be under 10 MB',
  '头像上传失败': 'Avatar upload failed',
  '资料修改成功': 'Profile updated',
  '保存': 'Save',
  '座右铭': 'Motto',
  '写点什么介绍自己吧': 'Say something about yourself',
  '登录失效，已切换成本地数据，请重新登录':
      'Your session has expired. Switched to local data. Please sign in again.',
  '登录已失效': 'Session expired',
  '云同步登录已过期，请重新登录后再使用云同步功能，本地数据不受影响。':
      'Your cloud sync session has expired. Please sign in again to keep using cloud sync. Your local data is not affected.',
  '重新登录': 'Sign in again',
  '暂不': 'Not now',

  // ── 本地备份 ──
  '本地备份': 'Local Backup',
  '手动备份': 'Manual backup',
  '导出数据': 'Export data',
  '将所有数据导出为 zip 文件，可用于备份或迁移到其他设备':
      'Export all data as a zip file for backup or migration to another device',
  '导出': 'Export',
  '导入数据': 'Import data',
  '从备份文件导入数据，将覆盖当前所有数据':
      'Import data from a backup file; all current data will be overwritten',
  '导入': 'Import',
  '自动备份': 'Auto backup',
  '每 {h} 小时自动备份一次，保留最新 5 个':
      'Auto backup every {h} hours, keeping the latest 5',
  '开启后自动定期备份数据': 'When enabled, data is backed up automatically on a schedule',
  '立即备份': 'Back up now',
  '上次备份: {t}': 'Last backup: {t}',
  '{h}小时': '{h} h',
  '{d}天': '{d} d',
  '导出数据会生成一个 .zip 文件，包含所有数据和图片':
      'Exporting creates a .zip file containing all data and images',
  '选择保存路径后，可以通过微信、邮件等方式发送备份文件':
      'After choosing a save location, send the backup via WeChat, email, etc.',
  '在新设备上选择导入数据，选择备份文件即可恢复':
      'On a new device, choose Import data and select the backup file to restore',
  '导入数据会完全覆盖当前设备的数据，请谨慎操作':
      'Importing completely overwrites data on this device; proceed with caution',
  '已取消导出': 'Export cancelled',
  '导出成功': 'Export succeeded',
  '保存位置：{path}': 'Saved to: {path}',
  '备份文件已保存，包含:\n影视 {movies} · 书籍 {books} · 笔记 {notes} · 图片 {images}':
      'Backup saved, including:\nMovies {movies} · Books {books} · Notes {notes} · Images {images}',
  '导出失败': 'Export failed',
  '导出失败: {e}': 'Export failed: {e}',
  '确认导入': 'Confirm import',
  '导入数据将覆盖当前所有数据，此操作不可恢复。':
      'Importing overwrites all current data; this cannot be undone.',
  '已取消导入': 'Import cancelled',
  '导入成功': 'Import succeeded',
  '导入失败': 'Import failed',
  '导入失败: {e}': 'Import failed: {e}',
  '自动备份完成': 'Auto backup complete',
  '自动备份失败': 'Auto backup failed',
  '自动备份失败: {e}': 'Auto backup failed: {e}',
  // ── 服务器云同步-云数据分类 ──
  '云数据': 'Cloud data',
  '处理中…': 'Processing…',
  '点击管理云端数据': 'Manage cloud data',
  '敬请期待': 'Coming soon',
  '图片上传失败': 'Image upload failed',
  '影视云端数据': 'Movie cloud data',
  '云端暂无影视数据': 'No movie data in the cloud yet',
  '云端已有 {n} 部影视': '{n} movies & shows in the cloud',
  '本机数据上传至云端': 'Upload local data to cloud',
  '云端为空，直接上传并进入云端模式': 'Cloud is empty — upload now and switch to cloud mode',
  '清空云端现有数据，以本机数据整库覆盖':
      'Wipe cloud data and replace it with this device\'s library',
  '云端数据覆盖本机': 'Overwrite this device with cloud data',
  '清空本机影视数据，整库拉取云端数据，图片走网络':
      'Wipe local movie data and pull the full cloud library; images load from network',
  '直接使用云端数据': 'Use cloud data directly',
  '不动本机数据，所有增删改查实时走云端':
      'Local data stays untouched — all changes go to the cloud in real time',
  '已切换为云端模式': 'Switched to cloud mode.',
  '切换回本地模式': 'Switch back to local mode',
  '不移动数据，仅切换数据来源': 'No data is moved — only the data source changes',
  '覆盖云端数据': 'Overwrite cloud data',
  '云端已有影视数据，上传将清空云端现有数据并以本机数据覆盖，确定继续？':
      'The cloud already contains movie data. Uploading will wipe it and replace it with this device\'s library. Continue?',
  // ── 服务器云同步-书籍/游戏/笔记域 ──
  '书籍云端数据': 'Book cloud data',
  '游戏云端数据': 'Game cloud data',
  '笔记云端数据': 'Note cloud data',
  '云端暂无书籍数据': 'No book data in the cloud yet',
  '云端暂无游戏数据': 'No game data in the cloud yet',
  '云端暂无笔记数据': 'No note data in the cloud yet',
  '云端已有 {n} 本书籍': '{n} books in the cloud',
  '云端已有 {n} 款游戏': '{n} games in the cloud',
  '云端已有 {n} 条笔记': '{n} notes in the cloud',
  '云端已有书籍数据，上传将清空云端现有数据并以本机数据覆盖，确定继续？':
      'The cloud already contains book data. Uploading will wipe it and replace it with this device\'s library. Continue?',
  '云端已有游戏数据，上传将清空云端现有数据并以本机数据覆盖，确定继续？':
      'The cloud already contains game data. Uploading will wipe it and replace it with this device\'s library. Continue?',
  '云端已有笔记数据，上传将清空云端现有数据并以本机数据覆盖，确定继续？':
      'The cloud already contains note data. Uploading will wipe it and replace it with this device\'s library. Continue?',
  '云端数据覆盖本地': 'Overwrite local data with cloud',
  '将清空本机影视数据并以云端数据覆盖，确定继续？':
      'This will wipe local movie data and replace it with the cloud library. Continue?',
  '已上传 {n} 条记录，当前为云端模式': '{n} records uploaded. You are now in cloud mode.',
  '已拉取 {n} 条记录，当前为云端模式': '{n} records pulled. You are now in cloud mode.',
  '已切换为本地模式': 'Switched to local mode.',
  '云端模式': 'Cloud mode',
  '上传失败': 'Upload failed',
  '拉取失败': 'Pull failed',
  '准备中…': 'Preparing…',
  '正在处理图片（{done}/{total}）': 'Processing images ({done}/{total})',
  '正在上传数据（{done}/{total}）': 'Uploading records ({done}/{total})',
  '正在拉取云端数据…': 'Fetching cloud data…',
  '正在写入本地数据（{done}/{total}）': 'Writing local data ({done}/{total})',
  '云端操作失败': 'Cloud operation failed',
  '云端响应解析失败': 'Failed to parse the cloud response',
  '云端请求失败 (HTTP {code})': 'Cloud request failed (HTTP {code})',
  '上次上传中断，云端数据可能不完整，建议重新上传整库覆盖':
      'The previous upload was interrupted, so cloud data may be incomplete. Re-uploading the full library is recommended.',
  '重新上传': 'Re-upload',
  '稍后处理': 'Later',

  // ── 豆瓣搜索 douban ──
  '豆瓣搜索': 'Douban Search',
  '登录豆瓣后搜索影视和书籍，支持翻页':
      'Log in to Douban to search movies and books with pagination',
  '豆瓣登录': 'Douban Login',
  '我已登录': "I've logged in",
  '豆瓣登录成功': 'Logged in to Douban',
  '登录态有效': 'Login session is valid',
  '登录已失效，请重新登录': 'Session expired, please log in again',
  '保存代理': 'Save proxy',
  '豆瓣已登录，支持书籍/影视分类翻页搜索':
      'Logged in to Douban. Paginated book/movie category search is available',
  '未登录仅能使用综合搜索（首屏结果），登录后可分类翻页':
      'Without login only mixed search (first page) is available. Log in for category search with pagination',
  '登录豆瓣': 'Log in to Douban',
  '重新登录豆瓣': 'Re-login to Douban',
  '测试登录态': 'Test session',
  '清除豆瓣登录信息': 'Clear Douban login',
  '点击「登录豆瓣」在打开的页面中手动登录，登录成功后会自动返回':
      'Tap "Log in to Douban" and sign in manually on the opened page. It returns automatically on success',
  '未登录可使用综合搜索；登录后支持书籍、影视分类搜索和深度翻页':
      'Mixed search works without login. Login enables book/movie category search with deep pagination',
  '登录凭证仅保存在本机，用于搜索公开条目信息':
      'Credentials are stored only on this device and used solely for searching public entries',
  '请避免高频搜索，登录态接口调用过于频繁可能触发豆瓣账号风控':
      'Avoid high-frequency searches — excessive authenticated requests may trigger Douban account risk control',
  '代理仅对豆瓣搜索接口生效，封面图片仍走直连（不支持 SOCKS5）':
      'The proxy applies only to Douban search API calls; cover images are fetched directly (SOCKS5 unsupported)',
  '综合': 'Mixed',
  '分类翻页搜索需要先登录豆瓣': 'Category search with pagination requires Douban login',
  '去登录': 'Go to login',
  '豆瓣详情': 'Douban Detail',
  '详情加载失败，请稍后重试': 'Failed to load details, please try again later',
  '添加失败，请稍后重试': 'Failed to add, please try again later',
  '制片国家/地区': 'Country/Region',
  '片长': 'Runtime',
  '集数': 'Episodes',
  '又名': 'Aka',
  '出版年': 'Published',
  '页数': 'Pages',
  '定价': 'Price',

  // ── 局域网同步 ──
  '局域网设置': 'LAN Settings',
  '管理同步设备与连接': 'Manage sync devices and connections',
  '局域网同步': 'LAN Sync',
  '已关闭': 'Disabled',
  '启用局域网同步': 'Enable LAN sync',
  '正在切换同步状态...': 'Updating sync status...',
  '局域网同步已关闭': 'LAN sync is off',
  '开启后可发现同一局域网内的设备': 'Enable to discover devices on the same LAN',
  '局域网同步不是备份，数据仅在同一局域网内传输。':
      'LAN sync is not a backup. Data stays within your local network.',
  '备份与同步': 'Backup & Sync',
  '选择同步模式': 'Choose a sync mode',
  '增量同步与全量备份': 'Incremental sync and full backups',
  'S3 设置': 'S3 Settings',
  '请先配置 S3 存储': 'Configure S3 storage first',
  '选择云端备份': 'Choose a cloud backup',
  '将本地数据打包上传到云端': 'Package local data and upload it to the cloud',
  '同一局域网内多设备自动同步': 'Automatically sync multiple devices on the same LAN',
  '同一局域网内多设备自动同步，不经过云端':
      'Automatically sync devices on the same LAN without the cloud',
  '在同一局域网内自动同步多台设备': 'Automatically sync multiple devices on the same LAN',
  '正在发现同一局域网内的设备': 'Discovering devices on the same LAN',
  '同步服务启动失败': 'Sync service failed to start',
  '同步服务启动失败，请检查网络或防火墙':
      'Sync service failed to start. Check the network or firewall.',
  '本机信息': 'This device',
  '局域网设备': 'LAN devices',
  '{n} 台设备': '{n} devices',
  'Windows · 本机': 'Windows · This device',
  'Android · 本机': 'Android · This device',
  '可被发现': 'Discoverable',
  '未运行': 'Not running',
  '已找到设备': 'Device found',
  '同步中': 'Syncing',
  '未加入': 'Not joined',
  '加入同步': 'Join sync',
  '退出同步': 'Leave sync',
  '退出后，此设备将不再与本机同步数据。':
      'After leaving, this device will no longer sync with this device.',
  '局域网同步不是备份，可加入多台设备互相同步数据变化。':
      'LAN Sync is not a backup. Multiple devices can join and sync changes.',
  '设备加入后，后续修改会按最新操作自动同步。':
      'After joining, later changes sync automatically using the latest operation.',
  '已加入局域网同步': 'Joined LAN Sync',
  '暂未发现其他设备': 'No other devices found',
  '请在其他设备上打开局域网同步，并保持应用运行':
      'Open LAN Sync on another device and keep the app running',
  '手动添加设备': 'Add device manually',
  '输入对方设备的 IP 地址；Android 模拟器连接本机 Windows 时填写 10.0.2.2。':
      'Enter the other device’s IP address. Use 10.0.2.2 for Windows on the Android emulator host.',
  '设备 IP 地址': 'Device IP address',
  '无法连接该设备，请检查地址、防火墙和同步开关':
      'Could not connect. Check the address, firewall, and LAN Sync switch.',
  '两台设备的数据都发生了变化，请选择保留哪台设备的数据。':
      'Data changed on both devices. Choose which device to keep.',
  '使用本机数据': 'Use this device',
  '使用对方数据': 'Use the other device',
  '同步说明': 'About LAN Sync',
  '同步只在同一局域网且应用正在运行时进行，数据不会上传到互联网。':
      'Sync runs only while both apps are open on the same LAN. Data is not uploaded to the internet.',
  '将使用本机数据覆盖 {device}，对方设备当前数据将被替换。':
      'This device will overwrite {device}. Its current data will be replaced.',
  '将使用 {device} 的数据覆盖本机，本机当前数据将被替换。':
      'Data from {device} will overwrite this device. Current local data will be replaced.',
  '片单上传失败，请稍后重试': 'Playlist upload failed. Please try again later.',
  '自定义数据上传失败，请稍后重试': 'Custom data upload failed. Please try again later.',
  '图库名称上传失败，请稍后重试': 'Gallery name upload failed. Please try again later.',
  '主数据已上传，但附属数据上传不完整，请重新上传':
      'Main data was uploaded, but auxiliary data is incomplete. Please upload again.',
  '确认覆盖': 'Confirm overwrite',

  // ── 在线封面搜索 ──
  '在线搜索海报': 'Search posters online',
  '在线搜索封面': 'Search covers online',
  '选择图片来源': 'Choose an image source',
  '创建搜索页面失败': 'Could not create the search page',
  '搜索页面地址无效': 'Invalid search page address',
  '搜索页面加载失败，请稍后重试': 'Could not load the search page. Please try again later.',

  // ── 在线补全 ──
  '在线补全': 'Online Complete',
  '补全': 'Complete',
  '影视补全': 'Complete Movie / TV',
  '书籍补全': 'Complete Book',
  '游戏补全': 'Complete Game',
  '只更新当前条目，不会新增条目': 'Only updates this entry; nothing new is created',
  '可搜索或粘贴分享链接，只更新当前条目': 'Search or paste a share link; only updates this entry',
  '输入影视名称': 'Enter a movie / TV title',
  '粘贴链接，或输入书名': 'Paste a link or enter a book title',
  '粘贴链接，或输入游戏名': 'Paste a link or enter a game title',
  '影视链接暂不支持，请直接搜索': 'Movie / TV links are not supported; please search instead',
  '支持豆瓣书籍、微信读书链接': 'Supports Douban book and WeRead links',
  '支持 Steam、豆瓣游戏链接': 'Supports Steam and Douban game links',
  '搜索来源': 'Search sources',
  '暂无可用搜索来源，可在设置中启用': 'No search source available; enable one in Settings',
  '继续': 'Continue',
  '粘贴剪切板': 'Paste from clipboard',
  '剪切板为空': 'Clipboard is empty',
  '粘贴失败，请重试': 'Paste failed, please try again',
  '请选择至少一个来源': 'Select at least one source',
  '已解析链接': 'Link parsed',
  '{source}还有 {n} 条结果，点击展开': 'Show {n} more from {source}',
  '解析失败，请稍后重试': 'Failed to parse, please try again later',
  '该链接仅适用于书籍': 'This link only works for books',
  '该链接仅适用于游戏': 'This link only works for games',
  '影视链接暂不支持，请改用搜索':
      'Movie / TV links are not supported yet; please search instead',
  '链接不受支持，请粘贴豆瓣书籍 / 游戏、微信读书或 Steam 链接':
      'Unsupported link. Paste a Douban book / game, WeRead, or Steam link',
  '链接可能已失效，请检查后重试': 'The link may be invalid; please check and retry',
  '暂不支持该来源': 'This source is not supported',
  '当前为空': 'Currently empty',
  '原名': 'Original Title',
  '页': 'pages',
  '应用': 'Apply',
  '已补全 {n} 项': '{n} items filled',
  '应用失败，请稍后重试': 'Failed to apply, please try again later',
  '封面下载失败，请稍后重试': 'Cover download failed, please try again later',
  '当前 {n} 章': 'Current: {n} chapters',
  '当前 {n} 集': 'Current: {n} episodes',
  '共 {n} 集': '{n} episodes',
  '已看 {n} 集': '{n} watched',
  '剧集列表': 'Episodes',
  '该来源未提供可补全的信息': 'This source has no information available to fill',
  '搜索失败，请检查网络或代理（{sources}）':
      'Search failed. Check your network or proxy ({sources})',
  '已补全 {n} 项，剧集/目录合并失败':
      '{n} items filled, but episode / chapter merging failed',
  '封面下载失败': 'Cover download failed',
  '是否跳过封面，继续应用其它已选字段？': 'Skip the cover and apply the other selected fields?',
  '跳过封面': 'Skip cover',
  '在线数据来自豆瓣、TMDB、Bangumi、Steam、微信读书等第三方网站，仅供个人整理收藏使用；请遵守各平台用户协议，勿用于商业用途。':
      'Online data comes from third-party sites such as Douban, TMDB, Bangumi, Steam, and WeRead, and is intended for personal organization only. Please follow the terms of service of each platform and do not use the data commercially.',
};
