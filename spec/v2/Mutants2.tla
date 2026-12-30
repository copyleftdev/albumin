------------------------------ MODULE Mutants2 ------------------------------
EXTENDS Properties2, TLC

Symmetry == Permutations(Commits) \cup Permutations(Workers)

(* The design never reads a stale job's op. Not used for MutMayPush. *)
DesignView == <<capsOf, tag, holder, toolchain, aged, index,
    [w \in Workers |-> IF worker[w].stale THEN "stale" ELSE worker[w].op]>>

MutSignerOK(c)    == TRUE                    \* any workflow may sign
MutHostedOK(c)    == TRUE                    \* the author's own machine is fine
MutRepoOK(c)      == TRUE                    \* signed in any repository
MutSourceOK(v, c) == TRUE                    \* signed for any commit
MutReadCaps(c)    == SUBSET Caps             \* permissions as told by the author
MutIdentityOK     == TRUE                    \* trust the name owner/repo
MutVerdict(v, t)  ==                         \* any pass is enough
    LET e == index.ev[v][t]
        all == (IF e.registry = None THEN {} ELSE {e.registry.verdict})
               \cup (IF e.author = None THEN {} ELSE {e.author.verdict})
    IN IF "pass" \in all THEN "pass" ELSE IF all = {} THEN "none" ELSE "fail"
MutDue == {}                                 \* leave testing to the authors
MutMayPush(w) == TRUE                        \* rebase and push
MutApproved(v) == index.approved[v] # {}
MutWaitOver(v) == TRUE
MutNeedsReview(v) == FALSE
MutBaselines(v) == {u \in Versions : u < v /\ Listed(u)}
=============================================================================
