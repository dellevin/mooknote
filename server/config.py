"""配置常量"""
import os

BASE_DIR = os.path.dirname(os.path.abspath(__file__))
DB_PATH = os.path.join(BASE_DIR, "stats.db")
JWT_SECRET = os.environ.get("JWT_SECRET", "mooknote-server-secret-change-me")
JWT_EXPIRE_HOURS = int(os.environ.get("JWT_EXPIRE_HOURS", "72"))
# 崩溃上报保留天数（同一签名仍发生时会重新上报）
CRASH_RETENTION_DAYS = int(os.environ.get("CRASH_RETENTION_DAYS", "90"))
# 已处理反馈保留天数（待处理的一直保留）
FEEDBACK_DONE_RETENTION_DAYS = int(os.environ.get("FEEDBACK_DONE_RETENTION_DAYS", "180"))
# stats.db 自动备份：每天上午/下午各一份，保留最近 N 天
BACKUP_HOURS = tuple(int(h) for h in os.environ.get("BACKUP_HOURS", "6,18").split(","))
BACKUP_KEEP_DAYS = int(os.environ.get("BACKUP_KEEP_DAYS", "5"))
# 增强搜索 Token 校验服务（vipapi）
VIP_API_BASE = os.environ.get("VIP_API_BASE", "http://vipapi.mooknote.iletter.top")
# 公开分享链接只使用该固定地址，不信任请求 Host。
PUBLIC_BASE_URL = os.environ.get(
    "PUBLIC_BASE_URL", "https://api.mooknote.iletter.top"
).rstrip("/")
SHARE_ASSET_DIR = os.path.join(BASE_DIR, "data", "movie_shares")
# 匿名分享创建限流（单进程内按 request.remote_addr 计数）。
SHARE_RATE_LIMIT_REQUESTS = int(os.environ.get("SHARE_RATE_LIMIT_REQUESTS", "10"))
SHARE_RATE_LIMIT_WINDOW_SECONDS = int(
    os.environ.get("SHARE_RATE_LIMIT_WINDOW_SECONDS", "60")
)
SHARE_RATE_LIMIT_MAX_SOURCES = int(
    os.environ.get("SHARE_RATE_LIMIT_MAX_SOURCES", "10000")
)
# 分享存储是永久快照，不自动过期；创建时在数据库写事务内检查以下硬上限。
SHARE_MAX_RECORDS = int(os.environ.get("SHARE_MAX_RECORDS", "100000"))
SHARE_MAX_ASSET_BYTES = int(
    os.environ.get("SHARE_MAX_ASSET_BYTES", str(10 * 1024 * 1024 * 1024))
)
# 崩溃遗留文件至少保留一小时，避免误删仍在编码/提交的上传。
SHARE_ORPHAN_GRACE_SECONDS = int(
    os.environ.get("SHARE_ORPHAN_GRACE_SECONDS", "3600")
)
# 兼容 Excel 导入接口的既有 300 MiB 请求体；分享接口另行限制为约 5.31 MiB。
MAX_REQUEST_BODY_BYTES = 300 * 1024 * 1024
