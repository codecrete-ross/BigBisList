"""Private seeded Wishlist walks on the reviewed dropdown and chat callers."""
import hashlib
import json
import os
import random
import subprocess
from pathlib import Path

from tools import forever_wishlist_ring_model as model
from tools.forever_regression import ROOT, digest, run_once, wishlist_ring_inputs

START = "BS"


def route(seed, count):
    prefix = ["wishlist","wishDetails","compare","refMenu","second","purposeMenu","threat",
              "scopeMenu","owned","settings","back","back","close","list"]
    rng = random.Random(seed)
    seen = set()
    state = START
    for step in range(count):
        choices = {k:v for k,v in model.ROUTES[state].items() if v and v!=state}
        new = [k for k in choices if (state,k) not in seen]
        action = prefix[step] if step<len(prefix) else rng.choice(new or sorted(choices))
        target = choices[action]
        seen.add((state,action))
        yield state, action, target
        state = target


def validate(lines, steps):
    model.check_publications(lines)
    starts = [line.split("\t")[2:] for line in lines if line.startswith("walk-start\t")]
    moves = [line.split("\t")[2:] for line in lines if line.startswith("walk\t")]
    settled = [line.split("\t")[6] for line in lines if line.startswith("publication\t")
               and len(line.split("\t"))==7 and line.split("\t")[3]=="settled"]
    if (starts != [[s,a,str(n)] for n,(s,a,t) in enumerate(steps,1)]
            or moves != [[s,a,t,t] for s,a,t in steps]
            or settled != [str(n+1) for n in range(len(steps))]
            or lines[-1:] != [f"ring-complete\t{len(steps)}\t{steps[-1][2]}"]):
        raise ValueError("Incomplete or reordered Ring walk")


def candidate_inputs(commit):
    # Supply and history use their own historical build. Ring exercises native
    # callers and the exact table headers expected by the candidate's replay.
    def blob(path):
        return subprocess.check_output(["git", "show", f"{commit}:{path}"], cwd=ROOT)

    live = json.loads(blob("docs/internal/forever-api-builds.json"))["live"]
    source = "tests/replay_forever_wishlist_ring.lua"
    if blob(source).replace(b"\r\n", b"\n") != (ROOT/source).read_bytes().replace(b"\r\n", b"\n"):
        raise ValueError(f"Refresh the resident Ring replay for {commit} before classifying UI failures")
    return live


def run(folder, runtime, lua, base, seed, weekly):
    pin = ROOT/"vendor/reference/forever-ui-source"
    live = candidate_inputs(base["commit"])
    previous = os.environ.get("BBL_FOREVER_UI_SOURCE")
    try:
        os.environ["BBL_FOREVER_UI_SOURCE"] = str(pin)
        arguments, fixtures = wishlist_ring_inputs({"client":live},folder)
    finally:
        if previous is None:
            os.environ.pop("BBL_FOREVER_UI_SOURCE",None)
        else:
            os.environ["BBL_FOREVER_UI_SOURCE"] = previous
    if not arguments:
        raise ValueError("Missing pinned dropdown or chat callers")
    driver = ROOT/"tests/forever_explore_ring.lua"
    source = ROOT/"tests/replay_forever_wishlist_ring.lua"
    steps = list(route(seed,120 if weekly else 32))
    body = "".join(" ".join(step)+"\n" for step in steps)
    path = folder/f"ring-{seed}-{len(steps)}.txt"
    path.write_text(body)
    key = dict(base,client=live,route=hashlib.sha256(body.encode()).hexdigest(),
               callers=[digest(f) for f in (*fixtures,driver,source)],seed=seed,model=digest(Path(model.__file__)))
    for mode in ("rapid","explore"):
        script = driver if mode=="explore" else source
        record, log = run_once(folder,f"{path.stem}-{mode}",
                               [lua,script,runtime,START,*arguments,path if mode=="explore" else mode],
                               dict(key,mode=mode))
        if record["exit"]:
            raise ValueError(f"Ring {mode} failed: {log}")
        lines = log.read_text().splitlines()
        if mode=="explore":
            validate(lines,steps)
        elif not any("Pinned Wishlist Ring control passed" in line for line in lines):
            raise ValueError("Rapid return did not finish")
    print("verified Ring cancellation and walk",seed,len(steps))
