"""Verify the pinned private game plus add-on on this runner only."""
from pathlib import Path
import os, json, hashlib, zipfile
tmp=Path(os.environ["RUNNER_TEMP"])
dest=tmp/"source523"
dest.mkdir()
def write(name,stream,sz,sha):
    path=(dest/name).resolve()
    assert path.is_relative_to(dest) and not path.is_symlink()
    path.parent.mkdir(exist_ok=True,parents=True)
    h=hashlib.sha256()
    with path.open('wb') as f:
        while block:=stream.read(1048576):
            f.write(block)
            h.update(block)
    assert path.stat().st_size==sz and h.hexdigest()==sha

for i in range(1,8):
    with zipfile.ZipFile(tmp/f"input-{i}.zip") as z:
        index=json.loads(z.read("source523/source523_part.json"))
        if i==1:
            raw=z.read("source523/source523_pack.json")
            (dest/"source523_pack.json").write_bytes(raw)
            desc=json.loads(raw)
            assert desc["pack_id"].startswith("1c95db49")
        if i<=6:
            assert index['part']==i and index['parts']==6 and index["pack_id"]==desc["pack_id"]
        else:
            addon=json.loads(z.read("source523/source523_addon.json"))
            assert addon['requires_pack_id']==desc['pack_id'] and index['pack_id']==addon['addon_id']
            assert index['parts']==1 and index['part']==1 and index.get('game') and index.get('addon')
            assert sorted(index['members'])==sorted(addon['members'])
        sizes={}
        for name,sz,sha in index["members"]:
            sizes[name]=(sz,sha)
            with z.open("source523/"+name) as stream:
                write(name,stream,sz,sha)
        for name,src in index.get("copies",[]):
            with (dest/src).open('rb') as f:write(name,f,*sizes[src])
        print("PAIR_JOB verified",i,len(sizes),flush=True)
selections={k:dict(v,pack_id=desc["pack_id"]) for k,v in addon.get('sections',{}).items()}
if addon.get('startup'):selections['startup']=addon['startup']
(dest/'source523_addons.json').write_text(json.dumps(selections))
print("PAIR_JOB active inputs",len(selections),len(addon.get('startup',[])),desc['members'],desc['bytes'],flush=True)
