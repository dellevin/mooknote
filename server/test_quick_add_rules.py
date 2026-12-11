import gc
import json
import os
import tempfile
import unittest

from flask import Flask

import database
from admin_api import register_admin_routes
from auth import make_token
from sync_api import register_sync_routes
from report_api import register_report_routes
from web_ui import DASHBOARD_HTML, register_web_routes


class QuickAddRulesApiTest(unittest.TestCase):
    def setUp(self):
        fd, self.db_path = tempfile.mkstemp(suffix=".db")
        os.close(fd)
        database.DB_PATH = self.db_path
        database.init_db()

        self.app = Flask(__name__)
        register_sync_routes(self.app, start_cleaner=False)
        register_report_routes(self.app)
        register_admin_routes(self.app)
        register_web_routes(self.app)
        self.client = self.app.test_client()
        token = make_token(1, "admin")
        self.headers = {"Authorization": f"Bearer {token}"}

    def tearDown(self):
        self.client = None
        self.app = None
        gc.collect()
        for suffix in ("", "-shm", "-wal"):
            try:
                os.remove(self.db_path + suffix)
            except FileNotFoundError:
                pass

    def test_public_endpoint_returns_empty_bundle_by_default(self):
        response = self.client.get("/api/quick-add/rules")
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.json["code"], 0)
        self.assertEqual(response.json["data"]["schema_version"], 5)
        self.assertNotIn("rules_version", response.json["data"])
        self.assertEqual(response.json["data"]["rules"], [])

    def test_admin_publishes_multiple_ordered_rules(self):
        first_script = "return JSON.stringify({title: ''});"
        second_script = """(function() {
          let title = document.querySelector('h1.primary');
          if (!title) title = document.querySelector('h1.fallback');
          return JSON.stringify({title: title ? title.textContent.trim() : ''});
        })()"""
        payload = {
            "schema_version": 5,
            "rules": [
                {
                    "name": "豆瓣电影规则 A",
                    "script": first_script,
                },
                {
                    "name": "豆瓣电影规则 B",
                    "script": second_script,
                },
            ],
        }
        response = self.client.put(
            "/api/admin/quick-add/rules", json=payload, headers=self.headers
        )
        self.assertEqual(response.status_code, 200)

        public = self.client.get("/api/quick-add/rules").json
        self.assertNotIn("rules_version", public["data"])
        rules = public["data"]["rules"]
        self.assertEqual(
            [rule["name"] for rule in rules],
            ["豆瓣电影规则 A", "豆瓣电影规则 B"],
        )
        self.assertNotIn("url_pattern", rules[0])
        self.assertNotIn("open_mode", rules[0])
        self.assertIn("if (!title)", rules[1]["script"])

    def test_v3_rules_migrate_without_open_mode(self):
        old_bundle = {
            "schema_version": 3,
            "rules_version": "old",
            "rules": [{
                "name": "旧规则",
                "url_pattern": "example",
                "open_mode": "mobile",
                "script": "(function(){})()",
            }],
        }
        with database.get_db() as conn:
            conn.execute(
                "UPDATE kv_settings SET value=? WHERE key=?",
                (json.dumps(old_bundle), "quick_add_rules_v1"),
            )
            conn.commit()

        database.init_db()
        rule = self.client.get("/api/quick-add/rules").json["data"]["rules"][0]
        self.assertEqual(rule["name"], "旧规则")
        self.assertNotIn("url_pattern", rule)
        self.assertNotIn("open_mode", rule)

    def test_v5_rules_remove_legacy_rules_version(self):
        old_bundle = {
            "schema_version": 5,
            "rules_version": "legacy",
            "rules": [{"name": "规则", "script": "(function(){})()"}],
        }
        with database.get_db() as conn:
            conn.execute(
                "UPDATE kv_settings SET value=? WHERE key=?",
                (json.dumps(old_bundle), "quick_add_rules_v1"),
            )
            conn.commit()

        database.init_db()
        bundle = self.client.get("/api/quick-add/rules").json["data"]
        self.assertNotIn("rules_version", bundle)
        self.assertEqual(bundle["rules"][0]["name"], "规则")

    def test_admin_rejects_old_schema(self):
        payload = {
            "schema_version": 3,
            "rules_version": "1",
            "rules": [{
                "name": "旧版规则",
                "url_pattern": "example",
                "script": "(function(){})()",
            }],
        }
        response = self.client.put(
            "/api/admin/quick-add/rules", json=payload, headers=self.headers
        )
        self.assertEqual(response.status_code, 400)

    def test_admin_ignores_legacy_url_pattern(self):
        payload = {
            "schema_version": 5,
            "rules": [{
                "name": "规则",
                "url_pattern": "[",
                "script": "(function(){})()",
            }],
        }
        response = self.client.put(
            "/api/admin/quick-add/rules", json=payload, headers=self.headers
        )
        self.assertEqual(response.status_code, 200)
        rule = self.client.get("/api/quick-add/rules").json["data"]["rules"][0]
        self.assertNotIn("url_pattern", rule)

    def test_admin_endpoint_requires_login(self):
        response = self.client.get("/api/admin/quick-add/rules")
        self.assertEqual(response.status_code, 401)

    def test_enhance_video_routes_and_legacy_setting_removed(self):
        self.assertEqual(self.client.get("/api/enhance-video").status_code, 404)
        self.assertEqual(self.client.get("/api/admin/enhance-video").status_code, 404)
        self.assertEqual(self.client.put("/api/admin/enhance-video", json={"value": "x"}).status_code, 404)

        with database.get_db() as conn:
            conn.execute(
                "INSERT INTO kv_settings (key, value, updated_at) VALUES (?, ?, ?)",
                ("enhance_video_value", "legacy", "2026-01-01T00:00:00+00:00"),
            )
            conn.commit()
        database.init_db()
        with database.get_db() as conn:
            row = conn.execute(
                "SELECT 1 FROM kv_settings WHERE key=?", ("enhance_video_value",)
            ).fetchone()
        self.assertIsNone(row)

    def test_feedback_supports_multiple_user_and_developer_messages(self):
        created = self.client.post(
            "/api/feedback",
            json={"device_hash": "device-a", "content": "初始问题"},
        )
        self.assertEqual(created.status_code, 200)
        feedback_id = created.json["id"]

        first = self.client.get(
            "/api/feedback", query_string={"device_hash": "device-a"}
        ).json["items"][0]
        self.assertEqual(
            [(m["sender"], m["content"]) for m in first["messages"]],
            [("user", "初始问题")],
        )

        admin_reply = self.client.post(
            f"/api/admin/feedback/{feedback_id}/messages",
            json={"content": "第一次回复", "status": "done"},
            headers=self.headers,
        )
        self.assertEqual(admin_reply.status_code, 200)
        after_reply = self.client.get(
            "/api/feedback", query_string={"device_hash": "device-a"}
        ).json["items"][0]
        self.assertEqual(after_reply["status"], "pending")

        status_update = self.client.put(
            f"/api/admin/feedback/{feedback_id}",
            json={"status": "done"},
            headers=self.headers,
        )
        self.assertEqual(status_update.status_code, 200)

        user_reply = self.client.post(
            f"/api/feedback/{feedback_id}/messages",
            json={"device_hash": "device-a", "content": "继续追问"},
        )
        self.assertEqual(user_reply.status_code, 200)

        admin_second_reply = self.client.post(
            f"/api/admin/feedback/{feedback_id}/messages",
            json={"content": "第二次回复", "status": "done"},
            headers=self.headers,
        )
        self.assertEqual(admin_second_reply.status_code, 200)

        item = self.client.get(
            "/api/feedback", query_string={"device_hash": "device-a"}
        ).json["items"][0]
        self.assertEqual(item["status"], "done")
        self.assertEqual(
            [(m["sender"], m["content"]) for m in item["messages"]],
            [
                ("user", "初始问题"),
                ("developer", "第一次回复"),
                ("user", "继续追问"),
                ("developer", "第二次回复"),
            ],
        )

        forbidden = self.client.post(
            f"/api/feedback/{feedback_id}/messages",
            json={"device_hash": "device-b", "content": "越权回复"},
        )
        self.assertEqual(forbidden.status_code, 404)

    def test_legacy_feedback_reply_migrates_to_messages(self):
        with database.get_db() as conn:
            conn.execute(
                "INSERT INTO feedback "
                "(device_hash, content, contact, app_version, device_type, status, reply, created_at, updated_at) "
                "VALUES (?, ?, '', '', '', 'done', ?, ?, ?)",
                ("legacy-hash", "旧反馈", "旧回复", "2026-01-01", "2026-01-02"),
            )
            conn.commit()

        database.init_db()
        with database.get_db() as conn:
            messages = conn.execute(
                "SELECT sender, content FROM feedback_messages ORDER BY id"
            ).fetchall()
        self.assertEqual(
            [(m["sender"], m["content"]) for m in messages],
            [("user", "旧反馈"), ("developer", "旧回复")],
        )

    def test_dashboard_exports_quick_rule_handlers(self):
        self.assertIn("window.showQuickRules=showQuickRules", DASHBOARD_HTML)
        self.assertNotIn("发布规则", DASHBOARD_HTML)
        self.assertNotIn("window.saveQuickRules", DASHBOARD_HTML)
        self.assertIn("persistQuickRules", DASHBOARD_HTML)
        self.assertIn("window.addQuickRule=addQuickRule", DASHBOARD_HTML)
        self.assertIn("window.editQuickRule=editQuickRule", DASHBOARD_HTML)
        self.assertIn('id="quickRulesList"', DASHBOARD_HTML)
        self.assertNotIn("quickRulesVersion", DASHBOARD_HTML)
        self.assertNotIn("rules_version", DASHBOARD_HTML)
        self.assertIn('id="sidebarCollapseBtn"', DASHBOARD_HTML)
        self.assertIn('id="homeView"', DASHBOARD_HTML)
        self.assertIn("window.showHome=showHome", DASHBOARD_HTML)
        self.assertEqual(DASHBOARD_HTML.count('class="home-shortcut"'), 5)
        self.assertNotIn("增强视频校验值", DASHBOARD_HTML)
        self.assertNotIn("enhance-video", DASHBOARD_HTML)
        self.assertNotIn("showEnhance", DASHBOARD_HTML)
        self.assertNotIn("enhanceView", DASHBOARD_HTML)
        self.assertIn("var currentMonth=now.getFullYear()+'年'+(now.getMonth()+1)+'月'", DASHBOARD_HTML)
        self.assertIn("(maxOrder===null?0:maxOrder)+1", DASHBOARD_HTML)
        self.assertIn("setSidebarCollapsed(localStorage.getItem('sidebarCollapsed')==='1');\nshowHome();", DASHBOARD_HTML)
        self.assertIn("sidebar-collapsed", DASHBOARD_HTML)
        sidebar_labels = [
            "首页",
            "软件更新日志",
            "excel导出日志",
            "快捷添加解析规则",
            "运行日志上报",
            "用户一键反馈",
        ]
        positions = [DASHBOARD_HTML.index(f"<span>{label}</span>") for label in sidebar_labels]
        self.assertEqual(positions, sorted(positions))
        self.assertNotIn("quickRulesEditors", DASHBOARD_HTML)
        self.assertNotIn("quick-rule-mode", DASHBOARD_HTML)

    def test_dashboard_and_stylesheets_are_served(self):
        dashboard = self.client.get("/admin/dashboard")
        self.assertEqual(dashboard.status_code, 200)
        self.assertIn(b'/static/admin.css', dashboard.data)
        admin_css = self.client.get("/static/admin.css")
        login_css = self.client.get("/static/login.css")
        self.assertEqual(admin_css.status_code, 200)
        self.assertEqual(login_css.status_code, 200)
        admin_css.close()
        login_css.close()


if __name__ == "__main__":
    unittest.main()
