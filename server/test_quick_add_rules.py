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
from web_ui import DASHBOARD_HTML, register_web_routes


class QuickAddRulesApiTest(unittest.TestCase):
    def setUp(self):
        fd, self.db_path = tempfile.mkstemp(suffix=".db")
        os.close(fd)
        database.DB_PATH = self.db_path
        database.init_db()

        self.app = Flask(__name__)
        register_sync_routes(self.app, start_cleaner=False)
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
        self.assertEqual(response.json["data"]["schema_version"], 4)
        self.assertEqual(response.json["data"]["rules"], [])

    def test_admin_publishes_multiple_ordered_rules_for_same_url(self):
        first_script = "return JSON.stringify({title: ''});"
        second_script = """(function() {
          let title = document.querySelector('h1.primary');
          if (!title) title = document.querySelector('h1.fallback');
          return JSON.stringify({title: title ? title.textContent.trim() : ''});
        })()"""
        payload = {
            "schema_version": 4,
            "rules_version": "2026.12.03.1",
            "rules": [
                {
                    "name": "豆瓣电影规则 A",
                    "url_pattern": r"movie\.douban\.com/subject/\d+",
                    "script": first_script,
                },
                {
                    "name": "豆瓣电影规则 B",
                    "url_pattern": r"douban\.com/subject/",
                    "script": second_script,
                },
            ],
        }
        response = self.client.put(
            "/api/admin/quick-add/rules", json=payload, headers=self.headers
        )
        self.assertEqual(response.status_code, 200)

        public = self.client.get("/api/quick-add/rules").json
        rules = public["data"]["rules"]
        self.assertEqual(
            [rule["name"] for rule in rules],
            ["豆瓣电影规则 A", "豆瓣电影规则 B"],
        )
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
        self.assertNotIn("open_mode", rule)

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

    def test_admin_rejects_invalid_url_regex(self):
        payload = {
            "schema_version": 4,
            "rules_version": "1",
            "rules": [{
                "name": "错误规则",
                "url_pattern": "[",
                "script": "(function(){})()",
            }],
        }
        response = self.client.put(
            "/api/admin/quick-add/rules", json=payload, headers=self.headers
        )
        self.assertEqual(response.status_code, 400)

    def test_admin_endpoint_requires_login(self):
        response = self.client.get("/api/admin/quick-add/rules")
        self.assertEqual(response.status_code, 401)

    def test_dashboard_exports_quick_rule_handlers(self):
        self.assertIn("window.showQuickRules=showQuickRules", DASHBOARD_HTML)
        self.assertIn("window.saveQuickRules=saveQuickRules", DASHBOARD_HTML)
        self.assertIn("window.addQuickRule=addQuickRule", DASHBOARD_HTML)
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
