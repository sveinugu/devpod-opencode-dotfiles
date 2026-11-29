#!/usr/bin/env python3
"""Run the pod login, clean up, and report its result over stdout."""

import os
import signal
import subprocess
import sys


class Interrupted(Exception):
    def __init__(self, signum):
        self.signum = signum


def main():
    kubectl, namespace, deployment, container, remote, provider, label, status_marker = sys.argv[1:]
    prefix = [kubectl, 'exec', '-n', namespace, f'deploy/{deployment}', '-c', container]
    watched = (signal.SIGINT, signal.SIGTERM, signal.SIGHUP)
    active = None
    login_dir = ''
    result = b''
    status = 1

    def interrupt(signum, _frame):
        for sig in watched:
            signal.signal(sig, signal.SIG_IGN)
        if active is not None and active.returncode is None:
            try:
                os.kill(active.pid, signal.SIGTERM)
            except ProcessLookupError:
                pass
        raise Interrupted(signum)

    def stop_active():
        nonlocal active
        if active is None:
            return
        try:
            active.wait(timeout=5)
        except subprocess.TimeoutExpired:
            active.kill()
            active.wait()
        active = None

    def run(args, *, capture=False, interactive=False, quiet=False):
        nonlocal active
        mask = signal.pthread_sigmask(signal.SIG_BLOCK, watched)
        try:
            active = subprocess.Popen(
                prefix + args,
                stdin=None if interactive else subprocess.DEVNULL,
                stdout=subprocess.PIPE if capture else (sys.stderr if interactive else subprocess.DEVNULL),
                stderr=subprocess.DEVNULL if quiet else None,
                preexec_fn=lambda: signal.pthread_sigmask(signal.SIG_SETMASK, mask),
            )
        finally:
            signal.pthread_sigmask(signal.SIG_SETMASK, mask)
        finished = False
        try:
            output, _ = active.communicate()
            finished = True
            return active.returncode, output
        finally:
            if finished:
                active = None

    for sig in watched:
        signal.signal(sig, interrupt)
    print(os.getpid(), flush=True)
    try:
        code, output = run(['--', remote, 'prepare'], capture=True)
        if code != 0:
            raise RuntimeError('could not prepare the pod login')
        login_dir = output.rstrip(b'\n').decode('utf-8')
        tty_flags = ['-i', '-t'] if os.isatty(0) and os.isatty(2) else ['-i']
        code, _ = run(tty_flags + ['--', remote, 'login', provider, login_dir], interactive=True)
        if code != 0:
            raise RuntimeError('the OpenCode login did not finish')
        code, result = run(['--', remote, 'extract', provider, login_dir], capture=True)
        if code != 0:
            raise RuntimeError(f'no usable {label} login')
        status = 0
    except Interrupted as error:
        status = 128 + error.signum
    except (OSError, UnicodeError, RuntimeError) as error:
        print(f'refused: {error}; the Secret is unchanged', file=sys.stderr)
    finally:
        for sig in watched:
            signal.signal(sig, signal.SIG_IGN)
        stop_active()
        if login_dir:
            try:
                code, _ = run(['--', remote, 'cleanup', login_dir], quiet=True)
                if code != 0:
                    print(f'warning: could not remove {login_dir} in the pod safely; confirm the login has stopped before removing it by hand', file=sys.stderr)
            except OSError:
                print(f'warning: could not remove {login_dir} in the pod safely; confirm the login has stopped before removing it by hand', file=sys.stderr)
        if status == 0:
            sys.stdout.buffer.write(result)
        sys.stdout.buffer.write(f'\n{status_marker}{status}\n'.encode())
        sys.stdout.buffer.flush()
    return status


if __name__ == '__main__':
    sys.exit(main())
