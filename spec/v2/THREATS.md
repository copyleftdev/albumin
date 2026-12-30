# Albumin threat model

Covers the registry and author workflow as built, and signed results (v2), which are designed but not built. GitHub facts were checked against its docs and live records on 2026-12-30. Items marked *unconfirmed* were not.

## What we protect

1. **Users**: they install the commit that was reviewed and tested, with the permissions they were told about.
2. **Authors**: running our workflow never costs them their secrets, repository or accounts.
3. **The record**: nobody can quietly change what Albumin said in the past.

## Who we trust

| Party | Trusted for | Not trusted for |
|---|---|---|
| GitHub | Running hosted jobs as written, signing certificates, repository IDs | |
| Blood's installer and compiler | Building, and reporting permissions | |
| Albumin maintainers | Reviews, merges, the workflow | One careless person: see R1 |
| Package authors | Nothing | Verdicts, permissions, tags, dates, completeness |
| Package code and its dependencies | Nothing | Anything it prints, writes or returns |

## The idea that keeps this safe

**An author's result can only ever say "the tests passed", and that was never proof of much.** An author who wants a green result can simply write weak tests. So a forged pass gains them little, as long as everything that protects users is worked out by the registry: the pin, the permissions, the 72-hour wait, the review and the comparison with the last version. None of these may ever be read from an author's result.

## Threats

*Model* names the mutant or promise in this folder that covers the threat.

### Against the registry

| | Threat | Answer | Model |
|---|---|---|---|
| T1 | **Name takeover.** An owner deletes or renames a repository and a stranger registers the same `owner/repo`, then pushes a new version | Store GitHub's repository ID when a package is added. Read the tags, *then* check the ID. **Built** | trust the repo name |
| T2 | Stolen author account. The ID stays the same | 72-hour wait, review of added permissions, yank. A theft nobody notices that adds no permission gets through | no waiting period, no review |
| T3 | Tag moved after testing or review | Pin once. Approvals and evidence name a commit | approve by version |
| T4 | Author signs a "pass" with their own workflow | Accept only our workflow, at a commit we list (`--signer-workflow`, `--signer-digest`) | any signer |
| T5 | Author signs on a machine they control | `--deny-self-hosted-runners` | self-hosted runner |
| T6 | Result signed in a fork or another repository | The certificate's repository ID must match the index | signed in another repo |
| T7 | Result reused for another commit | The certificate's source commit must equal the pin (`--source-digest`). The workflow takes no commit as input | signed for another commit |
| T8 | Author states lower permissions than the package needs | Never read permissions from a result | author states permissions |
| T9 | Author hides failures, or deletes signed results (GitHub allows it) | Silence means "untested" and the registry tests it. Accepted results are copied into the index | leave testing to authors |
| T10 | Signed pass that is not true | The registry's own result wins, and spot checks are unannounced. Not prevented, see R2 | any pass is enough |
| T11 | Jobs race, or a job undoes a yank | A rejected push starts again and never rebases | rebase and push |
| T12 | Pull request rewrites the index or weakens the check | `albumin verify`, built from the base branch | none, covered by tests |
| T13 | Flooding with repositories or tags | At most 5 pins per package per run and 50 tests per run. Many small repositories can still crowd the queue, and GitHub's topic search returns at most 1,000, so a flood of fake topics could hide real packages. They can still be added by pull request | not modelled |

### Against authors who use the workflow

This is the new risk. Once many repositories call our workflow, **we become a target worth attacking**.

| | Threat | Answer |
|---|---|---|
| A1 | Someone takes over the Albumin repository and changes the workflow everyone calls | Authors pin a full commit, not `@v1`. No secrets are asked for, and the docs warn against `secrets: inherit`. The workflow asks for as little permission as it can |
| A2 | A package's malicious dependency uses the author's GitHub token | The job that runs package code has `permissions: {}` and no secrets. Signing is a separate job that never runs package code |
| A3 | Test code leaves something behind for the signing job | No shared cache, artifact or workspace. The signing job reads only whether the test job succeeded |
| A7 | **Cache poisoning.** Test code on the main branch plants a file in the author's build cache, and a release workflow with more rights restores it. `permissions: {}` does not stop this | `cache-mode: none` on every job. Found in the first trial on GitHub |
| A4 | Pull requests from forks run with the author's rights | Use `pull_request`, never `pull_request_target` |
| A5 | An action we depend on is compromised | Only GitHub's own actions, each pinned to a commit |
| A6 | Blood's install script is replaced | The install script is not used. The archive's hash must match `.github/toolchains`. **Built** |

### Against users

| | Threat | Answer |
|---|---|---|
| U1 | A pass is read as "safe" | Never show a badge that says so. Say what passed, on which Blood, when, and **who ran it** |
| U2 | A listed release turns out to be malicious | Yank. This does not reach people who already installed it. A later action for users could warn them |
| U3 | A dependency changes underneath a listed package | Not solved. Blood pins what a package's own lock names, but the user's project resolves its own versions |

## Risks that remain

- **R1. Maintainers.** Anyone who can push to the default branch or merge a workflow change controls the registry. Needs two people on reviews and hardware keys, which code cannot provide.
- **R2. False signed passes.** The certificate proves where the *signing* job ran, not where the *test* job ran. An author may be able to catch the test job with their own machine carrying the same label (*unconfirmed*). They can also just write weak tests, so we treat every signed verdict as a claim.
- **R3. Revoking our workflow** stops its results counting and triggers new tests, but releases already listed on its word stay listed until someone yanks them.
- **R4. GitHub's terms** allow hosted runners only for work related to the repository's own project. Authors testing their own code clearly fits. A registry testing thousands of strangers' packages is less clear, and is worth asking GitHub about before growing.

## What this means for the plan

Signing brings A1 to A3 and T4 to T7, and today it buys little. The 72-hour wait leaves room for about 3,600 registry tests per wait, so the registry can test everything itself for a long time.

1. **Done:** T1 and A6 are closed in the registry.
2. **Done:** the author workflow (`crossmatch.yml`) exists **without signing**. It needs no permissions at all, so taking over Albumin would gain an attacker very little. It gives authors test results and "this release adds network access".
3. **When the registry's queue fills up, or R4 requires it:** add signing. It is already modelled here.
