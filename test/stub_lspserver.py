#!/usr/bin/env python3
"""Stub language server used to test stopping a language server and replies
that take a while.

Usage: stub_lspserver.py {logfile} [--ignore-exit] [--hold] [--completion]

Each received message is appended to {logfile} as a line of JSON.  A
"shutdown" request with a "params" member is rejected, like strict servers
do.  With --ignore-exit the server exits only when stdin is closed.

With --hold the requests for a location get no reply until the client asks for
it with a "stub/reply" notification.  Its "request" is the index of the request
to answer, counting from zero, and "reply" has the "result" or the "error".
Add --completion to have the server support completion, and hold back those
replies as well.
"""
import json
import sys


def read_message():
    length = 0
    while True:
        line = sys.stdin.buffer.readline()
        if not line:
            return None
        line = line.strip()
        if not line:
            break
        name, _, value = line.partition(b':')
        if name.lower() == b'content-length':
            length = int(value)
    return json.loads(sys.stdin.buffer.read(length))


def send_message(msg):
    msg['jsonrpc'] = '2.0'
    body = json.dumps(msg).encode()
    sys.stdout.buffer.write(b'Content-Length: %d\r\n\r\n' % len(body) + body)
    sys.stdout.buffer.flush()


LOCATION_REQUESTS = [
    'textDocument/definition',
    'textDocument/declaration',
    'textDocument/typeDefinition',
    'textDocument/implementation',
    'textDocument/references',
    'stub/locations',
]

HOLD_CAPABILITIES = {
    'positionEncoding': 'utf-32',
    'textDocumentSync': 1,
    'definitionProvider': True,
    'declarationProvider': True,
    'typeDefinitionProvider': True,
    'implementationProvider': True,
    'referencesProvider': True,
}


COMPLETION_CAPABILITIES = {'completionProvider': {'triggerCharacters': ['.']}}


def main():
    logfile = sys.argv[1]
    ignore_exit = '--ignore-exit' in sys.argv
    hold = '--hold' in sys.argv
    held = []
    held_methods = list(LOCATION_REQUESTS)
    capabilities = dict(HOLD_CAPABILITIES) if hold else {}
    if '--completion' in sys.argv:
        held_methods.append('textDocument/completion')
        capabilities.update(COMPLETION_CAPABILITIES)
    shutdown_ok = False
    while True:
        msg = read_message()
        if msg is None:
            break
        with open(logfile, 'a') as log:
            log.write(json.dumps(msg) + '\n')
        method = msg.get('method')
        if method == 'initialize':
            send_message({'id': msg['id'], 'result': {
                'capabilities': capabilities}})
        elif method == 'shutdown':
            if 'params' in msg:
                send_message({'id': msg['id'], 'error': {
                    'code': -32602, 'message': 'Unexpected params'}})
            else:
                shutdown_ok = True
                send_message({'id': msg['id'], 'result': None})
        elif method == 'exit' and not ignore_exit:
            break
        elif method == 'stub/reply':
            request = held[msg['params']['request']]
            send_message({'id': request['id'], **msg['params']['reply']})
        elif hold and 'id' in msg and method in held_methods:
            held.append(msg)
        elif 'id' in msg and method:
            send_message({'id': msg['id'], 'error': {
                'code': -32601, 'message': 'Method not found'}})
    sys.exit(0 if shutdown_ok else 1)


main()
