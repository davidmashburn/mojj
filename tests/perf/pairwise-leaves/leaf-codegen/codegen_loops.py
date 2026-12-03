#!/usr/bin/env python3
"""Assembly loop-shape gate. Exact ELF/source correspondence still needs review."""
import argparse,json,re
from pathlib import Path
if not __debug__:raise ValueError('Python assertion checks must remain enabled')

def inspect(assembly):
    lines=assembly.read_text().splitlines();results=[]
    for i,l in enumerate(lines):
        if not(l.startswith('\t.type\t') and 'throughput::measure[' in l):continue
        symbol=l.split('\t')[2].rsplit(',@function',1)[0]
        end=next(k for k in range(i+1,len(lines)) if lines[k].startswith('\t.size\t') and symbol in lines[k])
        find=lambda text:[k for k in range(i+1,end) if text in lines[k] and re.match(r'\s*callq?\s',lines[k])]
        clocks=find('clock_gettime');barriers=find('bench_barrier');kernels=find('throughput::evaluate[');sinks=find('bench_sink')
        assert len(clocks)==2 and len(barriers)==1 and len(kernels)==2 and len(sinks)==1
        barrier=barriers[0];kernel=kernels[-1];sink=sinks[0]
        label=max(k for k in range(i+1,barrier) if re.match(r'^\.LBB\d+_\d+:',lines[k]))
        target=lines[label].split(':')[0]
        edges=[k for k in range(sink+1,clocks[-1]) if re.match(r'\s*jne\s+'+re.escape(target)+r'\s*$',lines[k])]
        assert len(edges)==1 and kernels[0]<clocks[0]<label<barrier<kernel<sink<edges[0]<clocks[-1]
        results.append({'start':i+1,'end':end+1,'symbol':symbol.strip('"'),'warm_kernel':kernels[0]+1,'clock_start':clocks[0]+1,'loop_label':label+1,'barrier':barrier+1,'kernel':kernel+1,'sink':sink+1,'backedge':edges[0]+1,'clock_end':clocks[-1]+1})
    assert len(results)==9,('expected all nine measure specializations',len(results))
    return results

if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('directory',type=Path);p.add_argument('--stem',default='throughput');p.add_argument('--cross',action='store_true');a=p.parse_args()
    result={'scope':'CROSS COMPILE ONLY' if a.cross else 'Native assembly only; exact ELF correspondence/operand review still required','modes':{}}
    for mode in ['default','contract-off']:
        result['modes'][mode]=inspect(a.directory/((a.stem+'-' if a.stem else '')+mode+'.s'))
    (a.directory/'loop-structure.json').write_text(json.dumps(result,indent=2)+'\n')
    print(result['scope']+'; 9 barrier/kernel/sink backedges per mode PASS')
