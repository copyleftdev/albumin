------------------------------ MODULE Albumin ------------------------------
(***************************************************************************)
(* Albumin: a thin package registry for Blood that lives in a GitHub repo. *)
(*                                                                         *)
(* An author adds a .albumin file and pushes version tags. Scheduled jobs  *)
(* pin each tag to a commit, crossmatch it (build and test in a throwaway  *)
(* runner), and commit a record to the index. Several jobs may overlap.    *)
(*                                                                         *)
(* One package is modelled. What it covers:                                *)
(*   - authors, or thieves with their account, move tags at any time       *)
(*   - package code may be malicious and forge what its runner reports     *)
(*   - overlapping jobs race to push to the index                          *)
(*   - people approve, yank and opt out while jobs are running             *)
(*   - new Blood toolchains appear, so evidence goes out of date           *)
(* What it leaves out: see README.md.                                      *)
(***************************************************************************)
EXTENDS Naturals, FiniteSets

CONSTANTS
    Commits,        \* commit hashes
    Caps,           \* host permissions a package can ask for
    MaxVersion,     \* versions are 1..MaxVersion, in semver order
    MaxToolchain,   \* Blood releases are 1..MaxToolchain
    Workers,        \* overlapping index jobs (they hold write access)
    None, Idle      \* model values

Versions   == 1..MaxVersion
Toolchains == 1..MaxToolchain
Verdicts   == {"pass", "fail"}

VARIABLES
    capsOf,     \* what each commit's manifest really asks for (fixed)
    evil,       \* commits whose code lies to the runner (fixed)
    tag,        \* GitHub: the commit each version tag points to now
    toolchain,  \* newest Blood release
    aged,       \* versions whose waiting period, counted from the pin, is over
    runs,       \* runner reports, one per version and toolchain
    index,      \* the registry: the contents of the index branch
    worker      \* what each index job has prepared but not yet pushed

vars  == <<capsOf, evil, tag, toolchain, aged, runs, index, worker>>
fixed == <<capsOf, evil>>

Record == [commit: Commits, caps: SUBSET Caps, base: Versions \cup {0}]
Report == [commit: Commits, verdict: Verdicts, claim: SUBSET Caps]

Ops ==      [kind: {"pin"},      v: Versions, commit: Commits]
       \cup [kind: {"list"},     v: Versions, rec: Record]
       \cup [kind: {"evidence"}, v: Versions, t: Toolchains, verdict: Verdicts]

TypeOK ==
    /\ capsOf \in [Commits -> SUBSET Caps]
    /\ evil \subseteq Commits
    /\ tag \in [Versions -> Commits \cup {None}]
    /\ toolchain \in Toolchains
    /\ aged \subseteq Versions
    /\ \A v \in Versions, t \in Toolchains : runs[v][t] \in Report \cup {None}
    /\ index.pin \in [Versions -> Commits \cup {None}]
    /\ index.approved \in [Versions -> SUBSET Commits]
    /\ \A v \in Versions : index.rec[v] \in Record \cup {None}
    /\ index.ev \in [Versions -> [Toolchains -> Verdicts \cup {"none"}]]
    /\ index.yanked \subseteq Versions
    /\ index.optout \in BOOLEAN
    /\ \A w \in Workers : /\ worker[w].stale \in BOOLEAN
                          /\ worker[w].op \in Ops \cup {Idle}

Init ==
    /\ capsOf \in [Commits -> SUBSET Caps]
    /\ evil \in SUBSET Commits
    /\ tag = [v \in Versions |-> None]
    /\ toolchain = 1
    /\ aged = {}
    /\ runs = [v \in Versions |-> [t \in Toolchains |-> None]]
    /\ index = [pin      |-> [v \in Versions |-> None],
                approved |-> [v \in Versions |-> {}],
                rec      |-> [v \in Versions |-> None],
                ev       |-> [v \in Versions |-> [t \in Toolchains |-> "none"]],
                yanked   |-> {},
                optout   |-> FALSE]
    /\ worker = [w \in Workers |-> [op |-> Idle, stale |-> FALSE]]

-----------------------------------------------------------------------------
(* Design rules. Each is a named operator so that Mutants.tla can swap in  *)
(* a plausible mistake and show that a property catches it.                *)

\* The runner checks out the pinned commit, never the tag.
RunCommit(v) == index.pin[v]

\* Permissions are read from the pinned manifest by a trusted job that does
\* not execute package code. The runner's own claim is ignored.
SeenCaps(v) == capsOf[index.pin[v]]

\* A new release is compared with the nearest lower version still on offer.
\* Yanked versions do not count.
Listed(v) == index.rec[v] # None
Baselines(v) == {u \in Versions : u < v /\ Listed(u) /\ u \notin index.yanked}
Base(v) == IF Baselines(v) = {} THEN 0
           ELSE CHOOSE u \in Baselines(v) : \A x \in Baselines(v) : x <= u
BaseCaps(v) == IF Base(v) = 0 THEN {} ELSE index.rec[Base(v)].caps

\* Added permissions need a person. A first release is compared with "none".
NeedsReview(v) == ~(SeenCaps(v) \subseteq BaseCaps(v))

\* An approval counts only for the exact commit that was reviewed.
Approved(v) == index.pin[v] \in index.approved[v]

WaitOver(v) == v \in aged

\* A push is accepted only if nobody pushed first. A job that loses the race
\* throws its work away and decides again. It never rebases and pushes.
MayPush(w) == ~worker[w].stale

-----------------------------------------------------------------------------
(* The outside world: GitHub, authors, time, Blood releases. *)

PushTag(v, c) ==
    /\ tag[v] # c
    /\ tag' = [tag EXCEPT ![v] = c]
    /\ UNCHANGED <<fixed, toolchain, aged, runs, index, worker>>

ReleaseToolchain ==
    /\ toolchain < MaxToolchain
    /\ toolchain' = toolchain + 1
    /\ UNCHANGED <<fixed, tag, aged, runs, index, worker>>

\* The clock starts at the pin, because an author can forge a tag's date.
Age(v) ==
    /\ index.pin[v] # None
    /\ v \notin aged
    /\ aged' = aged \cup {v}
    /\ UNCHANGED <<fixed, tag, toolchain, runs, index, worker>>

-----------------------------------------------------------------------------
(* Crossmatch: runs package code. No secrets and no write access, which is *)
(* why it changes only runs. Malicious code controls everything it says.   *)

Crossmatch(v) ==
    /\ index.pin[v] # None
    /\ v \notin index.yanked
    /\ ~index.optout \/ Listed(v)
    /\ runs[v][toolchain] = None
    /\ LET c == RunCommit(v) IN
       \E verdict \in Verdicts, claim \in SUBSET Caps :
          /\ c \in evil \/ claim = capsOf[c]
          /\ runs' = [runs EXCEPT ![v][toolchain] =
                        [commit |-> c, verdict |-> verdict, claim |-> claim]]
    /\ UNCHANGED <<fixed, tag, toolchain, aged, index, worker>>

-----------------------------------------------------------------------------
(* Index jobs: read the index, prepare a change, then try to push it. *)

CanPin(v) == tag[v] # None /\ index.pin[v] = None /\ ~index.optout

CanList(v) ==
    /\ index.pin[v] # None
    /\ ~Listed(v)
    /\ ~index.optout
    /\ v \notin index.yanked
    /\ runs[v][toolchain] # None
    /\ runs[v][toolchain].verdict = "pass"
    /\ WaitOver(v)
    /\ NeedsReview(v) => Approved(v)

CanRecord(v, t) ==
    /\ Listed(v)
    /\ v \notin index.yanked
    /\ runs[v][t] # None
    /\ index.ev[v][t] = "none"

Ready ==
         {[kind |-> "pin", v |-> v, commit |-> tag[v]] :
             v \in {x \in Versions : CanPin(x)}}
    \cup {[kind |-> "list", v |-> v,
           rec |-> [commit |-> index.pin[v], caps |-> SeenCaps(v), base |-> Base(v)]] :
             v \in {x \in Versions : CanList(x)}}
    \cup {[kind |-> "evidence", v |-> p[1], t |-> p[2],
           verdict |-> runs[p[1]][p[2]].verdict] :
             p \in {q \in Versions \X Toolchains : CanRecord(q[1], q[2])}}

Prepare(w) ==
    /\ worker[w].op = Idle
    /\ \E op \in Ready : worker' = [worker EXCEPT ![w] = [op |-> op, stale |-> FALSE]]
    /\ UNCHANGED <<fixed, tag, toolchain, aged, runs, index>>

Apply(op, idx) ==
    CASE op.kind = "pin"      -> [idx EXCEPT !.pin[op.v] = op.commit]
      [] op.kind = "list"     -> [idx EXCEPT !.rec[op.v] = op.rec]
      [] op.kind = "evidence" -> [idx EXCEPT !.ev[op.v][op.t] = op.verdict]

\* Every job still holding work prepared from the old index is now stale.
Outdate(ws) == [w \in Workers |->
    IF ws[w].op = Idle THEN ws[w] ELSE [ws[w] EXCEPT !.stale = TRUE]]

Push(w) ==
    /\ worker[w].op # Idle
    /\ MayPush(w)
    /\ index' = Apply(worker[w].op, index)
    /\ worker' = Outdate([worker EXCEPT ![w] = [op |-> Idle, stale |-> FALSE]])
    /\ UNCHANGED <<fixed, tag, toolchain, aged, runs>>

Discard(w) ==
    /\ worker[w].op # Idle
    /\ ~MayPush(w)
    /\ worker' = [worker EXCEPT ![w] = [op |-> Idle, stale |-> FALSE]]
    /\ UNCHANGED <<fixed, tag, toolchain, aged, runs, index>>

-----------------------------------------------------------------------------
(* People. Each of these is a merged pull request, so it is one commit. *)

\* The reviewer might open the tag page instead of the pinned commit, so the
\* approval names whichever commit they actually looked at.
Approve(v, c) ==
    /\ index.pin[v] # None
    /\ ~Listed(v)
    /\ NeedsReview(v)
    /\ c \in {index.pin[v], tag[v]}
    /\ c \notin index.approved[v]
    /\ index' = [index EXCEPT !.approved[v] = @ \cup {c}]
    /\ worker' = Outdate(worker)
    /\ UNCHANGED <<fixed, tag, toolchain, aged, runs>>

Yank(v) ==
    /\ index.pin[v] # None
    /\ v \notin index.yanked
    /\ index' = [index EXCEPT !.yanked = @ \cup {v}]
    /\ worker' = Outdate(worker)
    /\ UNCHANGED <<fixed, tag, toolchain, aged, runs>>

OptOut ==
    /\ ~index.optout
    /\ index' = [index EXCEPT !.optout = TRUE]
    /\ worker' = Outdate(worker)
    /\ UNCHANGED <<fixed, tag, toolchain, aged, runs>>

-----------------------------------------------------------------------------
Next ==
    \/ \E v \in Versions, c \in Commits : PushTag(v, c) \/ Approve(v, c)
    \/ \E v \in Versions : Age(v) \/ Crossmatch(v) \/ Yank(v)
    \/ \E w \in Workers : Prepare(w) \/ Push(w) \/ Discard(w)
    \/ ReleaseToolchain
    \/ OptOut

\* Machines and clocks keep going. Nobody is obliged to push a tag, review,
\* yank, opt out or release a compiler.
Fairness ==
    /\ \A v \in Versions : WF_vars(Age(v)) /\ WF_vars(Crossmatch(v))
    /\ \A w \in Workers : WF_vars(Prepare(w)) /\ WF_vars(Push(w)) /\ WF_vars(Discard(w))

Spec     == Init /\ [][Next]_vars
LiveSpec == Spec /\ Fairness

=============================================================================
