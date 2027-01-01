# KillCount

> [!IMPORTANT]
> **Requirements**
> - **Client:** **VanaCore** only — a native VanaCore addon (`VanaCore\addons\vanacore\KillCount`, `/addon load KillCount`). Does not run on Ashita or Windower.
> - **Server:** **XI: Forever Offline** (FOXI), with the World monitor kill log active (`server\modules\custom\late\world_monitor\kill_log.lua`) for the all-kills ledger and NM counts. Without it the Kills tab shows an error and the live FoV/GoV, RoE and Hunt Registry trackers still work; those need the server's FoV/GoV, Records of Eminence and Hunt Registry support.

Records the kill counts that matter in one VanaCore window and a small selectable on-screen widget.

- **All kills**: reads the server's `server/log/kill_log.jsonl` (the World monitor kill log) for the current character, so every party-credited monster is counted. Keeps all-time totals, today, current session, per-zone and per-monster counts.
- **FoV / GoV**: live Fields of Valor / Grounds of Valor training regime progress (page text + action messages 558 / 559 / 643).
- **RoE**: live Records of Eminence active objectives and progress (packets 0x111 / 0x112).
- **Hunt Registry**: live accepted hunt, target defeated, and turn-in status.
- **NMs**: today's and session's notorious-monster kills, from the same kill ledger.

Only the current character is counted. Counts persist per character; training regimes, RoE and Hunt Registry are live only (no past runs are stored).

## Install

Copy the `KillCount` folder into `VanaCore\addons\vanacore\KillCount`, then:

```text
/addon load KillCount
```

Add `/addon load KillCount` to your VanaCore boot script to keep it loaded.

## Credits

Built for XI: Forever Offline / VanaCore. Uses the World monitor kill ledger and live FoV/GoV, RoE and Hunt Registry packets. FoV/GoV family tables come from AMANTracker (MIT); RoE names/goals come from the game-data table ChadcoreMenu uses. Licensed under the MIT License; see `LICENSE`.

## Commands

- `/kc` or `/killcount` — show or hide the window
- `/kc on` / `/kc off` — same
- `/kc hud` — toggle the on-screen widget (or `/kc hud on|off`)
- `/kc stats` — print a summary in chat
- `/kc reset` — clear this character's counts
- `/kc widget <name>` — toggle a widget line (`session,today,total,zone,last,nm,regime,roe,hunt`)

The window has check boxes for the widget: choose which lines appear, or turn the whole widget off. Drag the widget by its background to move it.

Settings: `settings\addons\KillCount\settings.json`
Counts: `settings\addons\KillCount\<Character>\counts.json`

The FoV/GoV family tables come from AMANTracker (MIT); the RoE names/goals come from the game-data table ChadcoreMenu uses.

Requires the server's World monitor `kill_log.lua` (`server/modules/custom/late/world_monitor/kill_log.lua`) to be active for the all-kills ledger. If the log is unavailable the Kills tab shows the error and the other live trackers still work.
