---------------------------- MODULE Properties2 ----------------------------
(* The promises, written from the raw variables and not from the design rules. *)
EXTENDS Albumin2

Has(v) == index.rec[v] # None

ListedIsPinned == \A v \in Versions : Has(v) =>
    index.pin[v] # None /\ index.rec[v].commit = index.pin[v].commit

\* Registry results are about the pinned commit. Signed results also come from
\* our workflow, on GitHub's machines, in the registered repository.
EvidenceIsReal == \A v \in Versions, t \in Toolchains :
    LET e == index.ev[v][t] IN
    /\ e.registry # None => e.registry.commit = index.pin[v].commit
    /\ e.author # None =>
         /\ e.author.signer = "albumin" /\ e.author.hosted
         /\ e.author.repo = "registered" /\ e.author.source = index.pin[v].commit

CapsAreTrue == \A v \in Versions :
    /\ index.pin[v] # None => index.pin[v].caps = capsOf[index.pin[v].commit]
    /\ Has(v) => index.rec[v].caps = capsOf[index.rec[v].commit]

NoSilentEscalation == \A v \in Versions : Has(v) =>
    LET r == index.rec[v] IN
    \/ r.commit \in index.approved[v]
    \/ capsOf[r.commit] \subseteq (IF r.base = 0 THEN {} ELSE capsOf[index.rec[r.base].commit])

WaitedFirst == \A v \in Versions : Has(v) => v \in aged

\* New in v2: whoever takes over the name gets nothing pinned.
PinsAreFromTheAuthor == \A v \in Versions : index.pin[v] # None => index.pin[v].from = "registered"

AppendOnly == [][
    /\ \A v \in Versions :
         /\ index.pin[v] # None => index'.pin[v] = index.pin[v]
         /\ Has(v) => index'.rec[v] = index.rec[v]
         /\ \A t \in Toolchains :
              /\ index.ev[v][t].registry # None => index'.ev[v][t].registry = index.ev[v][t].registry
              /\ index.ev[v][t].author # None => index'.ev[v][t].author = index.ev[v][t].author
    /\ index.yanked \subseteq index'.yanked
    /\ index.optout => index'.optout
    /\ index'.trusted => index.trusted ]_vars

\* At the moment of listing. New in v2: the listing rests on a pass that counts,
\* and never on a signed pass that the registry's own test contradicts.
ListingIsCurrent == [][
    \A v \in Versions : (~Has(v) /\ index'.rec[v] # None) =>
        LET low == {u \in Versions : u < v /\ Has(u) /\ u \notin index.yanked}
            b   == index'.rec[v].base
        IN  /\ v \notin index.yanked
            /\ ~index.optout
            /\ IF low = {} THEN b = 0 ELSE b \in low /\ \A u \in low : u <= b
            /\ \E t \in Toolchains : LET e == index.ev[v][t] IN
                 \/ e.registry # None /\ e.registry.verdict = "pass"
                 \/ /\ e.registry = None /\ index.trusted
                    /\ e.author # None /\ e.author.verdict = "pass" ]_vars

\* Even if authors stay silent for ever, every pinned version settles.
Counts(v, t) == index.ev[v][t].registry # None \/ (index.ev[v][t].author # None /\ index.trusted)
Settled(v) ==
    \/ index.pin[v] = None /\ (tag[v] = None \/ index.optout \/ holder = "stranger")
    \/ index.optout /\ ~Has(v)
    \/ v \in index.yanked
    \/ Has(v) /\ Counts(v, toolchain)
    \/ /\ ~Has(v) /\ index.pin[v] # None /\ Counts(v, toolchain)
       /\ Verdict(v, toolchain) = "fail" \/ (NeedsReview(v) /\ ~Approved(v))
EventuallySettles == <>[](\A v \in Versions : Settled(v))

\* NOT promised, and expected to be false.
\* A signed pass can be untrue: the registry's own test may disagree.
SignedPassIsTrue == \A v \in Versions, t \in Toolchains :
    LET e == index.ev[v][t] IN
    ~(e.author # None /\ e.registry # None /\ e.author.verdict = "pass" /\ e.registry.verdict = "fail")
\* Revoking our workflow does not take back what was already listed on its word.
RevokeUnlists == ~(\E v \in Versions : Has(v) /\ ~index.trusted
    /\ \A t \in Toolchains : index.ev[v][t].registry = None)

\* Expected to be false: the model does reach the interesting states.
NeverListsBoth     == ~(\A v \in Versions : Has(v))
NeverListsOnSigned == ~(\E v \in Versions : Has(v) /\ \A t \in Toolchains : index.ev[v][t].registry = None)
=============================================================================
