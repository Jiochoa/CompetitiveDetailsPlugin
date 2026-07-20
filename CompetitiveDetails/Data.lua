-- ============================================================================
-- CompetitiveDetails benchmark data
--
-- THIS FILE IS SAMPLE DATA so the addon has something to show out of the box.
-- Run  updater/update_benchmarks.py  to overwrite it with real numbers from
-- the Warcraft Logs API. The game only reads this file on startup or /reload.
--
-- Structure:
--   data[challengeMapID].specs[specID][keyLevel] = { top = <best dps>, avg100 = <avg of top 100> }
--   keyLevel 0 means "overall / any key level".
-- ============================================================================

CompetitiveDetails_Benchmarks = {
    generatedAt = "2026-07-19",
    source = "SAMPLE DATA - run updater/update_benchmarks.py for real numbers",
    sample = true,

    data = {
        [401] = { -- The Azure Vault
            name = "The Azure Vault",
            specs = {
                -- Mage
                [62]   = { [0] = { top = 2450000, avg100 = 2180000 } }, -- Arcane
                [63]   = { [0] = { top = 2380000, avg100 = 2120000 } }, -- Fire
                [64]   = { [0] = { top = 2510000, avg100 = 2240000 } }, -- Frost
                -- Warrior
                [71]   = { [0] = { top = 2350000, avg100 = 2090000 } }, -- Arms
                [72]   = { [0] = { top = 2420000, avg100 = 2150000 } }, -- Fury
                [73]   = { [0] = { top = 1450000, avg100 = 1280000 } }, -- Protection
                -- Paladin
                [65]   = { [0] = { top = 520000,  avg100 = 430000  } }, -- Holy
                [66]   = { [0] = { top = 1520000, avg100 = 1340000 } }, -- Protection
                [70]   = { [0] = { top = 2400000, avg100 = 2130000 } }, -- Retribution
                -- Hunter
                [253]  = { [0] = { top = 2360000, avg100 = 2100000 } }, -- Beast Mastery
                [254]  = { [0] = { top = 2440000, avg100 = 2170000 } }, -- Marksmanship
                [255]  = { [0] = { top = 2280000, avg100 = 2020000 } }, -- Survival
                -- Rogue
                [259]  = { [0] = { top = 2300000, avg100 = 2040000 } }, -- Assassination
                [260]  = { [0] = { top = 2340000, avg100 = 2080000 } }, -- Outlaw
                [261]  = { [0] = { top = 2390000, avg100 = 2120000 } }, -- Subtlety
                -- Priest
                [256]  = { [0] = { top = 680000,  avg100 = 560000  } }, -- Discipline
                [257]  = { [0] = { top = 470000,  avg100 = 390000  } }, -- Holy
                [258]  = { [0] = { top = 2410000, avg100 = 2140000 } }, -- Shadow
                -- Death Knight
                [250]  = { [0] = { top = 1480000, avg100 = 1310000 } }, -- Blood
                [251]  = { [0] = { top = 2370000, avg100 = 2110000 } }, -- Frost
                [252]  = { [0] = { top = 2460000, avg100 = 2190000 } }, -- Unholy
                -- Shaman
                [262]  = { [0] = { top = 2430000, avg100 = 2160000 } }, -- Elemental
                [263]  = { [0] = { top = 2400000, avg100 = 2130000 } }, -- Enhancement
                [264]  = { [0] = { top = 490000,  avg100 = 410000  } }, -- Restoration
                -- Warlock
                [265]  = { [0] = { top = 2320000, avg100 = 2060000 } }, -- Affliction
                [266]  = { [0] = { top = 2470000, avg100 = 2200000 } }, -- Demonology
                [267]  = { [0] = { top = 2440000, avg100 = 2170000 } }, -- Destruction
                -- Monk
                [268]  = { [0] = { top = 1510000, avg100 = 1330000 } }, -- Brewmaster
                [269]  = { [0] = { top = 2410000, avg100 = 2140000 } }, -- Windwalker
                [270]  = { [0] = { top = 460000,  avg100 = 380000  } }, -- Mistweaver
                -- Druid
                [102]  = { [0] = { top = 2390000, avg100 = 2120000 } }, -- Balance
                [103]  = { [0] = { top = 2310000, avg100 = 2050000 } }, -- Feral
                [104]  = { [0] = { top = 1460000, avg100 = 1290000 } }, -- Guardian
                [105]  = { [0] = { top = 480000,  avg100 = 400000  } }, -- Restoration
                -- Demon Hunter
                [577]  = { [0] = { top = 2480000, avg100 = 2210000 } }, -- Havoc
                [581]  = { [0] = { top = 1540000, avg100 = 1360000 } }, -- Vengeance
                -- Evoker
                [1467] = { [0] = { top = 2420000, avg100 = 2150000 } }, -- Devastation
                [1468] = { [0] = { top = 500000,  avg100 = 420000  } }, -- Preservation
                [1473] = { [0] = { top = 1850000, avg100 = 1640000 } }, -- Augmentation
            },
        },
    },
}
