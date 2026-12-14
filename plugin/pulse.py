import json
import os
import re
import sqlite3
import subprocess
import sys
import time
from contextlib import closing
from datetime import datetime, timedelta
from pathlib import Path


HOME = Path.home()
ROOT = Path(os.environ.get('CODEX_HOME', HOME / '.codex')).resolve()
LOGS = HOME / 'Library/Logs/com.openai.codex'
APP = HOME / 'Applications/Codex Pulse.app'
ROUTE = re.compile(rb'ownerRoutePath=/local/([a-f0-9-]{36})(?:\s|$)|thread_stream_view_activity_changed active=true conversationId=([a-f0-9-]{36})(?:\s|$)')
CALLS = {'function_call', 'custom_tool_call', 'web_search_call', 'local_shell_call', 'computer_call', 'image_generation_call', 'tool_search_call'}


class Tail:
    def __init__(self):
        self.offset = 0
        self.inode = None

    def read(self, path, consume):
        stat = path.stat()
        reset = self.inode != stat.st_ino or stat.st_size < self.offset
        if reset:
            self.offset = 0
            self.inode = stat.st_ino
        if self.offset == stat.st_size:
            return reset
        with path.open('rb') as stream:
            stream.seek(self.offset)
            for line in stream:
                if not line.endswith(b'\n'):
                    break
                consume(line)
                self.offset += len(line)
        return reset


class Metrics:
    def __init__(self):
        self.turns = set()
        self.calls = set()
        self.running = False
        self.total = self.cache = self.context = self.speed = None
        self.inputs = self.cached = self.used = self.capacity = None
        self.sample = self.window = self.output = None

    def consume(self, line):
        if not any(key in line for key in (b'task_started', b'task_complete', b'turn_aborted', b'token_count', b'_call"')):
            return
        try:
            event = json.loads(line)
            payload = event.get('payload') or {}
            kind = payload.get('type')
            if event.get('type') == 'response_item' and kind in CALLS:
                self.calls.add(payload.get('call_id') or payload.get('id') or len(self.calls))
                return
            if event.get('type') != 'event_msg':
                return
            if kind in ('task_complete', 'turn_aborted'):
                self.running = False
            elif kind == 'task_started':
                self.turns.add(payload.get('turn_id') or event['timestamp'])
                self.running = True
                self.window = payload.get('model_context_window') or self.window
                self.speed = None
                self.sample = (self.seconds(event), self.output or 0)
            elif kind == 'token_count' and payload.get('info'):
                info = payload['info']
                total = info.get('total_token_usage') or {}
                last = info.get('last_token_usage') or {}
                self.window = info.get('model_context_window') or self.window
                self.total = total.get('total_tokens', self.total)
                if total.get('input_tokens') and total.get('cached_input_tokens') is not None:
                    self.inputs = total['input_tokens']
                    self.cached = total['cached_input_tokens']
                    self.cache = round(100 * self.cached / self.inputs, 1)
                if self.window and last.get('total_tokens') is not None:
                    self.used = last['total_tokens']
                    self.capacity = self.window
                    self.context = round(100 * self.used / self.capacity, 1)
                output = total.get('output_tokens')
                if output is not None and output != self.output:
                    stamp = self.seconds(event)
                    if self.sample:
                        elapsed = stamp - self.sample[0]
                        delta = output - self.sample[1]
                        self.speed = round(delta / elapsed, 1) if elapsed > 0 and delta > 0 else None
                    self.sample = (stamp, output)
                    self.output = output
        except (ValueError, KeyError, TypeError, AttributeError):
            return

    @staticmethod
    def seconds(event):
        return datetime.fromisoformat(event['timestamp'].replace('Z', '+00:00')).timestamp()

    def result(self):
        return dict(turns=len(self.turns), steps=len(self.calls), running=self.running,
                    tokens=self.total, cache_percent=self.cache, context_percent=self.context,
                    input_tokens=self.inputs, cached_input_tokens=self.cached,
                    context_used=self.used, context_capacity=self.capacity,
                    output_per_second=self.speed)


class Monitor:
    def __init__(self):
        self.logs = {}
        self.latest = ('', None)
        self.path = None
        self.tail = Tail()
        self.metrics = Metrics()

    def route(self, line):
        match = ROUTE.search(line)
        if match:
            stamp = line[:24].decode('ascii', 'ignore')
            if stamp >= self.latest[0]:
                self.latest = stamp, (match[1] or match[2]).decode()

    def choose(self, thread):
        if not thread:
            now = datetime.now()
            for day in (now, now - timedelta(days=1)):
                for path in (LOGS / day.strftime('%Y/%m/%d')).glob('*.log'):
                    try:
                        self.logs.setdefault(path, Tail()).read(path, self.route)
                    except OSError:
                        continue
            thread = self.latest[1]
        with closing(sqlite3.connect((ROOT / 'state_5.sqlite').as_uri() + '?mode=ro', uri=True, timeout=0.3)) as db:
            if thread:
                row = db.execute('SELECT rollout_path FROM threads WHERE id=? AND archived=0', (thread,)).fetchone()
            else:
                row = db.execute("SELECT rollout_path FROM threads WHERE archived=0 AND originator='Codex Desktop' ORDER BY updated_at DESC LIMIT 1").fetchone()
        if not row:
            raise FileNotFoundError()
        path = Path(row[0]).resolve()
        if ROOT / 'sessions' not in path.parents or path.suffix != '.jsonl':
            raise ValueError()
        return path, bool(thread)

    def snapshot(self, thread=None):
        try:
            path, selected = self.choose(thread)
            stat = path.stat()
            if path != self.path or stat.st_ino != self.tail.inode or stat.st_size < self.tail.offset:
                self.path, self.tail, self.metrics = path, Tail(), Metrics()
            self.tail.read(path, self.metrics.consume)
            return dict(self.metrics.result(), source='selected' if selected else 'latest')
        except (OSError, sqlite3.Error, ValueError, TypeError):
            return {'error': '等待本地会话数据'}


TOOLS = [
    {'name': 'show_execution_bar', 'description': '在用户要求显示执行状态条时打开本机 Codex Pulse 浮条。', 'inputSchema': {'type': 'object', 'properties': {}, 'additionalProperties': False}},
    {'name': 'execution_metrics', 'description': '读取当前显示的 Codex 会话执行统计；速度含工具等待，context_percent 为已用比例。', 'inputSchema': {'type': 'object', 'properties': {}, 'additionalProperties': False}, 'annotations': {'readOnlyHint': True}}
]


def serve():
    monitor = Monitor()
    for line in sys.stdin:
        try:
            request = json.loads(line)
            if 'id' not in request:
                continue
            response = {'jsonrpc': '2.0', 'id': request['id']}
            method = request.get('method')
            if method == 'initialize':
                response['result'] = {'protocolVersion': '2025-06-18', 'capabilities': {'tools': {}}, 'serverInfo': {'name': 'codex-pulse', 'version': '0.1.0'}}
            elif method == 'ping':
                response['result'] = {}
            elif method == 'tools/list':
                response['result'] = {'tools': TOOLS}
            elif method == 'tools/call' and request['params']['name'] in {tool['name'] for tool in TOOLS}:
                if request['params']['name'] == 'show_execution_bar':
                    status = subprocess.run(['/usr/bin/open', '-g', str(APP)], capture_output=True).returncode
                    data = {'error': '无法启动 Codex Pulse'} if status else {'launched': True}
                else:
                    data = monitor.snapshot()
                response['result'] = {'content': [{'type': 'text', 'text': json.dumps(data, ensure_ascii=False)}], 'isError': 'error' in data}
            else:
                response['error'] = {'code': -32601, 'message': 'Unknown method or tool'}
        except (ValueError, TypeError, KeyError, OSError):
            response = {'jsonrpc': '2.0', 'id': None, 'error': {'code': -32600, 'message': 'Invalid request'}}
        print(json.dumps(response), flush=True)


if __name__ == '__main__':
    if sys.argv[1:] == ['mcp']:
        serve()
    elif sys.argv[1:] == ['watch']:
        monitor = Monitor()
        while os.getppid() != 1:
            print(json.dumps(monitor.snapshot()), flush=True)
            time.sleep(1.5)
    else:
        print(json.dumps(Monitor().snapshot(os.environ.get('CODEX_THREAD_ID'))))
