---------------------------- MODULE Properties ----------------------------
(* What Albumin promises. Written from the raw variables, without using the *)
(* design-rule operators, so a broken rule cannot also hide its own bug.    *)
EXTENDS Albumin

Has(v) == index.rec[v] # None

\* S1. The commit on offer is the commit that was pinned.
ListedIsPinned == \A v \in Versions : Has(v) => index.rec[v].commit = index.pin[v]

\* S2. Published evidence is what a runner reported for that very commit.
EvidenceIsReal == \A v \in Versions, t \in Toolchains :
    index.ev[v][t] # "none" =>
        /\ Has(v)
        /\ runs[v][t] # None
        /\ runs[v][t].verdict = index.ev[v][t]
        /\ runs[v][t].commit = index.rec[v].commit

\* S3. Published permissions are the true ones, even for lying packages.
CapsAreTrue == \A v \in Versions : Has(v) => index.rec[v].caps = capsOf[index.rec[v].commit]

\* S4. Added permissions were approved by a person who saw that commit.
NoSilentEscalation == \A v \in Versions : Has(v) =>
    LET r == index.rec[v] IN
    \/ r.commit \in index.approved[v]
    \/ capsOf[r.commit] \subseteq
          (IF r.base = 0 THEN {} ELSE capsOf[index.rec[r.base].commit])

\* S5. Nothing is listed before its waiting period ends.
WaitedFirst == \A v \in Versions : Has(v) => v \in aged

\* S6. Pins, records and evidence never change once written.
\*     Yanks and opt-outs are never undone by a job.
AppendOnly == [][
    /\ \A v \in Versions :
         /\ index.pin[v] # None => index'.pin[v] = index.pin[v]
         /\ Has(v) => index'.rec[v] = index.rec[v]
         /\ \A t \in Toolchains :
              index.ev[v][t] # "none" => index'.ev[v][t] = index.ev[v][t]
    /\ index.yanked \subseteq index'.yanked
    /\ index.optout => index'.optout ]_vars

\* S7. At the moment of listing: not yanked, not opted out, and compared
\*     with the nearest lower version still on offer.
ListingIsCurrent == [][
    \A v \in Versions : (~Has(v) /\ index'.rec[v] # None) =>
        LET low == {u \in Versions : u < v /\ Has(u) /\ u \notin index.yanked}
            b   == index'.rec[v].base
        IN  /\ v \notin index.yanked
            /\ ~index.optout
            /\ IF low = {} THEN b = 0 ELSE b \in low /\ \A u \in low : u <= b ]_vars

\* L1. Every pinned version settles: it is listed with evidence for the
\*     newest toolchain, or there is a visible reason why not.
Settled(v) ==
    \/ tag[v] = None /\ index.pin[v] = None
    \/ index.optout /\ ~Has(v)
    \/ v \in index.yanked
    \/ Has(v) /\ index.ev[v][toolchain] # "none"
    \/ /\ ~Has(v) /\ index.pin[v] # None
       /\ \/ runs[v][toolchain] # None /\ runs[v][toolchain].verdict = "fail"
          \/ NeedsReview(v) /\ ~Approved(v)
EventuallySettles == <>[](\A v \in Versions : Settled(v))

\* NOT promised, and TLC shows it is false: a pass does not prove the code
\* is honest. This is why the site must never show a "safe" badge.
PassMeansHonest == \A v \in Versions, t \in Toolchains :
    index.ev[v][t] = "pass" => index.rec[v].commit \notin evil

\* Reachability checks, also expected to be false. They show that the model
\* really gets to the interesting states and the promises aren't vacuous.
NeverListsBoth     == ~(\A v \in Versions : Has(v))
NeverListsEscalate == ~(\E v \in Versions : Has(v) /\ index.rec[v].base # 0
                          /\ ~(index.rec[v].caps \subseteq index.rec[index.rec[v].base].caps))
NeverLosesRace     == ~(\E w \in Workers : worker[w].stale)
=============================================================================
