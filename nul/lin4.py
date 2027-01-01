# all jobs at their full size, asked again and again of one process, as the arena does
import subprocess,re,sys,time,os,math,statistics as st
src=open('/w/bench_ref.py').read(); i=src.index('"mix":',src.index('SIZES')); SIZE=dict(re.findall(r'"(\w+)": "([\d ]+)"',src[i:src.index('}',i)]))
SEEDS=[(2774813107+n*7919)%2**32 for n in range(24)]
base=sys.argv[1].split(','); only=sys.argv[2].split(',') if len(sys.argv)>2 else [j for j in SIZE if j not in('csv','base64','dates','files')]
def one(b,j):
    p=subprocess.Popen([b],stdin=subprocess.PIPE,stdout=subprocess.PIPE); t=[];out=[]; end=time.time()+.5; k=0
    while k<8 or (time.time()<end and k<400):
        q=('%s %d %s\n'%(j,SEEDS[k%24],SIZE[j])).encode(); a=time.perf_counter(); p.stdin.write(q); p.stdin.flush(); o=p.stdout.readline(); t.append(time.perf_counter()-a); k+=1
        if k<=8: out.append(o)
    m=int(re.search(r'VmHWM:\s+(\d+)',open('/proc/%d/status'%p.pid).read())[1])/1024; p.stdin.close(); p.wait(); return st.median(t[1:])*1e3,m,out
T={b:[] for b in base}
for j in only:
    r=[one(b,j) for b in base]; ok=all(x[2]==r[0][2] for x in r)
    print('%-10s'%j,'   '.join('%6.2f ms %5.1f MB'%x[:2] for x in r),'' if ok else 'DIFFERENT '+str([x[2][0] for x in r]),flush=True)
    for b,x in zip(base,r): T[b].append(x)
for b in base: print(b,'time %.3f  memory above a start %.2f'%(math.exp(sum(math.log(x[0]) for x in T[b])/len(T[b])),math.exp(sum(math.log(max(1,x[1]-1.4)) for x in T[b])/len(T[b]))))
