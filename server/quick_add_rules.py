"""快捷添加云端解析规则的格式与校验。"""

MAX_RULES = 50
MAX_NAME_LENGTH = 100
MAX_SCRIPT_LENGTH = 64 * 1024
MAX_BUNDLE_LENGTH = 256 * 1024


def empty_rule_bundle():
    return {"schema_version": 5, "rules": []}


def validate_rule_bundle(payload):
    if not isinstance(payload, dict):
        return None, "规则包必须是 JSON 对象"
    if payload.get("schema_version") != 5:
        return None, "schema_version 必须为 5"

    raw_rules = payload.get("rules")
    if not isinstance(raw_rules, list) or not raw_rules:
        return None, "rules 至少需要包含一条规则"
    if len(raw_rules) > MAX_RULES:
        return None, f"rules 不能超过 {MAX_RULES} 条"

    rules = []
    for index, value in enumerate(raw_rules, start=1):
        if not isinstance(value, dict):
            return None, f"第 {index} 条规则必须是对象"

        name = value.get("name")
        script = value.get("script")
        if not isinstance(name, str) or not name.strip():
            return None, f"第 {index} 条规则的 name 不能为空"
        if len(name) > MAX_NAME_LENGTH:
            return None, f"第 {index} 条规则的 name 不能超过 100 个字符"
        if not isinstance(script, str) or not script.strip():
            return None, f"第 {index} 条规则的 script 不能为空"
        if len(script) > MAX_SCRIPT_LENGTH:
            return None, f"第 {index} 条规则的 script 不能超过 64KB"

        rules.append({
            "name": name.strip(),
            "script": script,
        })

    return {
        "schema_version": 5,
        "rules": rules,
    }, None
