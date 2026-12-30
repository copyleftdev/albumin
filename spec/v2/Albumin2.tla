------------------------------ MODULE Albumin2 ------------------------------
(***************************************************************************)
(* Albumin v2: authors test their own releases with a reusable workflow    *)
(* that Albumin owns, and GitHub signs the result. The registry collects   *)
(* those results, checks each signature, and still runs its own tests when *)
(* there is no usable result or as a spot check.                           *)
(*                                                                         *)
(* The author is an adversary here. They can                               *)
(*   - make the workflow report any verdict for their own commits          *)
(*   - sign any statement with a workflow of their own, on their own       *)
(*     machines, or from another repository                                *)
(*   - keep quiet about failures                                           *)
(* A stranger can also take over the repository's name after it is deleted *)
(* or renamed. Everything v1 covered (moved tags, racing jobs, yanks and   *)
(* opt-outs in the middle of a job, new toolchains) is still here.         *)
(*                                                                         *)
(* THREATS.md explains each threat and what is left out.                   *)
(***************************************************************************)
EXTENDS Naturals, FiniteSets

CONSTANTS Commits, Caps, MaxVersion, MaxToolchain, Workers, None, Idle

Versions   == 1..MaxVersion
Toolchains == 1..MaxToolchain
Verdicts   == {"pass", "fail"}

\* What a signature proves, taken from the certificate GitHub issues, plus the
\* verdict in the signed statement.
\*   signer  "albumin" = our reusable workflow at a commit we accept
\*   hosted  the signing job ran on GitHub's machines
\*   repo    "registered" = the repository ID in the index
\*   source  the commit the workflow really ran on
Certs == [signer: {"albumin", "other"}, hosted: BOOLEAN,
          repo: {"registered", "other"}, source: Commits, verdict: Verdicts]

VARIABLES
    capsOf,     \* what each commit's manifest really asks for (fixed)
    tag,        \* GitHub: the commit each version tag points to now
    holder,     \* GitHub: who has the name owner/repo now
    toolchain,  \* newest Blood release
    aged,       \* versions whose waiting period, counted from the pin, is over
    index,      \* the registry: the contents of the index branch
    worker      \* what each index job has prepared but not yet pushed

vars == <<capsOf, tag, holder, toolchain, aged, index, worker>>

NoEv == [registry |-> None, author |-> None]

Init ==
    /\ capsOf \in [Commits -> SUBSET Caps]
    /\ tag = [v \in Versions |-> None]
    /\ holder = "registered"
    /\ toolchain = 1
    /\ aged = {}
    /\ index = [pin      |-> [v \in Versions |-> None],  \* [commit, caps, from]
                approved |-> [v \in Versions |-> {}],
                rec      |-> [v \in Versions |-> None],  \* [commit, caps, base]
                ev       |-> [v \in Versions |-> [t \in Toolchains |-> NoEv]],
                yanked   |-> {},
                optout   |-> FALSE,
                trusted  |-> TRUE]                       \* is our workflow still trusted?
    /\ worker = [w \in Workers |-> [op |-> Idle, stale |-> FALSE]]

TypeOK ==
    /\ holder \in {"registered", "stranger"}
    /\ toolchain \in Toolchains
    /\ aged \subseteq Versions
    /\ \A v \in Versions :
        /\ tag[v] \in Commits \cup {None}
        /\ index.pin[v] = None \/ index.pin[v] \in
             [commit: Commits, caps: SUBSET Caps, from: {"registered", "stranger"}]
        /\ index.approved[v] \subseteq Commits
        /\ index.rec[v] = None \/ index.rec[v] \in
             [commit: Commits, caps: SUBSET Caps, base: Versions \cup {0}]
        /\ \A t \in Toolchains :
             /\ index.ev[v][t].author \in Certs \cup {None}
             /\ index.ev[v][t].registry \in [commit: Commits, verdict: Verdicts] \cup {None}
    /\ index.yanked \subseteq Versions
    /\ index.optout \in BOOLEAN /\ index.trusted \in BOOLEAN

-----------------------------------------------------------------------------
(* Design rules, each replaceable by a mistake in Mutants2.tla. *)

Pin(v)    == index.pin[v].commit
Pinned(v) == index.pin[v] # None
Listed(v) == index.rec[v] # None

\* The five checks on a signed result.
SignerOK(c)    == c.signer = "albumin" /\ index.trusted
HostedOK(c)    == c.hosted
RepoOK(c)      == c.repo = "registered"
SourceOK(v, c) == c.source = Pin(v)
Accept(v, c)   == SignerOK(c) /\ HostedOK(c) /\ RepoOK(c) /\ SourceOK(v, c)

\* The registry works out permissions itself, from the pinned manifest. It never
\* takes them from the author, signed or not.
ReadCaps(c) == {capsOf[c]}

\* The repository behind the name still has the registered ID. Checked after
\* the tags are read: a takeover cannot be undone, so a good ID afterwards
\* proves that the tags came from the right repository.
IdentityOK == holder = "registered"

\* The registry's own result wins. A signed one counts only while our workflow
\* is trusted.
Verdict(v, t) ==
    LET e == index.ev[v][t] IN
    IF e.registry # None THEN e.registry.verdict
    ELSE IF e.author # None /\ index.trusted THEN e.author.verdict
    ELSE "none"

Baselines(v) == {u \in Versions : u < v /\ Listed(u) /\ u \notin index.yanked}
Base(v) == IF Baselines(v) = {} THEN 0
           ELSE CHOOSE u \in Baselines(v) : \A x \in Baselines(v) : x <= u
BaseCaps(v) == IF Base(v) = 0 THEN {} ELSE index.rec[Base(v)].caps
NeedsReview(v) == ~(index.pin[v].caps \subseteq BaseCaps(v))
Approved(v) == Pin(v) \in index.approved[v]
WaitOver(v) == v \in aged
MayPush(w)  == ~worker[w].stale

-----------------------------------------------------------------------------
(* The outside world *)

PushTag(v, c) ==
    /\ tag[v] # c
    /\ tag' = [tag EXCEPT ![v] = c]
    /\ UNCHANGED <<capsOf, holder, toolchain, aged, index, worker>>

TakeOver ==
    /\ holder = "registered"
    /\ holder' = "stranger"
    /\ UNCHANGED <<capsOf, tag, toolchain, aged, index, worker>>

ReleaseToolchain ==
    /\ toolchain < MaxToolchain
    /\ toolchain' = toolchain + 1
    /\ UNCHANGED <<capsOf, tag, holder, aged, index, worker>>

Age(v) ==
    /\ Pinned(v) /\ v \notin aged
    /\ aged' = aged \cup {v}
    /\ UNCHANGED <<capsOf, tag, holder, toolchain, index, worker>>

-----------------------------------------------------------------------------
(* Index jobs *)

CanPin(v) == tag[v] # None /\ ~Pinned(v) /\ ~index.optout

\* A result is still useful for this version.
Wanted(v) == Pinned(v) /\ v \notin index.yanked /\ (~index.optout \/ Listed(v))

CanList(v) ==
    /\ Pinned(v) /\ ~Listed(v)
    /\ ~index.optout /\ v \notin index.yanked
    /\ Verdict(v, toolchain) = "pass"
    /\ WaitOver(v)
    /\ NeedsReview(v) => Approved(v)

PinOps == {[kind |-> "pin", v |-> v, pin |-> [commit |-> tag[v], caps |-> k, from |-> holder]] :
              v \in {x \in Versions : CanPin(x)}, k \in UNION {ReadCaps(tag[x]) : x \in {y \in Versions : CanPin(y)}}}

\* The set above pairs every version with every capability set, so keep only the
\* pairs that belong together.
GoodPinOps == {op \in PinOps : op.pin.caps \in ReadCaps(op.pin.commit)}

ListOps == {[kind |-> "list", v |-> v,
             rec |-> [commit |-> Pin(v), caps |-> index.pin[v].caps, base |-> Base(v)]] :
              v \in {x \in Versions : CanList(x)}}

\* The registry's own crossmatch. Any verdict: package code can lie to it too.
TestOps(vs) == {[kind |-> "registry", v |-> v, t |-> toolchain,
                 result |-> [commit |-> Pin(v), verdict |-> r]] : v \in vs, r \in Verdicts}

\* Results the registry must produce itself, because nothing else will.
Due == {v \in Versions : Wanted(v) /\ Verdict(v, toolchain) = "none"}
\* Results it may produce as a spot check.
Spot == {v \in Versions : Wanted(v) /\ index.ev[v][toolchain].registry = None}

\* Every signed statement the author could offer, genuine or forged, that the
\* registry would accept. Nobody has to offer one.
SignedOps == UNION {
    {[kind |-> "author", v |-> v, t |-> toolchain, result |-> c] : c \in {x \in Certs : Accept(v, x)}} :
      v \in {x \in Versions : Wanted(x) /\ index.ev[x][toolchain].author = None}}

Take(w, ops) ==
    /\ worker[w].op = Idle
    /\ \E op \in ops : worker' = [worker EXCEPT ![w] = [op |-> op, stale |-> FALSE]]
    /\ UNCHANGED <<capsOf, tag, holder, toolchain, aged, index>>

Work(w)  == Take(w, GoodPinOps \cup ListOps \cup TestOps(Due))
Extra(w) == Take(w, SignedOps \cup TestOps(Spot))

Apply(op, idx) ==
    CASE op.kind = "pin"      -> [idx EXCEPT !.pin[op.v] = op.pin]
      [] op.kind = "list"     -> [idx EXCEPT !.rec[op.v] = op.rec]
      [] op.kind = "registry" -> [idx EXCEPT !.ev[op.v][op.t].registry = op.result]
      [] op.kind = "author"   -> [idx EXCEPT !.ev[op.v][op.t].author = op.result]

Outdate(ws) == [w \in Workers |->
    IF ws[w].op = Idle THEN ws[w] ELSE [ws[w] EXCEPT !.stale = TRUE]]
Free(w) == [worker EXCEPT ![w] = [op |-> Idle, stale |-> FALSE]]

Push(w) ==
    /\ worker[w].op # Idle
    /\ MayPush(w)
    /\ worker[w].op.kind = "pin" => IdentityOK
    /\ index' = Apply(worker[w].op, index)
    /\ worker' = Outdate(Free(w))
    /\ UNCHANGED <<capsOf, tag, holder, toolchain, aged>>

Discard(w) ==
    /\ worker[w].op # Idle
    /\ ~MayPush(w) \/ (worker[w].op.kind = "pin" /\ ~IdentityOK)
    /\ worker' = Free(w)
    /\ UNCHANGED <<capsOf, tag, holder, toolchain, aged, index>>

-----------------------------------------------------------------------------
(* People, by merged pull request *)

Edit(new) ==
    /\ index' = new
    /\ worker' = Outdate(worker)
    /\ UNCHANGED <<capsOf, tag, holder, toolchain, aged>>

Approve(v, c) ==
    /\ Pinned(v) /\ ~Listed(v) /\ NeedsReview(v)
    /\ c \in {Pin(v), tag[v]} \ index.approved[v]
    /\ Edit([index EXCEPT !.approved[v] = @ \cup {c}])
Yank(v) == Pinned(v) /\ v \notin index.yanked /\ Edit([index EXCEPT !.yanked = @ \cup {v}])
OptOut  == ~index.optout /\ Edit([index EXCEPT !.optout = TRUE])
\* Our workflow was compromised or had a bug: stop counting what it signed.
Revoke  == index.trusted /\ Edit([index EXCEPT !.trusted = FALSE])

-----------------------------------------------------------------------------
Next ==
    \/ \E v \in Versions, c \in Commits : PushTag(v, c) \/ Approve(v, c)
    \/ \E v \in Versions : Age(v) \/ Yank(v)
    \/ \E w \in Workers : Work(w) \/ Extra(w) \/ Push(w) \/ Discard(w)
    \/ TakeOver \/ ReleaseToolchain \/ OptOut \/ Revoke

\* The registry does its own work. Authors owe it nothing, so Extra is not fair.
Fairness ==
    /\ \A v \in Versions : WF_vars(Age(v))
    /\ \A w \in Workers : WF_vars(Work(w)) /\ WF_vars(Push(w)) /\ WF_vars(Discard(w))

Spec     == Init /\ [][Next]_vars
LiveSpec == Spec /\ Fairness
=============================================================================
