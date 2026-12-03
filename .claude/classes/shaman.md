# Shaman

## Metadata
- **Type**: Base Class
- **Combat Style**: Affliction
- **Difficulty**: Hard
- **Lock Affliction**: Paralysis (already in lock - no special blocker needed)

## Skills
```
Vodun: Voodoo doll manipulation for afflictions
Curses: Direct curse afflictions and debuffs
Spiritlore: Spirit binding and shamanic powers
```

## Kill Routes

### Primary Kill: Truelock (lock / group / bleed modes)
```yaml
type: affliction
summary: Stack afflictions via curse/swiftcurse/jinx faster than target can cure, then finish

prerequisites:
  - Doll is fashioned automatically on first non-group attack ("fashion doll of <target>", 028:665)
    — no separate BIND step; it takes eq, offense starts next press.

steps:
  1: "Doll auto-fashions (fashion doll of <target>)"
  2: "Stack truelock affs: asthma + anorexia + slickness + impatience + paralysis (TRUELOCK_AFFS, 028:171)"
  3: "computeStrategy → 'classlock' if class lock aff missing, else 'finish' (028:220-272)"
  4: "Finish: party callout 'pt TRUELOCK on <t> -- EXECUTE', then jinx sleep sleep (if prone/canJinx)"
  5: "  or 'curse <target> plague invoke soulscourge' (marak) / 'curse <target> plague' (028:680-694)"

required_afflictions:
  - asthma: "blocks smoking"
  - anorexia: "blocks eating"
  - slickness: "blocks applying"
  - paralysis: "blocks tree"
  - impatience: "blocks focus"

notes: "Shaman doesn't need extra lock aff - paralysis in lock is sufficient (paralysis is base lock)"
```

### Alternative Kill: Tzantza (tzantza mode, `shtz`)
```yaml
type: affliction
summary: Stack mental afflictions, then execute with the tzantza curse

steps:
  1: "tzantza_build: swiftcurse/jinx/curse mental affs until getTzantzaAffs() >= 6 (028:264-271)"
  2: "tzantza_execute: 'jinx amnesia tzantza <target>' (canJinx)"
  3: "  or 'swiftcurse <target> tzantza' (charge>1)"
  4: "  or 'curse <target> tzantza invoke soulscourge vodun bind' (marak) (028:942-955)"
```

### Alternative Kill: Bleed / Damage (bleed & damage modes)
```yaml
type: affliction+damage
summary: Haemophilia-first pressure with passive bleed (teraile) and aggressive bloodlet

steps:
  1: "bleed mode: haemophilia-first lock, teraile bleeds on each curse, bloodlet fires aggressively (028:842-904)"
  2: "damage mode: haemophilia → bloodlet → coagulation(bleed>=200)→slickness → pressure curse + soulscourge (028:909-937)"
```

## Offensive Abilities
```yaml
# Vodun
fashion:
  skill: Vodun
  balance: eq
  effect: "Create a vodun doll for target (auto on first non-group attack, no separate BIND step)"
  syntax: "fashion doll of <target>"
  notes: "Fires automatically once per new target; takes eq, offense begins next press (028:663-666)"

# Curses — three delivery methods with distinct speeds and gating
curse:
  skill: Curses
  balance: eq (~2.2s)
  effect: "Apply one curse + optional invoke bonus action; charges jinx for next balance"
  syntax: "curse <target> <curse> [invoke <ability>]"
  notes: "PRIMARY delivery. Only a regular curse charges jinx (swiftcurse does not). In group mode it goes first only with a priority invoke (see Group strategy order)"

swiftcurse:
  skill: Curses
  balance: "a swiftcursed curse ~0.8s (channel unconfirmed); the bare SWIFTCURSE charge is 2.50s of EQUILIBRIUM (wiki; ours x0.85 with the Aldar Diadem)"
  effect: "Fast single curse — filler between cooldowns. Charges: ten (wiki) + 2/4/6 from a skull pendant (swiftcurse artefact; ours sapphire, +6 = 16). Trigger 012's line gives the game's count; 011 and genrunning/004 fall back to 10 + the pendant (v4.7.494)"
  syntax: "swiftcurse <target> <curse>  (bare 'swiftcurse' recharges)"
  notes: "Gated by curseCharge > 1; does NOT charge jinx (028:740-755) -- except under the Mnemosyne boon Thrice Cursed (v4.7.386)"

jinx:
  skill: Curses
  balance: "BALANCE, 2.30s (wiki: '2.30 seconds of balance'; the Aldar Diadem does not change it)"
  effect: "Deliver TWO curses in one balance (on different cure paths)"
  syntax: "jinx <curse1> <curse2> <target>"
  notes: "Gated by ataxiaTemp.canJinx (set by trigger jinx/001_Can_Jinx, cleared on the cast line by jinx/002_Can't_Jinx), charged only by a prior regular curse"

# Curseward counter
breach:
  skill: Curses
  balance: eq
  effect: "Strip target's curseward — always top priority when present"
  syntax: "curse <target> breach"
  notes: "Fires before any other strategy when target has curseward (028:672-675). Also the fast carrier for soulrend: see Fashion burst"
```
BASE 1.00 s (kb/classes/shaman.md); ours is BASE x ataxia_eqFactor (about 0.85 s, kb/mechanics/balance-and-queueing.md "Our speed factors"); Zax printed Bal Spent 0.9 s (ANOTHER PLAYER).

## Fashion burst (breach + soulrend)
`curse <t> breach invoke soulrend` (maligus bound). Breach is the fast curse (1.00 s BASE, about 0.85 s ours), charges jinx, and the rend adds doll fashions. Sources, all ANOTHER PLAYER and unconfirmed by our logs: the tip `kb/raw/players/shaman-breach-soulrend-2026-11-14.txt` and Zax's log `kb/combat/fights/2026-11-14_zax_shaman-vs-nikolais_breach-soulrend_mtfwoA4F.md`.
- **Window:** target has manaleech + asthma (asthma stops smoking, so manaleech stays). Paralysis is a bonus (blocks tree), not required: it was not up at any of Zax's five rends. The tip says two rends fit between their eats, about 10 fashions each (the maintainer: manaleech gives 10, two between eats = 20).
- **Fashions per rend** in the log: 13 at target mana 60-61% and 59%, 10 at 73-75%. Lower target mana gives more.
- **Manual tactic (not coded):** watch their mana near 86% (about 1% above their mana-sip threshold) and slam breach soulrends. The target's mana comes only from VODUN STATUS.
- **Code:** `shamanOffense.canBreachRend()` (028:857) gates it: maligus bound, a doll on this target (`holdsDollOfTarget`, 028:853: never in group mode), manaleech + asthma. Called at the group strategy's step 1 when the priority invoke is soulrend (028:1068; reached only when the mode is not group), and before the normal curse + invoke at the lock slot (028:1185) and the bleed slot (028:1266). Curseward (plain `curse <t> breach`) and a charged jinx still come first. Test: `src_new/tests/test_shaman_breach_rend.lua`.
- **Not confirmed live:** the server accepting it for us, our balance, our fashion counts. Record them from the 007_Soulrend echo.

## Modes
Offense is mode-driven; `setMode` selects, `computeStrategy` derives the strategy each balance (028:1118-1128, 220-272).

| Mode | Alias | Purpose |
|------|-------|---------|
| group | `shgroup` | Reactive gap-filling for group truelock (swiftcurse-first, except a ready priority invoke: see Group strategy order) |
| lock | `shlock` | Solo lock progression with invoke support (curse→jinx→swift cycle) |
| bleed | `shbleed` | Haemophilia-first lock, teraile passive bleed + aggressive bloodlet |
| damage | `shdmg` | Pure haemophilia/bleed damage pressure |
| tzantza | `shtz` | Mental-aff stack → tzantza execute |

Utility aliases: `shstatus` (status), `shreset` (reset to group), `shspirits` (spirit-binding guide) (028:1211-1268).

### Group strategy order (the maintainer's rule, 2026-11-29)
`buildAttack`, `strategy == "group"` (028:1048). Before this, swiftcurse (charge > 1) and the bare recharge (charge <= 1) took every round with a numeric `curseCharge`, so group mode sent no invoke and never charged jinx.
1. **Regular curse + priority invoke** (028:1063) when `selectPriorityInvoke` (028:942) returns one: soulrend only with a doll of this target (`holdsDollOfTarget`; never in group mode, which fashions no doll), else coagulation when `coagulationReady` (028:870). Bloodlet never counts. A ready coagulation is not hidden by a doll-less soulrend (`selectInvoke` still puts soulrend first for the other strategies). The curse charges jinx.
2. **Jinx** when charged and a partner curse exists (028:1078). Above swiftcurse, so the charge step 1 built is spent at once; a charge left over from lock mode is also spent first now (before, swiftcurse went first).
3. **Swiftcurse** while `curseCharge > 1` (028:1086).
4. **Bare swiftcurse** recharge at `curseCharge <= 1` (028:1094).
5. **Regular curse + `selectInvoke`** only when `curseCharge` is nil (028:1101), as before.

No repeat: the jinx's cast line clears its charge, and step 1 returns only when coagulation's cooldown flag (`ataxiaTemp.coagulate`, triggers shaman/006 and 007) clears. Tests: `src_new/tests/test_shaman_group_invoke.lua`; records in `src_new/tests/test_decision_log_stage4b_apo_sham_dw.lua`. Not seen live.

## Invoke Abilities (bonus action on a curse)
Selected by `selectInvoke` priority (028:883); the group strategy uses `selectPriorityInvoke` (028:942) instead (see Group strategy order). Each requires a bound combat spirit.
```yaml
bloodlet:    { spirit: teraile, effect: "haemophilia + start bleeding",  syntax: "invoke bloodlet <target>" }
coagulation: { spirit: aspar,   effect: "convert bleed into an affliction (the game accepted it at bleed 120, Mystor's log 2026-10-11; our offense gates on 200)", syntax: "invoke coagulation <aff>" }
relapse:     { spirit: syvis,   effect: "force aff to relapse after cure (paralysis is #1 target; skipped vs tree)", syntax: "invoke relapse <aff>" }
soulscourge: { spirit: marak,   effect: "mana damage", syntax: "invoke soulscourge" }
soulrend:    { spirit: maligus, effect: "adds doll FASHIONS (not mana damage; ABADMIN #1932, kb/raw/abadmin/spiritlore_maligus_1932.txt; our trigger 007_Soulrend counts them). Modifiers manaleech > confusion > shyness > paranoia > dementia; a masked modifier is 33% weaker except manaleech; the rend happens before the curse aff lands. Gated here on manaleech/confusion/shyness/paranoia/dementia. NO cooldown flag: the ABADMIN 'Cooldown: 2.00 seconds of balance' is its balance cost, so canSoulrend is true every round its gate is met. Works through the doll link (our 007_Soulrend line: 'Focusing upon the link between your doll and ...'). UNCONFIRMED: whether the game accepts a curse + soulrend when we hold no doll of the target (group mode fashions none)", syntax: "invoke soulrend" }
```

## Spiritlore — Required Combat Spirit Profile
```yaml
# Spirits are NOT commanded to attack; they enable the invoke bonus actions above.
# Managed via 'sp create combat binds ...' / 'sp combat'; queried with shaman.spiritisbound().
# On startup the offense warns if any required binding is missing (028:1076-1091).
required_bindings: [marak, teraile, aspar, syvis, maligus]
create: "sp create combat binds marak teraile aspar syvis maligus attunes marak teraile maligus tether anthius"
load:   "sp combat"
guide:  "shspirits"   # prints the profile + current bound/missing state (028:1240-1268)
```

### The stored second set: SLACKEN and ENKINDLE (record 3281, classlead #134, live)
Source: `kb/raw/abadmin/spiritlore_enkindle_3281.txt`. For a Shaman who hunts and is attacked.
- **Store:** `SPIRIT SLACKEN <spirit>` in communion makes a bond dormant; it keeps its attunement. Five slackened bonds fit beside five active ones, never of the same spirit.
- **Swap:** `SPIRIT ENKINDLE` (BASE 3.60 s of equilibrium, 500 mana, 200 willpower; needs balance, equilibrium and standing) cuts all active bonds and makes the slackened ones active.
- **The two limits:** after **five minutes ALL bonds break**, and there is **no communion for five more minutes**. Win or leave inside the five minutes: an attacker who lives longer meets a Shaman without spirits.
- **Ours (`shaman_system/003`), only when typed:** load the combat set (`sp combat`: bound and attuned), then `sp slacken combat <hunting profile>` (a profile name can hold `_`): one communion that slackens the combat set and binds the hunting set. The two profiles must share no spirit. `sp enkindle` swaps, and reads `spirit bindings` 8 s later. When a player attacks us and a set is stored, one box names `sp enkindle`.
- **Held:** `sp enkindle` without a set stored this session, and a second one: both would only cut the active bonds. `spirit enkindle` itself always goes out.
- **Open (nobody in our logs used it):** the rows of SLACKEN and ENKINDLE, what SLACKEN costs, and how SPIRIT BINDINGS lists a slackened bond. If it lists one like an active bond, our tables count it as bound.

## Passive Cures
```yaml
# Shaman has no notable passive cures
# They rely on standard curing
```

## Limb Strategy
```yaml
enabled: false
notes: "Shaman offense is pure affliction/lock/bleed — no limb-damage logic exists in the code (028)."
```

## Bashing (PvE)
```yaml
# ataxiaBasher_shamanBashing (002_Class_Bashing.lua:4193-4258)
bash_type: swiftcurse   # default; set via `aconfig bashtype <type>` (shaman.spiritlore.bashType)
curse_used: bleed
rotation:
  - "hp < 60%: 'stand;wield shield;invoke regeneration' (self-heal)"
  - "swiftcurse + Thrice Cursed boon (v4.7.386) with a jinx charge banked: 'stand;wield shield;jinx bleed bleed <target>'"
  - "swiftcurse (charge>1): 'swiftcurse <target> bleed'; else recharge with bare 'swiftcurse'"
  - "arius bashType (arius bound): 'invoke roar <target>'"
  - "else canJinx: 'jinx bleed bleed <target>'; else 'curse <target> bleed'"
thrice_cursed: |
  Mnemosyne boon (mnemThriceCursed, v4.7.386): "Your swiftcurses now build jinx charges, and your jinxes
  deal one extra bleed curse when used." User: "swiftcurse target, get jinx charge, then jinx target to
  use jinx charge and then swiftcurse". ataxiaBasher_shamanThriceJinx spends the charge jinx/001 latches
  (canJinx) on the next round; jinx/002 spends it. A charge still unspent THRICE_JINX_STALE (6s) after the
  FIRST send is dropped, so a jinx refused with an uncaptured line cannot stop the swiftcurse rotation.
  v4.7.387: jinx/001 is start-of-line (the live line may have no full stop), and in the tower, as a
  Shaman on the swiftcurse bashtype, the charge line itself re-latches mnemThriceCursed -- only the
  boon lets a swiftcurse build a charge.
highlight: |
  v4.7.388: highlighting/071 paints our swiftcurse ("You point an imperious finger at ...") and jinx
  ("Summoning your malign power, you direct a twin assault of the curses ...") bold chartreuse. A
  wrapped first row (no closing full stop) paints the next row too, via tempLineTrigger -- the jinx
  ends with the denizen's name, so its tail has nothing fixed to anchor a pattern on.
battlerage:
  - "invoke korkma <3rd target>: crowd-control on 3+ mobs (001_Bashing_Functions.lua:2079-2081)"
```

## Fighting Against This Class
```yaml
priority_cures:
  - asthma: "Restore smoking ability"
  - slickness: "Restore salve application"
  - anorexia: "Restore eating ability"
  - paralysis: "Restore tree usage"
  - impatience: "Restore focus ability"

dangerous_abilities:
  - vodun_doll: "Remote affliction application"
  - swiftcurse: "Fast 0.8s curse stacking (gated by curse charges)"
  - jinx: "Two afflictions in one balance"
  - relapse: "Forces a cured aff (usually paralysis) to return"
  - bloodlet_bleed: "Haemophilia + accumulating bleed (teraile), coagulated into affs"

avoid:
  - "Letting them get your hair/blood for doll"
  - "Letting curse stacks accumulate"
  - "Ignoring spirits"

recommended_strategy: |
  Destroy or steal their vodun doll if possible.
  Don't give them hair/blood for binding.
  Prioritize curing lock afflictions.
  Track their curse applications.
  Kill bound spirits if they're doing significant damage.
  Keep rebounding up to slow curse application.
```

## Implementation Notes
```
Triggers to watch for:
- "fashions a small doll" - they created a doll (auto-fashioned; no separate bind step)
- Curse / swiftcurse / jinx affliction messages
- Bleed accumulation (haemophilia + teraile passive bleed)

GMCP considerations:
- Track gmcp.Char.Afflictions for current affs
- No direct GMCP for doll status
- Track curse applications via messages

Edge cases:
- Doll must be fashioned and bound to work
- Hair/blood can be obtained various ways
- Some curses have cooldowns
- Spirits have limited duration
- Doll can be destroyed or stolen
- Binding persists until doll destroyed
```
