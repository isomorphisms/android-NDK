from pathlib import Path
from trace_dex import Dex
from verify_cost import probe
from hashlib import sha256
for case in ["fixed","lost","effect"]:
 p=Path("controls",case,"candidate.dex"); d=Dex(p)
 if case=="effect":
  v,s=d.run("field_known",1,"x",0)
  print(case,'guarded',v,s.calls['__idricApply'],sha256(p.read_bytes()).hexdigest())
  assert (v,s.calls['__idricApply'])==(126,1)
 else:
  try:probe(d,True,True,0)
  except ValueError as e:print(case,'rejected',str(e),sha256(p.read_bytes()).hexdigest())
  else:raise ValueError("semantic mutant survived")
