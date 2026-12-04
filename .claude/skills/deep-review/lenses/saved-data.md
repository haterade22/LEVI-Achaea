# Checklist: saved data, other players, and the cost in the client

1. **Where does the value live?** `ataxia` and `ataxiaBasher` are written to disk. A belief of this session, an id of a timer, trigger or
   handler, and a "busy" flag belong on `ataxiaTemp`; a window belongs on an unsaved table. Ask what the value says after a restart in the
   worst moment. (v4.7.336: a saved "busy" flag blocked the tracker for nine runs, with 711 requests in the file.)
2. **A profile from an older version.** The field is nil, or it has the old form. A changed default reaches new installs only; an old save
   needs a backfill or one migration, and it must run before the first reader. (v4.7.348: a default list that ran only when the list was nil.)
3. **How often, and how much?** Who calls the save, how many times for one action of the player, and how large is the file after a year?
   Never once for each row of a list, never on the prompt. (v4.7.596: 75 rows, 75 saves of the whole profile, and Mudlet stood still.)
4. **A damaged, empty or missing file** is not "no data": it must not overwrite the good copy. With two copies, which one wins, and can the
   older one come back? (v4.7.596: the copy in the settings file put back an old run number at each start.)
5. **Load order and reload.** A script runs at the start of Mudlet, before login, GMCP and the scripts after it; and again at a reimport, in
   the middle of a fight, with the old globals still there. What is then nil, doubled or lost? `tools/check_load.py` finds an error at
   load, not a wrong value.
6. **Another player.** Nothing that belongs to the maintainer reaches everyone: an item id, a name, a city, an artefact, a weapon, a path,
   a setting that is right for one character. What does the code do for a player without the item? (v4.7.573: each round was a list of
   refused wields.) A new or renamed command also changes its lesson (`.claude/projects/tutorial/README.md`).
7. **A setting has a reader on each path,** its "off" stops all of them, and the text that offers it names a command that exists.
   (v4.7.472: `raid mindnet` promised a switch that no code read.)
8. **The cost for each row, prompt and GMCP event.** Count the calls in a fight with ten people and in a room with 40 items. Work above the
   first cheap exit is paid always. A window, a label or a table that grows with time has a limit.
9. **One fault costs one row.** A fault in a recorder or a window does not stop it for the session, and never reaches the fight. The order
   function of a `table.sort` is strict for equal rows too. (v4.7.580: one bad order function, and nine ripples without data.)
10. **What leaves the computer:** a request to the tracker, a party line, a file that others read. Who switched it on?

OUTPUT: each value as writer, file, reader, with CONNECTED or GAP; then each finding as `path:line`, the quoted line, the player or the old
profile that meets it, severity, the smallest correction, and the test with that old profile.
