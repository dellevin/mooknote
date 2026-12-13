"""stats.db 与公开分享封面自动备份：每天上午/下午各一份，保留最近 N 天。"""
import json
import os
import re
import secrets
import shutil
import sqlite3
import time
from contextlib import closing
from datetime import datetime

from config import DB_PATH, BASE_DIR, BACKUP_HOURS, BACKUP_KEEP_DAYS, SHARE_ASSET_DIR

BACKUP_DIR = os.path.join(BASE_DIR, "backups")
CLAIM_STALE_SECONDS = 30 * 60
TEMP_STALE_SECONDS = 60 * 60
_SAFE_COVER_RE = re.compile(r"^[A-Za-z0-9_-]+\.webp$")
_SLOT_STATE_RE = re.compile(r"^\.backup_(\d{8}_\d{2})\.(claim|done|recover)$")
_FINAL_DB_RE = re.compile(r"^stats_(\d{8}_\d{6}_\d{6}_[0-9a-f]{8})\.db$")
_FINAL_ASSET_RE = re.compile(r"^movie_shares_(\d{8}_\d{6}_\d{6}_[0-9a-f]{8})$")
_TEMP_RE = re.compile(r"^\.(?:stats_.+\.db|movie_shares_.+|backup_.+\.done)\.tmp$")


def _reserve_backup_paths():
    """预留跨进程唯一的临时路径和最终路径。"""
    os.makedirs(BACKUP_DIR, exist_ok=True)
    for _ in range(100):
        stamp = datetime.now().strftime("%Y%m%d_%H%M%S_%f")
        suffix = f"{stamp}_{secrets.token_hex(4)}"
        db_final = os.path.join(BACKUP_DIR, f"stats_{suffix}.db")
        assets_final = os.path.join(BACKUP_DIR, f"movie_shares_{suffix}")
        db_temp = os.path.join(BACKUP_DIR, f".stats_{suffix}.db.tmp")
        assets_temp = os.path.join(BACKUP_DIR, f".movie_shares_{suffix}.tmp")
        try:
            os.mkdir(assets_temp)
        except FileExistsError:
            continue
        return db_temp, assets_temp, db_final, assets_final
    raise FileExistsError("无法分配唯一备份名称")


def _snapshot_database(dest):
    src = sqlite3.connect(DB_PATH, timeout=30)
    try:
        dst = sqlite3.connect(dest, timeout=30)
        try:
            src.backup(dst)
        finally:
            dst.close()
    finally:
        src.close()


def _copy_snapshot_covers(db_snapshot, covers_dest):
    """复制快照引用的可用封面，返回缺失或不安全的引用。"""
    with closing(sqlite3.connect(db_snapshot)) as conn:
        filenames = {
            row[0]
            for row in conn.execute(
                "SELECT cover_file FROM movie_shares WHERE cover_file IS NOT NULL"
            )
        }
    missing = []
    for filename in sorted(filenames):
        if not _SAFE_COVER_RE.fullmatch(filename or ""):
            missing.append(filename)
            continue
        source = os.path.join(SHARE_ASSET_DIR, filename)
        if not os.path.isfile(source):
            missing.append(filename)
            continue
        shutil.copy2(source, os.path.join(covers_dest, filename))
    return missing


def _remove_path(path):
    try:
        if os.path.isdir(path):
            shutil.rmtree(path)
        else:
            os.remove(path)
    except FileNotFoundError:
        pass


def _remove_backup_pair(db_dest, covers_dest):
    for path in (db_dest, covers_dest):
        _remove_path(path)


def _write_json(path, value):
    with open(path, "x", encoding="utf-8") as output:
        json.dump(value, output, ensure_ascii=False, separators=(",", ":"))
        output.flush()
        os.fsync(output.fileno())


def _backup_once():
    """先完成临时快照，再原子发布名称；done marker 由 slot 执行器最后写入。"""
    db_temp, assets_temp, db_final, assets_final = _reserve_backup_paths()
    published = []
    try:
        _snapshot_database(db_temp)
        missing = _copy_snapshot_covers(db_temp, assets_temp)
        manifest = {
            "version": 1,
            "database": os.path.basename(db_final),
            "assets": os.path.basename(assets_final),
            "missing_covers": missing,
        }
        _write_json(os.path.join(assets_temp, "manifest.json"), manifest)
        os.replace(assets_temp, assets_final)
        published.append(assets_final)
        os.replace(db_temp, db_final)
        published.append(db_final)
        return db_final, assets_final
    except BaseException:
        for path in (db_temp, assets_temp, *published):
            _remove_path(path)
        raise


def _slot_paths(slot):
    prefix = os.path.join(BACKUP_DIR, f".backup_{slot}")
    return prefix + ".claim", prefix + ".done", prefix + ".recover"


def _read_done(path):
    try:
        with open(path, encoding="utf-8") as source:
            marker = json.load(source)
    except (OSError, ValueError, TypeError):
        return None
    if not isinstance(marker, dict):
        return None
    db_name = marker.get("database")
    assets_name = marker.get("assets")
    db_match = _FINAL_DB_RE.fullmatch(db_name or "")
    assets_match = _FINAL_ASSET_RE.fullmatch(assets_name or "")
    if not db_match or not assets_match or db_match.group(1) != assets_match.group(1):
        return None
    db_path = os.path.join(BACKUP_DIR, db_name)
    assets_path = os.path.join(BACKUP_DIR, assets_name)
    if not os.path.isfile(db_path) or not os.path.isdir(assets_path):
        return None
    return marker


def completed_backup_pairs():
    """返回可恢复备份；只有有效 done marker 明确引用的配对才有效。"""
    pairs = []
    try:
        names = os.listdir(BACKUP_DIR)
    except OSError:
        return pairs
    for name in names:
        if not _SLOT_STATE_RE.fullmatch(name) or not name.endswith(".done"):
            continue
        marker = _read_done(os.path.join(BACKUP_DIR, name))
        if marker:
            pairs.append((
                os.path.join(BACKUP_DIR, marker["database"]),
                os.path.join(BACKUP_DIR, marker["assets"]),
                marker,
            ))
    return pairs


def _claim_slot(slot, now=None):
    """原子 claim；半小时无进展的 claim 可由一个恢复者回收。"""
    claim_path, done_path, recover_path = _slot_paths(slot)
    if _read_done(done_path):
        return None
    try:
        os.mkdir(claim_path)
        if _read_done(done_path):
            os.rmdir(claim_path)
            return None
        return claim_path
    except FileExistsError:
        pass

    current_time = time.time() if now is None else now
    try:
        if current_time - os.path.getmtime(claim_path) < CLAIM_STALE_SECONDS:
            return None
    except FileNotFoundError:
        return _claim_slot(slot, now=current_time)

    try:
        os.mkdir(recover_path)
    except FileExistsError:
        return None
    try:
        if _read_done(done_path):
            return None
        try:
            if current_time - os.path.getmtime(claim_path) < CLAIM_STALE_SECONDS:
                return None
            os.rmdir(claim_path)
        except FileNotFoundError:
            pass
        os.mkdir(claim_path)
        return claim_path
    finally:
        try:
            os.rmdir(recover_path)
        except (FileNotFoundError, OSError):
            pass


def _claim_heartbeat(claim_path, stop_event):
    """活跃备份续租，只有进程消失后 claim 才会变 stale。"""
    interval = max(1, CLAIM_STALE_SECONDS // 3)
    while not stop_event.wait(interval):
        try:
            os.utime(claim_path, None)
        except BaseException as exc:
            print(f"[backup] claim 续租失败: {exc}")


def _release_claim(claim_path):
    try:
        os.rmdir(claim_path)
    except (FileNotFoundError, OSError):
        pass


def _manifest_for_pair(db_path, assets_path):
    with open(os.path.join(assets_path, "manifest.json"), encoding="utf-8") as source:
        marker = json.load(source)
    marker["database"] = os.path.basename(db_path)
    marker["assets"] = os.path.basename(assets_path)
    return marker


def _mark_slot_done(slot, db_path, assets_path):
    _, done_path, _ = _slot_paths(slot)
    temp_path = done_path + ".tmp"
    _remove_path(temp_path)
    _write_json(temp_path, _manifest_for_pair(db_path, assets_path))
    os.replace(temp_path, done_path)


def _cleanup_backups():
    """删除过期备份、超时临时文件和所有未被 done 引用的发布半成品。"""
    now = time.time()
    cutoff = now - BACKUP_KEEP_DAYS * 86400
    try:
        names = os.listdir(BACKUP_DIR)
    except OSError:
        return
    referenced = set()
    for name in names:
        state = _SLOT_STATE_RE.fullmatch(name)
        if not state or state.group(2) != "done":
            continue
        try:
            slot_time = datetime.strptime(state.group(1), "%Y%m%d_%H").timestamp()
        except ValueError:
            continue
        marker = _read_done(os.path.join(BACKUP_DIR, name))
        if marker and slot_time >= cutoff:
            referenced.update((marker["database"], marker["assets"]))
    for name in names:
        path = os.path.join(BACKUP_DIR, name)
        state = _SLOT_STATE_RE.fullmatch(name)
        if _TEMP_RE.fullmatch(name):
            try:
                if now - os.path.getmtime(path) >= TEMP_STALE_SECONDS:
                    _remove_path(path)
            except OSError:
                pass
            continue
        if (_FINAL_DB_RE.fullmatch(name) or _FINAL_ASSET_RE.fullmatch(name)) and name not in referenced:
            try:
                if now - os.path.getmtime(path) >= TEMP_STALE_SECONDS:
                    _remove_path(path)
            except OSError:
                pass
            continue
        if not state:
            continue
        try:
            slot_time = datetime.strptime(state.group(1), "%Y%m%d_%H").timestamp()
        except ValueError:
            continue
        if slot_time >= cutoff:
            continue
        if state.group(2) in {"claim", "recover"}:
            try:
                if now - os.path.getmtime(path) < CLAIM_STALE_SECONDS:
                    continue
            except OSError:
                continue
        _remove_path(path)


def _cleanup_old():
    _cleanup_backups()


def _run_backup_slot(slot_time, done_slots=None):
    """执行一个已到时 slot；claim、执行和释放都处于异常边界内。"""
    slot = slot_time.strftime("%Y%m%d_%H")
    claim_path = None
    heartbeat_stop = None
    heartbeat_thread = None
    backup_pair = None
    succeeded = False
    try:
        os.makedirs(BACKUP_DIR, exist_ok=True)
        claim_path = _claim_slot(slot)
        if claim_path is None:
            return False
        import threading
        heartbeat_stop = threading.Event()
        heartbeat_thread = threading.Thread(
            target=_claim_heartbeat,
            args=(claim_path, heartbeat_stop),
            daemon=True,
            name=f"backup-claim-{slot}",
        )
        heartbeat_thread.start()
        backup_pair = _backup_once()
        _mark_slot_done(slot, *backup_pair)
        succeeded = True
        if done_slots is not None:
            done_slots.add(slot)
        _cleanup_backups()
        print(f"[backup] 已备份到 {BACKUP_DIR}")
        return True
    except BaseException as exc:
        if backup_pair is not None and not succeeded:
            _remove_backup_pair(*backup_pair)
        if done_slots is not None:
            done_slots.discard(slot)
        print(f"[backup] 备份失败: {exc}")
        return False
    finally:
        if heartbeat_stop is not None:
            heartbeat_stop.set()
        if heartbeat_thread is not None:
            heartbeat_thread.join(timeout=1)
        if claim_path is not None:
            try:
                _release_claim(claim_path)
            except BaseException as exc:
                print(f"[backup] 释放 claim 失败: {exc}")


def _run_due_slots(now):
    """扫描今天所有已到时间的配置 slot，而不只看当前小时。"""
    results = []
    for hour in sorted(set(BACKUP_HOURS)):
        if 0 <= hour <= now.hour:
            slot_time = now.replace(hour=hour, minute=0, second=0, microsecond=0)
            try:
                results.append(_run_backup_slot(slot_time))
            except BaseException as exc:
                print(f"[backup] slot 调度失败: {exc}")
    return results


def _backup_loop():
    try:
        os.makedirs(BACKUP_DIR, exist_ok=True)
        _cleanup_backups()
    except BaseException as exc:
        print(f"[backup] 启动清理失败: {exc}")
    while True:
        try:
            _run_due_slots(datetime.now())
        except BaseException as exc:
            print(f"[backup] 调度失败: {exc}")
        try:
            time.sleep(60)
        except BaseException as exc:
            print(f"[backup] 调度等待失败: {exc}")


def start_backup_thread():
    import threading
    threading.Thread(target=_backup_loop, daemon=True, name="backup-scheduler").start()
