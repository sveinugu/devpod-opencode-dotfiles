#!/usr/bin/env python3
"""Coordinate a pod login and its cleanup across separate exec sessions."""

import fcntl
import os
import shutil
import signal
import subprocess
import sys
import time


def directory(path):
    fd = os.open(path, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW)
    info = os.fstat(fd)
    if info.st_uid != os.geteuid():
        os.close(fd)
        raise RuntimeError('login directory is not owned by this user')
    return fd


def exists(fd, name):
    try:
        os.stat(name, dir_fd=fd, follow_symlinks=False)
        return True
    except FileNotFoundError:
        return False


def mark(fd, name):
    marker = os.open(name, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW, 0o600, dir_fd=fd)
    os.close(marker)


def same_directory(path, fd):
    current = os.stat(path, follow_symlinks=False)
    original = os.fstat(fd)
    return (current.st_dev, current.st_ino) == (original.st_dev, original.st_ino)


def lock_file(fd):
    return os.open('session.lock', os.O_RDWR | os.O_CREAT | os.O_NOFOLLOW, 0o600, dir_fd=fd)


def group_exists(pid):
    try:
        os.killpg(pid, 0)
        return True
    except ProcessLookupError:
        return False


def signal_group(pid, signum):
    try:
        os.killpg(pid, signum)
    except ProcessLookupError:
        pass


def relay(path, script, provider):
    return subprocess.call(
        [sys.executable, __file__, 'login', path, script, provider],
        start_new_session=True,
    )


def login(path, script, provider):
    dir_fd = directory(path)
    lock = lock_file(dir_fd)
    fcntl.flock(lock, fcntl.LOCK_EX)
    if not same_directory(path, dir_fd) or exists(dir_fd, 'cancel'):
        return 1
    mark(dir_fd, 'started')

    interrupted = False

    def interrupt(_signum, _frame):
        nonlocal interrupted
        interrupted = True

    for sig in (signal.SIGINT, signal.SIGTERM, signal.SIGHUP):
        signal.signal(sig, interrupt)

    process = None
    try:
        process = subprocess.Popen([script, '_run', provider, path], start_new_session=True)
        cancelled = False
        deadline = None
        while process.poll() is None:
            if not cancelled and (interrupted or exists(dir_fd, 'cancel')):
                cancelled = True
                signal_group(process.pid, signal.SIGTERM)
                deadline = time.monotonic() + 2
            elif deadline is not None and provider != 'copilot' and time.monotonic() >= deadline:
                signal_group(process.pid, signal.SIGKILL)
                deadline = None
            time.sleep(0.05)
        status = process.wait()

        # Copilot creates a separate PTY session. Its wrapper must exit normally
        # after reaping that child; a signal-killed wrapper cannot prove that.
        if provider == 'copilot' and status < 0:
            return 1
        if group_exists(process.pid):
            signal_group(process.pid, signal.SIGTERM)
            deadline = time.monotonic() + 2
            while group_exists(process.pid):
                if deadline is not None and time.monotonic() >= deadline:
                    signal_group(process.pid, signal.SIGKILL)
                    deadline = None
                time.sleep(0.05)
        mark(dir_fd, 'finished')
        return status if status >= 0 else 128 - status
    finally:
        os.close(lock)
        os.close(dir_fd)


def cleanup(path):
    dir_fd = directory(path)
    try:
        try:
            mark(dir_fd, 'cancel')
        except FileExistsError:
            pass
        lock = lock_file(dir_fd)
        try:
            deadline = time.monotonic() + 10
            while True:
                try:
                    fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
                    break
                except BlockingIOError:
                    if time.monotonic() >= deadline:
                        raise RuntimeError('login did not stop; directory was retained')
                    time.sleep(0.05)
            if exists(dir_fd, 'started') and not exists(dir_fd, 'finished'):
                raise RuntimeError('login termination is unconfirmed; directory was retained')
            if not same_directory(path, dir_fd):
                raise RuntimeError('login directory changed; directory was retained')
            shutil.rmtree(path)
        finally:
            os.close(lock)
    finally:
        os.close(dir_fd)


def main():
    try:
        if len(sys.argv) == 5 and sys.argv[1] == 'relay':
            return relay(*sys.argv[2:])
        if len(sys.argv) == 5 and sys.argv[1] == 'login':
            return login(*sys.argv[2:])
        if len(sys.argv) == 3 and sys.argv[1] == 'cleanup':
            cleanup(sys.argv[2])
            return 0
        raise RuntimeError('invalid supervisor arguments')
    except (OSError, RuntimeError) as error:
        print(f'refused: {error}', file=sys.stderr)
        return 1


if __name__ == '__main__':
    sys.exit(main())
