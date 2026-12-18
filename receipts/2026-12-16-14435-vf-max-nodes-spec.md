# Issue #14435: VF_MAX_NODES — raise limit from 16 or add sub-graphs (t27f)

## Problem
The visual factory contract caps `VF_MAX_NODES` at 16, limiting the size of
visual factory graphs. When sub-graphs exceed this limit, compilation fails
with `node limit exceeded` or the factory silently truncates.

## Current limit
`VF_MAX_NODES = 16` defined in `t27f/visual_factory_contract.t27` (or the
equivalent constant in the front-end parser). The assert/check in
`ui_targets.t27` enforces this limit at type-check time.

## Proposed change
Option A: Raise `VF_MAX_NODES` from 16 to 64 (or higher, e.g. 256).
Option B: Replace the hard limit with a sub-graph decomposition mechanism:
  - Automatically split large factories into sub-graphs below the threshold
  - Wire sub-graph connections via explicit interface ports
  - Preserve type correctness across the decomposition boundary

## Recommended: Option A first (simpler, no semantic change)
Update the constant and recompile. No type-checker changes needed if the
underlying data structures already support 64+ nodes (arrays, vectors, etc.
are typically dynamically sized). The assert in ui_targets.t27 would need
its numeric literal updated.

## Verification (without build)
Manual inspection: confirm that `ui_targets.t27` assert limit is the only
thing blocking larger factories. Check that no fixed-size `[u64; 16]` or
`[u64; 16]` arrays exist in the type checker that would need widening.

## Owner decision
Which option: A (raise limit) or B (sub-graph decomposition)? The t27f spec
maintainer should decide based on expected factory graph sizes in production.

---
Labels to add: `t27f`, `spec`
Milestone: backlog
