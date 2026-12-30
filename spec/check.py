#!/usr/bin/env python3
"""Check the Albumin spec with TLC. All runs go side by side.

  ./check.py          the design, liveness, mutants and reachability
  ./check.py --deep   a larger model of the design (takes minutes)

Set TLA_JAR if tla2tools.jar is not at ~/.local/lib/tla2tools.jar.
"""
import os, re, shutil, subprocess, sys, tempfile, time
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

HERE = Path(__file__).resolve().parent
JAR = Path(os.environ.get("TLA_JAR", Path.home() / ".local/lib/tla2tools.jar"))
INVS = ["TypeOK", "ListedIsPinned", "EvidenceIsReal", "CapsAreTrue",
        "NoSilentEscalation", "WaitedFirst"]
PROPS = ["AppendOnly", "ListingIsCurrent"]

def cfg(commits=2, caps=1, versions=2, toolchains=1, workers=2, spec="Spec",
        invs=INVS, props=PROPS, sym=True, swap=None, view=False):
    names = lambda p, n: "{" + ", ".join(f"{p}{i+1}" for i in range(n)) + "}"
    out = [f"SPECIFICATION {spec}", "CHECK_DEADLOCK FALSE", "CONSTANTS",
           f"  Commits = {names('c', commits)}", f"  Caps = {names('p', caps)}",
           f"  MaxVersion = {versions}", f"  MaxToolchain = {toolchains}",
           f"  Workers = {names('w', workers)}", "  None = None", "  Idle = Idle"]
    if swap: out.append(f"  {swap} <- Mut{swap}")
    if sym: out.append("SYMMETRY Symmetry")
    if view: out.append("VIEW DesignView")
    out += [f"INVARIANT {i}" for i in invs] + [f"PROPERTY {p}" for p in props]
    return "\n".join(out) + "\n"

# name, config, what must happen (None = no error, else the violated names), threads
RUNS = [
    ("design: 2 versions, 2 jobs", cfg(view=True), None, 6),
    ("design: 3 commits, 2 toolchains", cfg(commits=3, versions=1, toolchains=2, view=True), None, 6),
    ("liveness: tags move", cfg(versions=1, spec="LiveSpec", invs=[],
                     props=["EventuallySettles"], sym=False), None, 3),
    ("liveness: new toolchain", cfg(commits=1, versions=1, toolchains=2, spec="LiveSpec", invs=[],
                     props=["EventuallySettles"], sym=False), None, 3),
    ("mutant: runner checks out the tag", cfg(swap="RunCommit", view=True), {"EvidenceIsReal"}, 2),
    ("mutant: trust the runner's claim", cfg(swap="SeenCaps"), {"CapsAreTrue", "NoSilentEscalation"}, 2),
    ("mutant: approve by version", cfg(swap="Approved", view=True), {"NoSilentEscalation"}, 2),
    ("mutant: no waiting period", cfg(swap="WaitOver", view=True), {"WaitedFirst"}, 2),
    ("mutant: rebase and push", cfg(swap="MayPush"), {"AppendOnly", "ListingIsCurrent"}, 2),
    ("mutant: compare with yanked", cfg(swap="Baselines", view=True), {"ListingIsCurrent"}, 2),
    ("mutant: no review", cfg(swap="NeedsReview", view=True), {"NoSilentEscalation"}, 2),
    ("reach: both versions listed", cfg(invs=["NeverListsBoth"], props=[], view=True), {"NeverListsBoth"}, 2),
    ("reach: approved escalation listed", cfg(invs=["NeverListsEscalate"], props=[], view=True), {"NeverListsEscalate"}, 2),
    ("reach: a job loses a race", cfg(invs=["NeverLosesRace"], props=[], view=True), {"NeverLosesRace"}, 2),
    ("limit: a pass is not proof of honesty", cfg(invs=["PassMeansHonest"], props=[]), {"PassMeansHonest"}, 2),
]
# 2 versions, 2 toolchains and 2 jobs all at once is larger still; not run.
DEEP = [("deep: 2 versions, 2 toolchains, 1 job", cfg(toolchains=2, workers=1, view=True), None, 16)]

def run(job):
    name, text, want, threads = job
    slug = re.sub(r"\W+", "-", name)
    with tempfile.TemporaryDirectory(prefix="albumin-") as d:
        for f in HERE.glob("*.tla"): shutil.copy(f, d)
        Path(d, "run.cfg").write_text(text)
        t = time.time()
        p = subprocess.run(["java", f"-Djava.io.tmpdir={d}", "-XX:+UseParallelGC", f"-XX:ParallelGCThreads={min(threads,2)}",
                            "-Xmx8g" if threads > 4 else "-Xmx3g", "-cp", str(JAR), "tlc2.TLC",
                            "-workers", str(threads), "-config", "run.cfg", "-metadir", d + "/states",
                            "Mutants.tla"], cwd=d, capture_output=True, text=True)
        out = p.stdout + p.stderr
    logs = HERE / "out"; logs.mkdir(exist_ok=True)
    (logs / f"{slug}.log").write_text(out)
    got = set(re.findall(r"(?:Invariant|Action property|property) (\w+) (?:is|was) violated", out))
    if "Temporal properties were violated" in out: got.add("<temporal>")
    clean = "No error has been found" in out
    # The final "N distinct states found" line; progress lines are skipped by taking the last.
    n = re.findall(r"([\d,]+) distinct states found", out)
    ok = clean if want is None else bool(got) and got <= want
    said = "no error" if clean else ("violates " + ", ".join(sorted(got)) if got else "TLC ERROR, see out/" + slug + ".log")
    print(f"{'ok  ' if ok else 'FAIL'} {name:40} {said:32} {n[-1] if n else '?':>12} states {time.time()-t:6.1f}s", flush=True)
    return ok

if __name__ == "__main__":
    if not JAR.exists(): sys.exit(f"no TLA+ tools at {JAR}; set TLA_JAR")
    jobs = DEEP if "--deep" in sys.argv else RUNS
    with ThreadPoolExecutor(len(jobs)) as ex: results = list(ex.map(run, jobs))
    print(f"{sum(results)}/{len(results)} as expected")
    sys.exit(0 if all(results) else 1)
