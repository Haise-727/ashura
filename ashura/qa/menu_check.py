#!/usr/bin/env python3
"""Every menu entry must point at something that exists. Needs a running shell
for the IPC list; set QS_IPC_SHOW to a command that prints `qs ipc show` for
another one (a nested session, say)."""
import json,re,os,subprocess,glob,sys
repo=os.path.realpath(os.path.join(os.path.dirname(__file__),'../..'))
base=repo+'/dots/.config/quickshell/ashura/'
m=json.load(open(base+'assets/ashura/menu.json'))
src=''.join(open(f).read() for f in glob.glob(base+'**/*.qml',recursive=True))
globs=set(re.findall(r'GlobalShortcut\s*\{[^}]*?name:\s*"(\w+)"',src,re.S))
ipc=subprocess.run(['sh','-c',os.environ.get('QS_IPC_SHOW','qs -c ashura ipc show')],capture_output=True,text=True).stdout
targets={};t=None
for l in ipc.splitlines():
    if l.startswith('target '): t=l.split()[1]; targets[t]=set()
    elif 'function ' in l: targets[t].add(re.search(r'function (\w+)',l)[1])
fns=set(re.findall(r'case "(\w+)":',open(base+'services/SearchIndex.qml').read()))
binds=''.join(open(f'{repo}/dots/.config/hypr/{d}/keybinds.lua').read() for d in ('hyprland','custom'))
bad=[]
for k,e in m.items():
    b=e.get('bind')
    if b and b not in binds: bad.append((k,'bind',b))
    a=e.get('action')
    if a is None: continue
    kind,_,arg=a.partition(':')
    if kind=='global' and arg not in globs: bad.append((k,a))
    elif kind=='ipc':
        tg,fn=arg.split('.',1); fn=fn.split()[0]
        if fn not in targets.get(tg,()): bad.append((k,a))
    elif kind=='fn' and arg.split()[0] not in fns: bad.append((k,a))
    elif kind=='fn' and arg.startswith('editFile ') and not arg.endswith('monitors.lua') and not os.path.exists(repo+'/dots/'+arg.split()[1]): bad.append((k,a,'no file'))
    elif kind=='script' and not os.path.exists(base+'scripts/'+arg.split()[0]): bad.append((k,a))
    elif kind in('sh','term'):
        w=arg.split()[0]
        if subprocess.run(['sh','-c',f'command -v {w!r}'],capture_output=True).returncode: bad.append((k,a,'no command'))
print(len(m),'entries;',len(globs),'globals;',len(targets),'ipc targets')
for x in bad: print('BAD',x)
sys.exit(1 if bad else 0)
