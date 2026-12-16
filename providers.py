"""Read the two signed-in CLIs' usage displays. Emit only named quotas and counts."""
import concurrent.futures
import datetime as dt
import fcntl
import json
import os
from pathlib import Path
import pty
import re
import select
import struct
import subprocess
import termios
import time
from zoneinfo import ZoneInfo

import pyte

HOME = Path.home()
ENV = dict(HOME=str(HOME), USER=HOME.name, PATH='/usr/local/bin:/usr/bin:/bin:/opt/homebrew/bin',
           LANG='en_US.UTF-8', TERM='xterm-256color', DISABLE_AUTOUPDATER='1',
           DISABLE_TELEMETRY='1', DISABLE_ERROR_REPORTING='1')


def usage_screen():
    """Only issue the local /usage command at a ready interactive prompt."""
    master, slave = pty.openpty()
    fcntl.ioctl(slave, termios.TIOCSWINSZ, struct.pack("HHHH", 55, 140, 0, 0))
    proc = None
    try:
        proc = subprocess.Popen(
            [HOME/'.local/bin/claude', '--strict-mcp-config', '--settings',
             '{"disableAllHooks":true}', '--no-chrome'],
            cwd=HOME/'Projects', stdin=slave, stdout=slave, stderr=slave,
            env=ENV, start_new_session=True)
        os.close(slave)
        slave = None
        deadline = time.monotonic()+16
        view = pyte.Screen(140, 55)
        stream = pyte.ByteStream(view)
        sent = retried = False
        screen = ''
        while time.monotonic() < deadline and proc.poll() is None:
            if not select.select([master], [], [], 0.3)[0]:
                continue
            chunk = os.read(master, 65536)
            if not chunk:
                break
            stream.feed(chunk)
            screen = "\n".join(line.strip() for line in view.display)
            if re.search(r'trust this folder|trust the files|security guide|login method|sign in to', screen, re.I):
                return ''
            if not sent and ('❯' in screen or 'for shortcuts' in screen):
                time.sleep(.3)
                os.write(master, b'/usage')
                time.sleep(.2)
                os.write(master, b'\r')
                sent = True
            if sent and 'retry' in screen and 'load usage data' in screen and not retried:
                time.sleep(1)
                os.write(master, b'r')
                retried = True
            if 'Current week' in screen and 'Resets' in screen:
                deadline = min(deadline, time.monotonic()+.7)
        return screen if sent else ''
    finally:
        if proc and proc.poll() is None:
            proc.terminate()
            try:
                proc.wait(timeout=2)
            except subprocess.TimeoutExpired:
                proc.kill()
                proc.wait()
        if slave is not None:
            os.close(slave)
        os.close(master)


def reset_time(raw, now, minutes):
    # Claude prints a wall clock in the indicated zone. Reject ambiguous or old dates.
    m = re.fullmatch(r'(?:(\w{3}) (\d{1,2}) (?:at )?)?(\d{1,2})(?::(\d{2}))?\s*([ap]m)\s*\(([A-Za-z0-9_+/-]+)\)', raw, re.I)
    if not m:
        return None
    mon, day, hour, minute, ampm, zone = m.groups()
    tz = ZoneInfo(zone)
    local = dt.datetime.fromtimestamp(now, tz)
    hour = int(hour)%12 + (12 if ampm.lower() == "pm" else 0)
    if mon:
        month = dt.datetime.strptime(mon, '%b').month
        target = dt.date(local.year + int(local.month == 12 and month == 1), month, int(day))
    else:
        target = local.date()
    result = dt.datetime.combine(target, dt.time(hour, int(minute or 0)), tz)
    if not mon and result <= local:
        result += dt.timedelta(days=1)
    reset = int(result.timestamp())
    if now < reset <= now+minutes*60+120:
        return reset


def parse_claude(screen, now):
    buckets = {}
    segments = re.split(r'(?m)^Current (session|day|week(?: \([^\n]+\))?)\s*$', screen)
    for title, block in zip(segments[1::2], segments[2::2]):
        minutes = 300 if title == 'session' else 1440 if title == 'day' else 10080
        name = 'claude'
        if title.startswith('week (') and title != 'week (all models)':
            model = title[6:-1].lower().replace(' only','')
            if model not in ('fable', 'sonnet', 'opus'):
                continue
            name = model
        used = re.search(r'(\d{1,3}(?:\.\d+)?)%\s*used', block, re.I)
        clock = re.search(r'(?m)^Resets\s+([^\n·]+)', block)
        if not used or not clock:
            continue
        try:
            reset = reset_time(clock[1].strip(), now, minutes)
        except (ValueError, KeyError):
            continue
        if reset and float(used[1]) <= 100:
            buckets.setdefault(name, []).append(dict(minutes=minutes, left=100-float(used[1]), reset=reset))
    return {k: dict(observed=now, windows=w) for k,w in buckets.items()}


def parse_agy(raw, now):
    groups = raw['command']['data']['groups']
    result = {}
    for g in groups:
        name = {'gemini models':'gemini', 'claude and gpt models':'partner'}.get(g['name'].lower())
        if not name:
            continue
        windows = []
        for b in g['buckets']:
            if b.get('disabled') or not b.get('reset_time'):
                continue
            mins = {'5h':300, 'daily':1440, '24h':1440, 'weekly':10080}.get(b.get('window'))
            fraction = b.get('remaining_fraction')
            if not mins or type(fraction) not in (float,int) or not 0 <= fraction <= 1:
                continue
            try:
                reset = int(dt.datetime.fromisoformat(b['reset_time'].replace('Z','+00:00')).timestamp())
            except ValueError:
                continue
            if reset > now:
                windows.append(dict(minutes=mins, left=round(fraction*100, 4), reset=reset))
        if windows:
            result[name] = dict(observed=now, windows=sorted(windows, key=lambda w:w['minutes']))
    return result


def agy():
    raw = subprocess.check_output([HOME/'.local/bin/agy','usage','--json'], cwd=HOME,
                                  env=ENV, stderr=subprocess.DEVNULL, timeout=22)
    return parse_agy(json.loads(raw), int(time.time()))


def claude():
    screen = usage_screen()
    return parse_claude(screen, int(time.time()))


def claude_tokens():
    # Multiple content blocks can describe the same response. Count its final usage once.
    root = HOME/'.claude/projects'
    day = dt.date.today()
    midnight = dt.datetime.combine(day,dt.time.min).timestamp()
    if not root.is_dir():
        return None
    charges = {}
    for file in root.rglob('*.jsonl'):
        if file.stat().st_mtime < midnight:
            continue
        with file.open('rb') as lines:
            for line in lines:
                if b'"assistant"' not in line or b'"input_tokens"' not in line:
                    continue
                try:
                    row = json.loads(line)
                    if row.get('type') != 'assistant':
                        continue
                    message = row['message']
                    if message.get('model') == '<synthetic>':
                        continue
                    when = dt.datetime.fromisoformat(row['timestamp'].replace('Z','+00:00'))
                    if when.astimezone().date() != day:
                        continue
                    usage = message['usage']
                    total = sum(usage.get(field,0) or 0 for field in
                                ('input_tokens','output_tokens','cache_creation_input_tokens'))
                    key = (row.get('requestId'), message['id'])
                    cached = usage.get('cache_read_input_tokens')
                    if type(cached) is not int or cached < 0:
                        cached = None
                    total += cached or 0
                    # Keep both counts from the same response, never sum duplicate blocks.
                    previous = charges.get(key)
                    if previous is None or total > previous[0] or (total == previous[0] and cached is not None):
                        charges[key] = (total, cached)
                except (KeyError, ValueError, TypeError):
                    continue
    result = {'claudeTokens': sum(total for total, _ in charges.values())}
    if all(cached is not None for _, cached in charges.values()):
        result['claudeCachedTokens'] = sum(cached for _, cached in charges.values())
    return result


def collect():
    result = {}
    with concurrent.futures.ThreadPoolExecutor(max_workers=3) as pool:
        jobs = [pool.submit(task) for task in (claude, agy, claude_tokens)]
        for job in jobs:
            try:
                data = job.result()
                if isinstance(data, dict):
                    result.update(data)
            except Exception:
                # A missing login or an unavailable CLI must not suppress other providers.
                continue
    return result


if __name__ == '__main__':
    print(json.dumps(collect()))
