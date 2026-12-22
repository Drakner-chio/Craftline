# Profession cooldowns (Craftline 0.3.8)

Stored in `CraftlineDB.cds` (account-wide SavedVariables file `Craftline.lua`).

```lua
CraftlineDB.cds["Drakner-Realm"] = {
  acc = "abc12345",        -- account id (CraftlineDB.account); other accounts' entries come from the group
  u   = 1766400000,        -- version (server time, always increasing)
  e = {
    s17187 = {             -- "s<spellID>" = recipe, "i<itemID>" = item with a use cooldown (Salt Shaker 15846)
      r    = 1766572800,   -- ready at (server time, unix seconds); 0 = ready, never seen cooling down
      d    = 172800,       -- full cooldown in seconds (may be missing)
      prof = "alchemy",    -- profession key (same keys as chars[*].profs)
      n    = "Transmutieren: Arkanit",  -- name in the client language (CraftlineDB.locale)
      rk   = "i12360",     -- shop key of what it makes (CraftlineDB.recipes / items)
      told = 1766572800,   -- the r the player was told about in the game (local only)
    },
  },
}
```

- Only cooldowns of one hour or more. Read from the game: professions window
  (`C_TradeSkillUI.GetRecipeCooldown`, `GetSpellBaseCooldown`), spell cooldowns after a cast and at login,
  item cooldowns (`C_Container.GetItemCooldown`).
- Recipes that share one cooldown (transmutes) are separate entries with the same `r` and `d`;
  Craftline shows them as one (same `prof`, same `d`, `r` within 2 minutes, or all ready).
- `r` only moves later unless the game says so for sure (open window, a cast), so a cooldown the
  game forgets after a login never counts as ready too early.
- Ready = `r <= now`. Entries with `r == 0` were never seen on cooldown – nothing to announce.
- Group sync: message `Y^1^acc^u^char~key~r~d~prof~rk;…` (newest `u` per account wins).
