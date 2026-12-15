import json
from pathlib import Path
from tools import forever_regression as r
import sys
lua = Path("/usr/bin/lua5.1")
commit=r.git("rev-parse","HEAD").decode().strip()
out=Path('build/supply').resolve()
out.mkdir(parents=True, exist_ok=True)
runtime,pkg=r.verified_package(out,commit,None)
inputs=dict(commit=commit,package=pkg['archive_sha256'],client=json.loads(Path('docs/internal/forever-api-builds.json').read_text())['live'],runner_driver=r.digest(Path(r.__file__)),stock_lua=r.digest(lua),harness=r.digest(Path('tests/lua_ui_harness.lua')),bundled_fixtures=r.files_digest(r.ROOT,(path for path in (r.ROOT/'tests/fixtures').rglob('*') if path.is_file())))
m=r.supply_transitions(out/'supply-routes',lua,runtime,inputs)
print(m,flush=True)
if not m['complete']:
    for log in sorted((out/'supply-routes').glob('*.log')):
        if "stack traceback" in log.read_text(): print(log.read_text()[-800:]);break
    sys.exit(1)
vm=r.build(out/'runner',None)
r.verify_runner(out,vm,lua,inputs)
runs=[]
for label,args in [('controls',['controls']),('routes',['supply-routes','absent',inputs['client']['build'].split('.')[-1]])]:
    probe=out/(label+'.tsv')
    driver=Path('tests/replay_forever_enhancements.lua')
    rec,log=r.run_once(out,label,[vm,driver,runtime,*args],{**inputs,'vm':r.digest(vm),'driver':r.digest(driver),'model':r.digest(r.SUPPLY_ROUTES),'walk':r.digest(r.TRANSITION_WALK),'args':args},extra_env={'BBL_COVERAGE_ROOT':str(runtime),'BBL_COVERAGE_LOG':str(probe)},files=(probe,))
    assert rec['exit']==0,log.read_text()[-500:]
    runs.append(r.sites(probe)[1])
a,b=runs
assert a.keys()==b.keys()
metrics={}
for kind,statement in [('statements',True),('branches',False)]:
    sites=[k for k in a if (k[4]=='BBLSTATEMENT')==statement]
    metrics[kind]=dict(total=len(sites)*(1 if statement else 2),before=sum(a[k].bit_count() for k in sites),added=sum((b[k]&~a[k]).bit_count() for k in sites))
print(metrics)
r.dump(out/'receipt.json',dict(inputs=inputs,vm=r.digest(vm),model=m,metrics=metrics,changed=[[*k,b[k]&~a[k]] for k in a if b[k]&~a[k]]))


fault = r.mutation_copy(runtime, out, "missing-status", "ForeverEnhancements.lua", [
    ('if aura.expirationTime == 0 then return true end', 'if aura.expirationTime == 0 then return false end')])
res, log = r.run_once(out, 'fault', [lua, driver, fault, 'supply-routes', 'absent', '71427'],inputs)
assert res['exit'] and 'absent/apply first displayed Missing instead of Active' in log.read_text(),log.read_text()[-500:]
for mode in ('endgame','leveling'):
    probe=out/(mode+'.tsv')
    rec, log = r.run_once(out,mode,[vm,r.PLAN28_BROWSE,runtime,mode,'-','71427','roster'],inputs,
        extra_env={'BBL_COVERAGE_LOG':str(probe),'BBL_COVERAGE_ROOT':str(runtime)},files=(probe,))
    assert rec['exit']==0,log.read_text()[-450:]
    print(log.read_text()[-100:])
