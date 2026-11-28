local atm = function(a, b, c, d, e, f, g, h, i, j, k, l)
    return {
        tl = vec3(a, b, c), tr = vec3(d, e, f),
        bl = vec3(g, h, i), br = vec3(j, k, l),
    }
end

Config = {
    Brand = 'FLEECA',
    WelcomeBonus = 250,
    MaxSharedAccounts = 3,
    MaxAmount = 10000000,
    HistoryLimit = 100,
    InteractDistance = 1.8,

    QuickAmounts = {
        bank = { 1000, 5000, 10000 },
        atm = { 100, 500, 1000, 5000 },
    },

    RewardTiers = {
        { name = 'Bronze', volume = 0, atmLimit = 50000 },
        { name = 'Silver', volume = 25000, atmLimit = 75000 },
        { name = 'Gold', volume = 100000, atmLimit = 100000 },
        { name = 'Platinum', volume = 250000, atmLimit = 150000 },
    },

    Paychecks = { enabled = true, intervalMinutes = 15, offDutyMultiplier = 0.5 },
    Bills = { payIssuerSociety = false },
    Blip = { sprite = 108, colour = 2, scale = 0.7 },
    AtmCamera = { fov = 40.0, fill = 0.74, easeIn = 900, easeOut = 700 },

    Banks = {
        { label = 'Fleeca Bank', coords = vec3(149.02, -1040.2, 29.37) },
        { label = 'Fleeca Bank', coords = vec3(313.32, -279.46, 54.17) },
        { label = 'Fleeca Bank', coords = vec3(-351.53, -50.65, 49.04) },
        { label = 'Fleeca Bank', coords = vec3(-1212.63, -331.0, 37.79) },
        { label = 'Fleeca Bank', coords = vec3(-2962.47, 482.93, 15.7) },
        { label = 'Fleeca Bank', coords = vec3(1175.74, 2707.88, 38.09) },
        { label = 'Blaine County Savings', coords = vec3(-112.73, 6470.32, 31.63) },
        { label = 'Pacific Standard', coords = vec3(248.12, 223.1, 106.29) },
    },

    AtmScreens = {
        [`prop_atm_01`] = atm(-0.166, -0.123, 1.176, 0.058, -0.123, 1.176, -0.166, -0.154, 0.996, 0.058, -0.154, 0.996),
        [`prop_atm_02`] = atm(-0.285, 0.119, 1.258, 0.042, 0.119, 1.258, -0.285, 0.058, 1.022, 0.042, 0.058, 1.022),
        [`prop_atm_03`] = atm(-0.285, 0.102, 1.265, 0.042, 0.102, 1.265, -0.285, 0.041, 1.029, 0.042, 0.041, 1.029),
        [`prop_fleeca_atm`] = atm(-0.285, 0.131, 1.279, 0.042, 0.131, 1.279, -0.285, 0.065, 1.023, 0.042, 0.065, 1.023),
    },

    AtmModels = {},
}

for model in pairs(Config.AtmScreens) do
    table.insert(Config.AtmModels, model)
end
