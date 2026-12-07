# Root causes: the bash round as one server alias (stage A), 2026-12-07

For the next refresh of the checklists. The change was the vNEXT alias entry of `CHANGELOG.md` (commit d09662d2: the
basher's round as `setalias lvbash` plus `queue add free lvbash`, behind `aconfig bashround alias`). A tier 1 review read
the committed change before the push. One HIGH fault was corrected in the working tree of `lv-alias-round`, with the
three MEDIUM and LOW findings of the same review (see the review fixes in the vNEXT entry of `CHANGELOG.md`).

| # | Severity | What was wrong | Why it was missed | What prevents it now |
|---|---|---|---|---|
| 1 | HIGH | ataxiaBasher_bashTargetChanged sent `clearqueue all` on a target change within 6 s of a held command naming the target; riders in the alias body are held nearly every swing, so a mob's death deleted a queued shield, prone stand, a pull's step out, a phial or DIAGNOSE. | The logic was copied from the PvP round shim (ataxia_roundTargetChanged), which never runs while bashing, so it never met the basher's queued non-attack actions; the test asserted the clear as wanted. | Fixed by deleting the clear; the test now asserts a queued shield and lvmove survive a target change. |
