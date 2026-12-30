# SPDX-FileCopyrightText: Copyright (c) 2026 XGC-Team
# SPDX-License-Identifier: LicenseRef-XGC-NonCommercial-1.0
# These terms apply to this file only. See THIRD_PARTY_NOTICES.md, Settings module terms.
"""Private desktop configuration and one-time migration on Linux."""
from __future__ import annotations

import ctypes
import fcntl
import json
import os
import secrets
import stat
from collections.abc import Iterator
from contextlib import ExitStack, contextmanager, suppress
from pathlib import Path


class SettingsAccessError(RuntimeError):
    """An operator must resolve a conflict or unsafe path before the tray can start."""


def default_config_path() -> Path:
    return Path(os.environ.get("XDG_CONFIG_HOME") or Path.home() / ".config") / "xgc-stt" / "client.json"


def _private_entry(folder: int, name: str) -> os.stat_result | None:
    try:
        info = os.stat(name, dir_fd=folder, follow_symlinks=False)
    except FileNotFoundError:
        return None
    if not (stat.S_ISREG(info.st_mode) and info.st_uid == os.getuid()
            and info.st_nlink == 1 and stat.S_IMODE(info.st_mode) == 0o600):
        raise SettingsAccessError("请检查 client.json 的所有者和权限。仅限当前用户的 0600 普通文件，不能使用链接。")
    return info


def _move_once(source: int, name: str, dest: int, target: str) -> None:
    # Linux renameat2 with RENAME_NOREPLACE. Never fall back to a copy or a replacing rename.
    rename = getattr(ctypes.CDLL(None, use_errno=True), "renameat2", None)
    if rename is None or os.fstat(source).st_dev != os.fstat(dest).st_dev:
        raise SettingsAccessError("无法在同一文件系统内安全移动配置。请先关闭客户端并手动整理配置。")
    if rename(source, os.fsencode(name), dest, os.fsencode(target), 1):
        raise SettingsAccessError("配置移动失败，请检查目标文件是否已存在。请备份并仅保留一份配置后重试。")
    os.fsync(dest)
    if source != dest:
        os.fsync(source)


@contextmanager
def _settings_folder(target: Path, *, migrate: bool, writing: bool = False) -> Iterator[int]:
    """Pin directories by descriptor and hold a nonblocking lease through the entire read or save."""
    if not target.is_absolute() or ".." in target.parts or os.getuid() != os.geteuid():
        raise SettingsAccessError("配置应位于当前用户的绝对目录中。请检查 XDG_CONFIG_HOME。")
    flags = os.O_DIRECTORY | os.O_NOFOLLOW | os.O_CLOEXEC | os.O_RDONLY
    uid = os.getuid()
    with ExitStack() as stack:
        def enter(parent: int, name: str, *, private: bool, create: bool = True) -> int:
            if create:
                with suppress(FileExistsError):
                    os.mkdir(name, 0o700, dir_fd=parent)
            fd = os.open(name, flags, dir_fd=parent)
            stack.callback(os.close, fd)
            info = os.fstat(fd)
            if private:
                if info.st_uid != uid or stat.S_IMODE(info.st_mode) != 0o700:
                    raise SettingsAccessError("请检查配置目录的所有者和权限。仅限当前用户的 0700 普通目录。")
            elif info.st_uid not in (0, uid) or (
                info.st_mode & 0o022 and not (info.st_uid == 0 and info.st_mode & stat.S_ISVTX)
            ):
                raise SettingsAccessError("配置的上级目录不安全。请检查目录所有者和写权限。")
            return fd

        try:
            parent = os.open("/", flags)
            stack.callback(os.close, parent)
            for part in target.parent.parts[1:-1]:
                parent = enter(parent, part, private=False)
            if migrate and os.fstat(parent).st_uid != uid:
                raise SettingsAccessError("配置根目录必须由当前用户持有。请检查 XDG_CONFIG_HOME。")
            directory = enter(parent, target.parent.name, private=True)
            try:
                fcntl.flock(directory, fcntl.LOCK_EX | fcntl.LOCK_NB)
            except BlockingIOError:
                raise SettingsAccessError("另一实例正在处理配置。请关闭其他客户端，稍后重试。") from None
            current = _private_entry(directory, target.name)
            if migrate:
                previous = None
                with suppress(FileNotFoundError):
                    previous = enter(parent, "xgc2-stt", private=True, create=False)
                if previous is not None:
                    legacy = _private_entry(previous, target.name)
                    if legacy is not None:
                        if current is not None:
                            raise SettingsAccessError(
                                "xgc-stt 和 xgc2-stt 均有 client.json。请先关闭客户端，备份两份文件，"
                                "仅在 xgc-stt 中保留要使用的配置后重试。"
                            )
                        if writing:
                            raise SettingsAccessError("检测到旧配置。请关闭客户端并重新启动，先完成配置迁移。")
                        _move_once(previous, target.name, directory, target.name)
                        moved = _private_entry(directory, target.name)
                        if moved is None or not os.path.samestat(legacy, moved):
                            raise SettingsAccessError("配置在移动时发生变化。请检查文件后重试。")
            yield directory
        except OSError:
            raise SettingsAccessError("配置读写失败。请检查目录权限、所有者和可用空间，勿使用链接。") from None


def load_document(path: Path | None = None) -> object:
    target = path or default_config_path()
    with _settings_folder(target, migrate=path is None) as directory:
        info = _private_entry(directory, target.name)
        if info is None:
            return None
        fd = os.open(target.name, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK, dir_fd=directory)
        with os.fdopen(fd, encoding="utf-8") as stream:
            if not os.path.samestat(info, os.fstat(fd)):
                raise SettingsAccessError("读取过程中配置发生变化。请检查文件后重试。")
            try:
                raw = json.load(stream)
            except (UnicodeError, json.JSONDecodeError):
                raise SettingsAccessError("配置格式错误。请先备份并检查 client.json 后重试。") from None
    return raw


def save_document(settings: dict[str, object], path: Path | None = None) -> Path:
    target = path or default_config_path()
    with _settings_folder(target, migrate=path is None, writing=True) as directory:
        prior = _private_entry(directory, target.name)
        name = ".client-" + secrets.token_hex(16)
        fd = os.open(name, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW, 0o600, dir_fd=directory)
        try:
            with os.fdopen(fd, "w", encoding="utf-8") as stream:
                json.dump(settings, stream, ensure_ascii=False, indent=2)
                stream.write("\n")
                os.fchmod(stream.fileno(), 0o600)
                stream.flush()
                os.fsync(stream.fileno())
            if prior is None:
                _move_once(directory, name, directory, target.name)
            else:
                current = _private_entry(directory, target.name)
                if current is None or not os.path.samestat(current, prior):
                    raise SettingsAccessError("保存过程中配置发生变化。请检查文件后重试。")
                os.replace(name, target.name, src_dir_fd=directory, dst_dir_fd=directory)
                os.fsync(directory)
        finally:
            with suppress(FileNotFoundError):
                os.unlink(name, dir_fd=directory)
    return target
