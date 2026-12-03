#!/usr/bin/env python3
"""Retain named native assembly and exact ELF disassembly; no code execution."""
import argparse, hashlib, json, re, subprocess
from pathlib import Path
if not __debug__:raise ValueError('Python assertion checks must remain enabled')
ROOT=Path(__file__).resolve().parent
BASE=ROOT.parent

def read_symbols(binary,objdump):
    symbols={}
    for l in subprocess.check_output([objdump,'--syms',str(binary)],text=True).splitlines():
        match=re.match(r'^([0-9a-f]+)\s+.*\bF\s+\.text\s+([0-9a-f]+)\s+(.*)$',l)
        if match:symbols[match[3]]=(int(match[1],16),int(match[2],16))
    return symbols

def classify(s):
    if s.startswith('mojj::_pairwise_sum::_pairwise_sum') and '::_ListSource,' in s:return 'actual-List'
    if '::eager_reduce[' in s:return 'eager-mean' if 'mean=true' in s else 'eager-sum'
    if s.startswith('candidates::replay_join('):return 'replay-join'
    op=next((x for x in ['LogExpit','Entr','_Absolute','Log1p','Identity'] if x in s),None)
    if op and s.startswith('candidates::leaf['):return op+'-leaf-'+re.search(r'policy=(\d+)',s)[1]
    if op and s.startswith('candidates::tree['):return op+'-tree-'+re.search(r'policy=(\d+)',s)[1]
    if op and s.startswith('candidates::blocked['):return op+'-root-'+re.search(r'policy=(\d+)',s)[1]+('-mean' if 'mean=true' in s else '-sum')
    if op and s.startswith('mojj::_pairwise_sum::_pairwise_sum') and '::_MappedValues,' in s:return op+'-direct'


def analyze(assembly,binary,out,objdump):
    lines=assembly.read_text().splitlines(); out.mkdir(parents=True,exist_ok=True)
    symbols=read_symbols(binary,objdump)
    report=[]
    for i,l in enumerate(lines):
        if not (l.startswith('\t.type\t') and l.endswith(',@function')):continue
        symbol=l.split('\t')[2].rsplit(',@function',1)[0]; name=symbol.strip('"'); kind=classify(name)
        if not kind:continue
        end=next(k for k in range(i+1,len(lines)) if lines[k].startswith('\t.size\t') and symbol in lines[k])
        excerpt='\n'.join(f'{k+1}: {lines[k]}' for k in range(i,end+1))+'\n'
        (out/(kind+'.s.txt')).write_text(excerpt)
        addr,size=symbols[name]
        disasm=subprocess.check_output([objdump,'-d','--no-show-raw-insn',f'--start-address={addr}',f'--stop-address={addr+size}',str(binary)],text=True)
        (out/(kind+'.elf.txt')).write_text(disasm)
        calls=[{'line':k+1,'instruction':lines[k].strip()} for k in range(i,end+1) if re.match(r'\s*(callq?|jmpq?)\s',lines[k]) and '::' in lines[k]]
        adds=[{'line':k+1,'instruction':lines[k].strip()} for k in range(i,end+1) if re.match(r'\s*v?add[sp][sd]\s',lines[k])]
        elf_adds=[l.strip() for l in disasm.splitlines() if re.search(r'\bv?add[sp][sd]\b',l)]
        report.append({'kind':kind,'symbol':name,'start_line':i+1,'end_line':end+1,'elf_address':hex(addr),'elf_size':size,
            'calls_or_tail_jumps':calls,'adds':adds,'elf_adds':elf_adds,
            'list_edges':sum('::_ListSource,' in c['instruction'] for c in calls)})
    # Presence and exact-symbol edges; human review still checks operand values and root path.
    bykind={r['kind']:r for r in report}
    assert len([r for r in report if r['kind']=='actual-List'])==1
    for k in ['eager-sum','eager-mean','replay-join','LogExpit-leaf-0','LogExpit-leaf-3']+[k for k in bykind if '-leaf-' in k]:
        assert bykind[k]['list_edges']==1, k
    assert bykind['actual-List']['list_edges']==2
    result={'assembly':str(assembly),'binary':str(binary),'assembly_sha256':hashlib.sha256(assembly.read_bytes()).hexdigest(),
        'binary_sha256':hashlib.sha256(binary.read_bytes()).hexdigest(),'functions':report,
        'edge_gate':'PASS; operand interpretation and executable/source instruction correspondence require human review'}
    (out/'index.json').write_text(json.dumps(result,indent=2)+'\n')
    return result

def historical(binary,out,mode,objdump):
    selected={'actual-List':'actual-List','_Absolute-direct':'absolute-direct','LogExpit-direct':'log-expit-direct','Entr-direct':'entr-direct'}
    result=[]
    for name,(addr,size) in read_symbols(binary,objdump).items():
        kind=classify(name)
        if kind not in selected:continue
        excerpt=out/f'historical-{mode}.{selected[kind]}.elf.txt'
        excerpt.write_text(subprocess.check_output([objdump,'-d','--no-show-raw-insn',f'--start-address={addr}',f'--stop-address={addr+size}',str(binary)],text=True))
        result.append({'kind':kind,'address':hex(addr),'size':size,'excerpt':str(excerpt),'symbol':name})
    assert {r['kind'] for r in result}==set(selected)
    return {'binary_sha256':hashlib.sha256(binary.read_bytes()).hexdigest(),'functions':result}

if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('directory',type=Path)
    parser.add_argument('out',type=Path)
    parser.add_argument('--stem',default='matrix')
    parser.add_argument('--objdump',default='/usr/bin/objdump')
    parser.add_argument('--historical',action='store_true',help='Also retain selected historical native ELF functions; no .s required')
    args=parser.parse_args()
    for mode in ['default','contract-off']:
        r=analyze(args.directory/f'{args.stem}-{mode}.s',args.directory/f'{args.stem}-{mode}',args.out/mode,args.objdump)
        print(mode,'edge gate PASS',len(r['functions']),'functions; exact ELF disassembly retained')
    if args.historical:
        history={mode:historical(args.directory/f'historical-{mode}',args.out,mode,args.objdump) for mode in ['default','contract-off']}
        (args.out/'historical-native-codegen.json').write_text(json.dumps(history,indent=2)+'\n')
