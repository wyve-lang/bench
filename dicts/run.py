import subprocess,sys,os,shutil
w,src=sys.argv[1:3]; T=[16384,1024,256,64,16]; os.makedirs('o',exist_ok=True)
for t in T:
    d='o/s%d'%t; shutil.copytree(src,d,dirs_exist_ok=True); p=d+'/numbers.wyv'; s=open(p).read(); a='if (room > 16384) { return'; assert s.count(a)==1; open(p,'w').write(s.replace(a,'if (room > %d) { return'%t))
    subprocess.run([w,'exe','dicts/churn.wyv','-o','o/c%d'%t],check=True,env=dict(os.environ,WYVE_SOURCES=os.path.abspath(d)))
R={}
for again in range(3):
    for t in T:
        for l in subprocess.run(['o/c%d'%t],capture_output=True,text=True,check=True).stdout.split('\n'):
            if l: n,k,ns,h=l.split(); R.setdefault((int(n),int(k)),{}).setdefault(t,[]).append((float(ns),h))
print('DICT size kind   '+' '.join('%8s'%('>%d'%t) for t in T))
for (n,k),v in sorted(R.items()):
    assert len({h for x in v.values() for _,h in x})==1,'different answers'
    print('DICT %5d %-7s'%(n,('random','oldest','same')[k]),' '.join('%8.1f'%min(x for x,_ in v[t]) for t in T))
