"""Run against a generated fixture; enforces read-only default."""
import json
import pathlib
import subprocess
import sys

server = pathlib.Path(__file__).resolve().parents[1] / 'bin/gx-mcp'
messages = [
    ('initialize', {'protocolVersion':'2025-06-18','capabilities':{},'clientInfo':{'name':'smoke','version':'1'}}),
    ('notifications/initialized', {}), ('tools/list', {}),
    ('tools/call', {'name':'gx_modules','arguments':{}}),
]
proc = subprocess.Popen([server,sys.argv[1]],stdin=subprocess.PIPE,stdout=subprocess.PIPE,text=True)
try:
    for index,(method,params) in enumerate(messages):
        data={'jsonrpc':'2.0','method':method,'params':params}
        if index!=1: data['id']=index
        print(json.dumps(data), file=proc.stdin, flush=True)
        if index==1: continue
        reply=json.loads(proc.stdout.readline())
        assert reply['id']==index and 'result' in reply, reply
        result=reply['result']
        if index==2: assert {t['name'] for t in result['tools']}=={'gx_modules','gx_routes','gx_doctor','gx_migration_plan','gx_conversion_plan'},reply
        if index==3: assert not result.get('isError') and isinstance(json.loads(result['content'][0]['text']),list),reply
    print('MCP initialize, list tools and modules OK')
finally:
    proc.stdin.close()
    proc.wait(timeout=10)
