------------------------------ MODULE Mutants ------------------------------
(* Plausible mistakes. check.py swaps each into the design and expects TLC  *)
(* to catch it. A mutant that survives means the promises are too weak.     *)
EXTENDS Properties, TLC

Symmetry == Permutations(Commits) \cup Permutations(Workers)

(* The design never reads a stale job's op, a runner's claim, or evil      *)
(* (which only limits claims). States that differ only there behave alike, *)
(* so TLC may treat them as one. Runs that do read them keep the full      *)
(* state: MutSeenCaps, MutMayPush, PassMeansHonest. So does liveness.      *)
DesignView == <<capsOf, tag, toolchain, aged, index,
    [v \in Versions |-> [t \in Toolchains |->
        IF runs[v][t] = None THEN None ELSE <<runs[v][t].commit, runs[v][t].verdict>>]],
    [w \in Workers |-> IF worker[w].stale THEN "stale" ELSE worker[w].op]>>

MutRunCommit(v) == IF tag[v] = None THEN index.pin[v] ELSE tag[v]      \* checks out the tag
MutSeenCaps(v) == IF runs[v][toolchain] = None THEN capsOf[index.pin[v]]
                  ELSE runs[v][toolchain].claim                       \* trusts the runner
MutApproved(v) == index.approved[v] # {}                               \* approval by version
MutWaitOver(v) == TRUE                                                 \* no waiting period
MutMayPush(w) == TRUE                                                  \* rebase and push
MutBaselines(v) == {u \in Versions : u < v /\ Listed(u)}               \* counts yanked ones
MutNeedsReview(v) == FALSE                                             \* no review at all
=============================================================================
