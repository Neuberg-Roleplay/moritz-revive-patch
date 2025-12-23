Config = {
    Debug = true,
    LogPrefix = "[nbrp_revive_invfix]",

    -- Detect unconscious/dead changes via gameEventTriggered (damage event)
    UseGameEvent = true,

    -- Run a guaranteed "alive sync" when visn_are revives (keeps phone behavior intact)
    SyncOnReset = true,

    -- Delay after resetHealthBuffer to avoid racing visn_are internal revive logic
    ResetDelayMs = 150,
}

return Config
