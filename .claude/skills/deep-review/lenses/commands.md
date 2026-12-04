# Checklist: what we send, what it costs, and what answers

List every command that the change sends, builds or lets through: the exact text, how it leaves (`send`, a queue entry, an alias), the
balance it takes, what it deletes. Then judge each one.

1. **A source for the command and its cost.** Order of proof: a capture in `kb/raw/`, the player's word, the game's record (ABADMIN) in
   `kb/classes/`, then AB text and wiki. Quote it. A recorded cost is a base cost; our equilibrium is shorter (`ataxia_eqFactor`).
   (v4.7.360: `enact roth`, the name of a boon, never healed anyone. v4.7.354: gravehands takes balance, we planned equilibrium.)
2. **What makes it legal at that moment:** standing, arms, the weapon in hand, the mount, the target in the room, the class. Which line
   establishes it? (v4.7.503: a flay without the whip. v4.7.499: both arms broken.)
3. **Who reads the answers?** Name the line of success, every wording of the refusal, and what happens with no answer. Does one of our own
   gags delete the row? (v4.7.575: "not by your side" had no reader, and 710 refusals followed in 12 minutes.)
4. **Each repeat has an end that the repeat itself cannot move:** a retry, a hold, a latch, a wait. Say the worst case in seconds and what
   we do after it. (v4.7.321: 52 s on the ground with every attack held.)
5. **What it deletes.** `queue addclearfull` empties the whole queue, `queue addclear <type>` that type, `cq all` everything. Who can have
   an entry there: the shield, a stand, the escape, a lock-breaker? Mudlet splits `;` before it sends, so only the first part is queued.
   (v4.7.490: each round deleted the last stand's shield. v4.7.448: a DIAGNOSE deleted the escape. Each was a death.)
6. **Two spenders of one balance in a round.** Which goes first, and is the second refused? "Free" needs a source. While an escape waits,
   nothing spends equilibrium: `ataxia_escapeOwnsEq`. (v4.7.553: four riders that were "free" each delayed the swing.)
7. **Every sender.** A rule about a command holds for each place that sends it: class rounds, the basher, triggers, aliases, timers. Search
   the command and count the places with and without the rule. Is there one gate that all pass, as the send wrapper in
   `031_Traits.lua`? (v4.7.554: 16 sites. v4.7.543: nine senders spent the escape's equilibrium, two deaths.)
8. **Every route to the harm.** For a rule with "never", "only" or "one": write the harm as one send, list the routes to it, find the route
   without the guard. Does the new route copy a guard that its neighbours all have?
9. **A limit that refuses the rescue.** For each cap, cooldown, hold and safety rule: in which state does it refuse the action that saves
   us, and what lifts it then? (v4.7.514: "we already left one room" at a blow larger than our health.)
10. **The right player, class and mode.** An alias or a trigger of one class checks the class; a party call passes
    `ataxia_partyCallAllowed`; nothing attacks, flees or spends an item that a switch has turned off. (v4.7.485: two `srd` aliases fired.)
11. **We say why we do nothing.** Each guard that drops or delays an action gives its reason once, not at each prompt.

OUTPUT: the list of commands; then each finding as `path:line`, the quoted line, the source for the game's side (`kb/` path) or UNVERIFIED
with the capture that would settle it, the sequence in seconds that goes wrong, severity, the smallest correction, and the test.
