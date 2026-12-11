"""数据库初始化与管理"""
import json
import sqlite3
from datetime import datetime, timezone
from config import DB_PATH


def get_db() -> sqlite3.Connection:
    conn = sqlite3.connect(DB_PATH)
    conn.row_factory = sqlite3.Row
    conn.execute("PRAGMA foreign_keys=ON")
    return conn


def feedback_rows_with_messages(conn, rows):
    """将反馈行转换为字典，并附加按时间排序的完整对话。"""
    items = [dict(row) for row in rows]
    if not items:
        return items
    ids = [item["id"] for item in items]
    placeholders = ",".join("?" for _ in ids)
    messages = conn.execute(
        f"SELECT id, feedback_id, sender, content, created_at "
        f"FROM feedback_messages WHERE feedback_id IN ({placeholders}) "
        "ORDER BY created_at ASC, id ASC",
        ids,
    ).fetchall()
    grouped = {item_id: [] for item_id in ids}
    for message in messages:
        grouped[message["feedback_id"]].append(dict(message))
    for item in items:
        item["messages"] = grouped[item["id"]]
    return items


def init_db():
    with get_db() as conn:
        # WAL 模式持久化在 DB 文件中，只需初始化时设置一次
        conn.execute("PRAGMA journal_mode=WAL")

        # 更新日志表
        conn.execute("""
            CREATE TABLE IF NOT EXISTS changelog (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                version TEXT NOT NULL,
                date TEXT NOT NULL,
                features TEXT NOT NULL DEFAULT '[]',
                sort_order INTEGER DEFAULT 0,
                is_deleted INTEGER DEFAULT 0,
                created_at TEXT NOT NULL
            )
        """)

        # 兼容旧表：补充软删除字段
        cl_cols = [r[1] for r in conn.execute("PRAGMA table_info(changelog)").fetchall()]
        if "is_deleted" not in cl_cols:
            conn.execute("ALTER TABLE changelog ADD COLUMN is_deleted INTEGER DEFAULT 0")

        conn.execute("""
            CREATE TABLE IF NOT EXISTS admin_users (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                username TEXT UNIQUE NOT NULL,
                password_hash TEXT NOT NULL,
                created_at TEXT NOT NULL
            )
        """)

        # 静态页面表（用户服务协议、隐私政策）
        conn.execute("""
            CREATE TABLE IF NOT EXISTS pages (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                slug TEXT UNIQUE NOT NULL,
                title TEXT NOT NULL,
                content TEXT NOT NULL DEFAULT '',
                updated_at TEXT NOT NULL
            )
        """)

        # 通用键值配置表（可在数据库中手动修改值）
        conn.execute("""
            CREATE TABLE IF NOT EXISTS kv_settings (
                key TEXT PRIMARY KEY,
                value TEXT NOT NULL DEFAULT '',
                updated_at TEXT NOT NULL
            )
        """)
        default_settings = {
            "quick_add_rules_v1": json.dumps({
                "schema_version": 5,
                "rules": [],
            }, ensure_ascii=False),
        }
        now = datetime.now(timezone.utc).isoformat()
        for key, value in default_settings.items():
            conn.execute(
                "INSERT OR IGNORE INTO kv_settings (key, value, updated_at) VALUES (?, ?, ?)",
                (key, value, now),
            )

        # 清理已下线的增强视频校验值
        conn.execute("DELETE FROM kv_settings WHERE key='enhance_video_value'")

        # 将早期规则迁移为 v5：规则由用户手动选择，不再按 URL 匹配。
        row = conn.execute(
            "SELECT value FROM kv_settings WHERE key=?", ("quick_add_rules_v1",)
        ).fetchone()
        try:
            old_bundle = json.loads(row["value"]) if row else None
        except (TypeError, ValueError):
            old_bundle = None
        if isinstance(old_bundle, dict) and old_bundle.get("schema_version") in (1, 2, 3, 4):
            if old_bundle.get("schema_version") == 1:
                names = {
                    "douban.movie": "豆瓣影视",
                    "douban.book": "豆瓣书籍",
                    "douban.game": "豆瓣游戏",
                    "fanqie.book": "番茄阅读",
                    "steam.game": "Steam 游戏",
                }
                migrated_rules = []
                for rule_key, rule in (old_bundle.get("rules") or {}).items():
                    name = names.get(rule_key)
                    script = rule.get("script") if isinstance(rule, dict) else None
                    if name and isinstance(script, str) and script.strip():
                        migrated_rules.append({
                            "name": name,
                            "script": script,
                        })
            else:
                migrated_rules = []
                for rule in old_bundle.get("rules") or []:
                    if not isinstance(rule, dict):
                        continue
                    script = rule.get("script")
                    if isinstance(script, str) and script.strip():
                        migrated_rules.append({
                            "name": rule.get("name", ""),
                            "script": script,
                        })
            migrated = {
                "schema_version": 5,
                "rules": migrated_rules,
            }
            conn.execute(
                "UPDATE kv_settings SET value=?, updated_at=? WHERE key=?",
                (json.dumps(migrated, ensure_ascii=False), now, "quick_add_rules_v1"),
            )
        elif (
            isinstance(old_bundle, dict)
            and old_bundle.get("schema_version") == 5
            and "rules_version" in old_bundle
        ):
            old_bundle.pop("rules_version", None)
            conn.execute(
                "UPDATE kv_settings SET value=?, updated_at=? WHERE key=?",
                (json.dumps(old_bundle, ensure_ascii=False), now, "quick_add_rules_v1"),
            )

        # 带图 Excel 导出任务表：记录谁请求的、状态、结果（文件定期清理，记录保留数天）
        conn.execute("""
            CREATE TABLE IF NOT EXISTS export_tasks (
                id TEXT PRIMARY KEY,
                device_hash TEXT NOT NULL,
                types TEXT NOT NULL,
                status TEXT NOT NULL DEFAULT 'queued',
                error TEXT DEFAULT '',
                lang TEXT DEFAULT 'zh',
                upload_path TEXT DEFAULT '',
                file_path TEXT DEFAULT '',
                created_at TEXT NOT NULL,
                started_at TEXT,
                finished_at TEXT,
                downloaded INTEGER DEFAULT 0
            )
        """)
        conn.execute("CREATE INDEX IF NOT EXISTS idx_export_status ON export_tasks(status, created_at)")

        # 兼容旧表：补充可能缺失的列
        et_cols = [r[1] for r in conn.execute("PRAGMA table_info(export_tasks)").fetchall()]
        if "with_reviews" not in et_cols:
            conn.execute("ALTER TABLE export_tasks ADD COLUMN with_reviews INTEGER DEFAULT 0")

        # 崩溃上报表（App 端匿名上报，signature 聚合相同崩溃）
        conn.execute("""
            CREATE TABLE IF NOT EXISTS crash_reports (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                signature TEXT NOT NULL,
                device_hash TEXT NOT NULL,
                app_version TEXT DEFAULT '',
                device_type TEXT DEFAULT '',
                error TEXT NOT NULL,
                created_at TEXT NOT NULL
            )
        """)
        conn.execute("CREATE INDEX IF NOT EXISTS idx_crash_sig ON crash_reports(signature)")
        conn.execute("CREATE INDEX IF NOT EXISTS idx_crash_time ON crash_reports(created_at)")

        # 意见反馈表（App 端提交，后台回复）
        conn.execute("""
            CREATE TABLE IF NOT EXISTS feedback (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                device_hash TEXT NOT NULL,
                content TEXT NOT NULL,
                contact TEXT DEFAULT '',
                app_version TEXT DEFAULT '',
                device_type TEXT DEFAULT '',
                status TEXT NOT NULL DEFAULT 'pending',
                reply TEXT DEFAULT '',
                created_at TEXT NOT NULL,
                updated_at TEXT NOT NULL
            )
        """)
        conn.execute("CREATE INDEX IF NOT EXISTS idx_feedback_status ON feedback(status, created_at)")

        # 反馈对话消息：用户和开发者可围绕同一条反馈持续交流
        conn.execute("""
            CREATE TABLE IF NOT EXISTS feedback_messages (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                feedback_id INTEGER NOT NULL,
                sender TEXT NOT NULL CHECK(sender IN ('user', 'developer')),
                content TEXT NOT NULL,
                created_at TEXT NOT NULL,
                FOREIGN KEY(feedback_id) REFERENCES feedback(id) ON DELETE CASCADE
            )
        """)
        conn.execute(
            "CREATE INDEX IF NOT EXISTS idx_feedback_message_time "
            "ON feedback_messages(feedback_id, created_at, id)"
        )

        # 兼容旧数据：原反馈内容和单次管理员回复转为会话中的消息。
        conn.execute("""
            INSERT INTO feedback_messages (feedback_id, sender, content, created_at)
            SELECT f.id, 'user', f.content, f.created_at
            FROM feedback f
            WHERE TRIM(f.content) <> ''
              AND NOT EXISTS (
                  SELECT 1 FROM feedback_messages m WHERE m.feedback_id=f.id
              )
        """)
        conn.execute("""
            INSERT INTO feedback_messages (feedback_id, sender, content, created_at)
            SELECT f.id, 'developer', f.reply, f.updated_at
            FROM feedback f
            WHERE TRIM(f.reply) <> ''
              AND NOT EXISTS (
                  SELECT 1 FROM feedback_messages m
                  WHERE m.feedback_id=f.id AND m.sender='developer'
              )
        """)

        conn.commit()

    # 自动创建默认管理员
    with get_db() as conn:
        existing = conn.execute("SELECT COUNT(*) FROM admin_users").fetchone()[0]
        if existing == 0:
            import hashlib
            default_pw = hashlib.sha256("admin123".encode()).hexdigest()
            conn.execute(
                "INSERT INTO admin_users (username, password_hash, created_at) VALUES (?, ?, ?)",
                ("admin", default_pw, datetime.now(timezone.utc).isoformat()),
            )
            conn.commit()
            print("默认管理员账号: admin / admin123")
