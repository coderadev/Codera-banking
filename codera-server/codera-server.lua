local fw = Bridge.Framework

function Bridge.GetPlayer(src)
    src = tonumber(src)
    if not src then return nil end

    if fw == 'qbx' then
        return exports.qbx_core:GetPlayer(src)
    elseif fw == 'qb' then
        return Bridge.Core().Functions.GetPlayer(src)
    elseif fw == 'esx' then
        return Bridge.Core().GetPlayerFromId(src)
    end
end

function Bridge.GetPlayerByIdentifier(identifier)
    if not identifier then return nil end

    if fw == 'qbx' then
        return exports.qbx_core:GetPlayerByCitizenId(identifier)
    elseif fw == 'qb' then
        return Bridge.Core().Functions.GetPlayerByCitizenId(identifier)
    elseif fw == 'esx' then
        return Bridge.Core().GetPlayerFromIdentifier(identifier)
    end
end

function Bridge.GetSource(player)
    if not player then return nil end
    if fw == 'esx' then return player.source end
    return player.PlayerData and player.PlayerData.source
end

function Bridge.GetPlayers()
    local list = {}

    if fw == 'esx' then
        for _, xPlayer in pairs(Bridge.Core().GetExtendedPlayers()) do
            table.insert(list, xPlayer.source)
        end
    elseif fw == 'qbx' then
        for src in pairs(exports.qbx_core:GetQBPlayers()) do
            table.insert(list, src)
        end
    elseif fw == 'qb' then
        for _, src in pairs(Bridge.Core().Functions.GetPlayers()) do
            table.insert(list, src)
        end
    else
        for _, id in ipairs(GetPlayers()) do
            table.insert(list, tonumber(id))
        end
    end

    return list
end

function Bridge.GetIdentifier(src)
    local player = Bridge.GetPlayer(src)
    if not player then return nil end
    if fw == 'esx' then return player.identifier end
    return player.PlayerData.citizenid
end

function Bridge.GetName(src)
    local player = Bridge.GetPlayer(src)
    if player then
        local first, last
        if fw == 'esx' then
            first, last = player.get('firstName') or '', player.get('lastName') or ''
        else
            local info = player.PlayerData.charinfo or {}
            first, last = info.firstname or '', info.lastname or ''
        end
        if first ~= '' or last ~= '' then return ('%s %s'):format(first, last) end
        if fw == 'esx' and player.getName then return player.getName() end
    end
    return GetPlayerName(src) or 'Unknown'
end

function Bridge.GetJob(src)
    local player = Bridge.GetPlayer(src)
    if not player then return nil end
    return fw == 'esx' and player.job or player.PlayerData.job
end

function Bridge.GetMoney(src, account)
    local player = Bridge.GetPlayer(src)
    if not player then return 0 end
    account = Bridge.Account(account or 'cash')

    if fw == 'esx' then
        local acc = player.getAccount(account)
        return acc and acc.money or 0
    end
    return player.PlayerData.money[account] or 0
end

local function saveMoney(src)
    local player = Bridge.GetPlayer(src)
    if not player then return end

    local ok, err = pcall(function()
        if fw == 'esx' then
            local accounts = {}
            for _, acc in pairs(player.getAccounts() or {}) do
                if acc.name then accounts[acc.name] = acc.money end
            end
            exports.oxmysql:update_async('UPDATE users SET accounts = ? WHERE identifier = ?', { json.encode(accounts), player.identifier })
        else
            exports.oxmysql:update_async('UPDATE players SET money = ? WHERE citizenid = ?', { json.encode(player.PlayerData.money), player.PlayerData.citizenid })
        end
    end)
    if not ok then print(('^1[Codera-banking] could not save money for %s: %s^0'):format(src, tostring(err))) end
end

local function wholeAmount(value)
    local n = tonumber(value)
    if not n or n ~= n or n == math.huge or n == -math.huge then return 0 end
    return math.floor(n)
end

function Bridge.AddMoney(src, account, amount, reason)
    local player = Bridge.GetPlayer(src)
    amount = wholeAmount(amount)
    if not player or amount <= 0 then return false end
    account = Bridge.Account(account or 'cash')

    local ok
    if fw == 'esx' then
        if not player.getAccount(account) then return false end
        player.addAccountMoney(account, amount, reason)
        ok = true
    else
        ok = player.Functions.AddMoney(account, amount, reason) and true or false
    end

    if ok then saveMoney(src) end
    return ok
end

function Bridge.RemoveMoney(src, account, amount, reason)
    local player = Bridge.GetPlayer(src)
    amount = wholeAmount(amount)
    if not player or amount <= 0 then return false end
    account = Bridge.Account(account or 'cash')

    local ok
    if fw == 'esx' then
        local acc = player.getAccount(account)
        if not acc or acc.money < amount then return false end
        player.removeAccountMoney(account, amount, reason)
        ok = true
    else
        if (player.PlayerData.money[account] or 0) < amount then return false end
        ok = player.Functions.RemoveMoney(account, amount, reason) and true or false
    end

    if ok then saveMoney(src) end
    return ok
end

function Bridge.Notify(src, message, kind, duration)
    if Bridge.IsActive('notify') then
        TriggerClientEvent('notify:notify', src, message, kind, duration)
    elseif Bridge.IsActive('ox_lib') then
        TriggerClientEvent('ox_lib:notify', src, { description = message, type = kind, duration = duration })
    elseif fw == 'esx' then
        TriggerClientEvent('esx:showNotification', src, message, kind, duration)
    else
        TriggerClientEvent('QBCore:Notify', src, message, kind, duration)
    end
end

local db = MySQL
local fmt = string.format
local busy, ready = {}, false
local TAG = '^1[Codera-banking]'

local TABLES = {
    accounts = [[
        CREATE TABLE IF NOT EXISTS `codera_bank_accounts` (
            `id` int(11) NOT NULL,
            `type` varchar(16) NOT NULL DEFAULT 'personal',
            `name` varchar(32) NOT NULL,
            `owner` varchar(64) NOT NULL,
            `owner_name` varchar(64) NOT NULL DEFAULT '',
            `balance` bigint(20) NOT NULL DEFAULT 0,
            `created_at` timestamp NOT NULL DEFAULT current_timestamp(),
            PRIMARY KEY (`id`), KEY `owner` (`owner`), KEY `type` (`type`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci]],
    members = [[
        CREATE TABLE IF NOT EXISTS `codera_bank_members` (
            `account_id` int(11) NOT NULL,
            `identifier` varchar(64) NOT NULL,
            `name` varchar(64) NOT NULL DEFAULT '',
            PRIMARY KEY (`account_id`, `identifier`), KEY `identifier` (`identifier`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci]],
    transactions = [[
        CREATE TABLE IF NOT EXISTS `codera_bank_transactions` (
            `id` int(11) NOT NULL AUTO_INCREMENT,
            `account_id` int(11) NOT NULL,
            `kind` varchar(16) NOT NULL,
            `title` varchar(96) NOT NULL,
            `amount` bigint(20) NOT NULL,
            `counterparty` varchar(96) DEFAULT NULL,
            `comment` varchar(128) DEFAULT NULL,
            `actor` varchar(64) DEFAULT NULL,
            `source` varchar(8) NOT NULL DEFAULT 'bank',
            `created_at` timestamp NOT NULL DEFAULT current_timestamp(),
            PRIMARY KEY (`id`), KEY `account_id` (`account_id`), KEY `actor` (`actor`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci]],
    pending = [[
        CREATE TABLE IF NOT EXISTS `codera_bank_pending` (
            `id` int(11) NOT NULL AUTO_INCREMENT,
            `identifier` varchar(64) NOT NULL,
            `amount` bigint(20) NOT NULL,
            PRIMARY KEY (`id`), KEY `identifier` (`identifier`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci]],
    paychecks = [[
        CREATE TABLE IF NOT EXISTS `codera_bank_paychecks` (
            `id` int(11) NOT NULL AUTO_INCREMENT,
            `identifier` varchar(64) NOT NULL,
            `job` varchar(64) NOT NULL,
            `amount` int(11) NOT NULL,
            `collected` tinyint(1) NOT NULL DEFAULT 0,
            `created_at` timestamp NOT NULL DEFAULT current_timestamp(),
            PRIMARY KEY (`id`), KEY `identifier` (`identifier`, `collected`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci]],
    bills = [[
        CREATE TABLE IF NOT EXISTS `codera_bank_bills` (
            `id` int(11) NOT NULL AUTO_INCREMENT,
            `identifier` varchar(64) NOT NULL,
            `label` varchar(128) NOT NULL,
            `issuer` varchar(64) NOT NULL,
            `issuer_identifier` varchar(64) DEFAULT NULL,
            `amount` int(11) NOT NULL,
            `paid` tinyint(1) NOT NULL DEFAULT 0,
            `created_at` timestamp NOT NULL DEFAULT current_timestamp(),
            `paid_at` timestamp NULL DEFAULT NULL,
            PRIMARY KEY (`id`), KEY `identifier` (`identifier`, `paid`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci]],
}

local function rows(sql, args) return db.query.await(sql, args) or {} end
local function row(sql, args) return db.single.await(sql, args) end
local function scalar(sql, args) return db.scalar.await(sql, args) end
local function exec(sql, args) return db.update.await(sql, args) end
local function insert(sql, args) return db.insert.await(sql, args) end
local function fail(msg) return { ok = false, error = msg } end
local function okay(msg, extra)
    extra = extra or {}
    extra.ok, extra.message = true, msg
    return extra
end

CreateThread(function()
    for _, sql in pairs(TABLES) do
        db.query.await(sql)
    end
    ready = true
end)

local function cleanAmount(value)
    local n = math.floor(tonumber(value) or 0)
    if n < 1 or n > Config.MaxAmount then return nil end
    return n
end

local function cleanText(value, limit)
    if type(value) ~= 'string' then return nil end
    local text = (value:gsub('[%c<>]', '')):match('^%s*(.-)%s*$')
    if text == '' then return nil end
    return text:sub(1, limit)
end

local function nearBank(src)
    local ped = GetPlayerPed(src)
    if ped == 0 then return false end
    local here = GetEntityCoords(ped)
    for _, bank in ipairs(Config.Banks) do
        if #(here - bank.coords) < 15.0 then return true end
    end
    return false
end

local function sourceOf(identifier)
    local player = identifier and Bridge.GetPlayerByIdentifier(identifier)
    return player and Bridge.GetSource(player)
end

local function freeId()
    for _ = 1, 50 do
        local id = math.random(10000, 99999)
        if not scalar('SELECT 1 FROM codera_bank_accounts WHERE id = ?', { id }) then return id end
    end
    return scalar('SELECT COALESCE(MAX(id), 99999) + 1 FROM codera_bank_accounts')
end

local function log(accountId, kind, title, amount, counterparty, comment, actor, origin)
    insert(
        'INSERT INTO codera_bank_transactions (account_id, kind, title, amount, counterparty, comment, actor, source) VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
        { accountId, kind, title, amount, counterparty, comment, actor, origin or 'bank' }
    )
end

local function getAccount(id)
    id = tonumber(id)
    return id and row('SELECT * FROM codera_bank_accounts WHERE id = ?', { id }) or nil
end

local function labelOf(account)
    return account.type == 'personal' and account.owner_name or account.name
end

local function personal(src)
    while not ready do Wait(100) end
    local identifier = Bridge.GetIdentifier(src)
    if not identifier then return nil end

    local name = Bridge.GetName(src)
    local found = row("SELECT * FROM codera_bank_accounts WHERE owner = ? AND type = 'personal'", { identifier })
    if found then
        if found.owner_name ~= name then
            exec('UPDATE codera_bank_accounts SET owner_name = ? WHERE id = ?', { name, found.id })
            found.owner_name = name
        end
        return found
    end

    local id = freeId()
    insert(
        "INSERT INTO codera_bank_accounts (id, type, name, owner, owner_name) VALUES (?, 'personal', 'Personal', ?, ?)",
        { id, identifier, name }
    )
    if Config.WelcomeBonus > 0 and Bridge.AddMoney(src, 'bank', Config.WelcomeBonus, 'Welcome bonus') then
        log(id, 'deposit', 'Welcome bonus', Config.WelcomeBonus, nil, nil, identifier)
    end
    return getAccount(id)
end

local function roleOf(identifier, account)
    if not (identifier and account) then return nil end
    if account.owner == identifier then return 'owner' end
    if account.type == 'shared' and scalar('SELECT 1 FROM codera_bank_members WHERE account_id = ? AND identifier = ?', { account.id, identifier }) then
        return 'member'
    end
    return nil
end

local function access(src, id)
    local identifier = Bridge.GetIdentifier(src)
    local account = getAccount(id)
    local role = roleOf(identifier, account)
    if not role then return nil end
    return account, role, identifier
end

local function balanceOf(src, account)
    if account.type == 'personal' then return Bridge.GetMoney(src, 'bank') end
    return tonumber(account.balance) or 0
end

local function debit(src, account, amount, reason)
    if account.type == 'personal' then return Bridge.RemoveMoney(src, 'bank', amount, reason) end
    return exec('UPDATE codera_bank_accounts SET balance = balance - ? WHERE id = ? AND balance >= ?', { amount, account.id, amount }) == 1
end

local function credit(account, amount, reason)
    if account.type ~= 'personal' then
        return exec('UPDATE codera_bank_accounts SET balance = balance + ? WHERE id = ?', { amount, account.id }) == 1
    end
    local target = sourceOf(account.owner)
    if not (target and Bridge.AddMoney(target, 'bank', amount, reason)) then
        insert('INSERT INTO codera_bank_pending (identifier, amount) VALUES (?, ?)', { account.owner, amount })
    end
    return true
end

local function accountView(src, account, role)
    return {
        id = account.id,
        type = account.type,
        name = account.name,
        ownerName = account.owner_name,
        role = role,
        balance = balanceOf(src, account),
    }
end

local function accountList(src)
    local own = personal(src)
    if not own then return {} end

    local identifier = Bridge.GetIdentifier(src)
    local list = { accountView(src, own, 'owner') }
    local shared = rows([[
        SELECT a.* FROM codera_bank_accounts a
        LEFT JOIN codera_bank_members m ON m.account_id = a.id AND m.identifier = ?
        WHERE a.type = 'shared' AND (a.owner = ? OR m.identifier IS NOT NULL)
        ORDER BY a.created_at ASC
    ]], { identifier, identifier })

    for _, account in ipairs(shared) do
        table.insert(list, accountView(src, account, account.owner == identifier and 'owner' or 'member'))
    end
    return list
end

local function history(accountId)
    return rows(fmt([[
        SELECT id, kind, title, amount, counterparty, comment, source, UNIX_TIMESTAMP(created_at) AS time
        FROM codera_bank_transactions WHERE account_id = ? ORDER BY id DESC LIMIT %d
    ]], Config.HistoryLimit), { accountId })
end

local function rewards(identifier)
    local volume = tonumber(scalar([[
        SELECT COALESCE(SUM(ABS(amount)), 0) FROM codera_bank_transactions
        WHERE actor = ? AND created_at >= (NOW() - INTERVAL 30 DAY)
    ]], { identifier })) or 0

    local tiers, index = Config.RewardTiers, 1
    for i, tier in ipairs(tiers) do
        if volume >= tier.volume then index = i end
    end
    local tier, nxt = tiers[index], tiers[index + 1]

    local withdrawn = tonumber(scalar([[
        SELECT COALESCE(SUM(-amount), 0) FROM codera_bank_transactions
        WHERE actor = ? AND source = 'atm' AND kind = 'withdraw' AND created_at >= CURDATE()
    ]], { identifier })) or 0

    return {
        tier = tier.name,
        index = index,
        volume = volume,
        next = nxt and { name = nxt.name, volume = nxt.volume, atmLimit = nxt.atmLimit } or nil,
        tiers = tiers,
        atmLimit = tier.atmLimit,
        withdrawnToday = withdrawn,
    }
end

local function applyPending(src)
    local identifier = Bridge.GetIdentifier(src)
    if not identifier then return end

    local total = 0
    for _, item in ipairs(rows('SELECT id, amount FROM codera_bank_pending WHERE identifier = ?', { identifier })) do
        if exec('DELETE FROM codera_bank_pending WHERE id = ?', { item.id }) == 1 then
            total = total + item.amount
        end
    end
    if total <= 0 then return end

    if Bridge.AddMoney(src, 'bank', total, 'Incoming transfers') then
        Bridge.Notify(src, fmt('$%s in transfers arrived in your bank account.', total), 'success')
    else
        insert('INSERT INTO codera_bank_pending (identifier, amount) VALUES (?, ?)', { identifier, total })
    end
end

local function pendingPaychecks(identifier)
    return rows([[
        SELECT id, job, amount, UNIX_TIMESTAMP(created_at) AS time
        FROM codera_bank_paychecks WHERE identifier = ? AND collected = 0 ORDER BY id DESC LIMIT 100
    ]], { identifier })
end

local function openBills(identifier)
    return rows([[
        SELECT id, label, issuer, amount, UNIX_TIMESTAMP(created_at) AS time
        FROM codera_bank_bills WHERE identifier = ? AND paid = 0 ORDER BY id DESC LIMIT 100
    ]], { identifier })
end

local function overview(src)
    local identifier = Bridge.GetIdentifier(src)
    if not identifier then return nil end
    return {
        brand = Config.Brand,
        name = Bridge.GetName(src),
        cash = Bridge.GetMoney(src, 'cash'),
        accounts = accountList(src),
        paychecks = pendingPaychecks(identifier),
        bills = openBills(identifier),
        rewards = rewards(identifier),
        quick = Config.QuickAmounts,
        maxShared = Config.MaxSharedAccounts,
    }
end

local function salaryOf(src)
    local player = Bridge.GetPlayer(src)
    if not player then return 0, nil end

    local job, pay, active
    if Bridge.Framework == 'esx' then
        job = player.job or {}
        pay, active = job.grade_salary, job.onDuty
    else
        job = player.PlayerData.job or {}
        pay, active = job.payment, job.onduty
    end

    local amount = tonumber(pay) or 0
    if active == false then amount = amount * Config.Paychecks.offDutyMultiplier end
    return math.floor(amount), job.label or job.name
end

local function collectPaychecks(src)
    local identifier = Bridge.GetIdentifier(src)
    local own = personal(src)
    if not (identifier and own) then return fail('Character not loaded.') end

    local list = pendingPaychecks(identifier)
    if #list == 0 then return fail('You have no paychecks to collect.') end

    local total = 0
    for _, check in ipairs(list) do
        if exec('UPDATE codera_bank_paychecks SET collected = 1 WHERE id = ? AND collected = 0', { check.id }) == 1 then
            total = total + check.amount
            log(own.id, 'paycheck', 'Paycheck', check.amount, check.job, nil, identifier)
        end
    end

    if total <= 0 then return fail('You have no paychecks to collect.') end
    Bridge.AddMoney(src, 'bank', total, 'Paychecks')
    return okay(fmt('Collected $%s in paychecks.', total))
end

local function payday()
    for _, src in ipairs(Bridge.GetPlayers()) do
        local identifier = Bridge.GetIdentifier(src)
        local amount, job = salaryOf(src)
        if identifier and amount > 0 then
            insert('INSERT INTO codera_bank_paychecks (identifier, job, amount) VALUES (?, ?, ?)', { identifier, job or 'Work', amount })
            Bridge.Notify(src, fmt('You received a $%s paycheck. Collect it at any bank.', amount), 'inform')
        end
    end
end

if Config.Paychecks.enabled then
    CreateThread(function()
        while not ready do Wait(100) end
        while true do
            Wait(Config.Paychecks.intervalMinutes * 60000)
            local ok, err = pcall(payday)
            if not ok then print(fmt('%s payday failed: %s^7', TAG, tostring(err))) end
        end
    end)
end

local function createBill(target, amount, label, issuer, issuerSrc)
    local identifier = type(target) == 'number' and Bridge.GetIdentifier(target) or target
    amount = math.floor(tonumber(amount) or 0)
    if type(identifier) ~= 'string' or amount < 1 or amount > Config.MaxAmount then return nil end

    label = cleanText(label, 128) or 'Invoice'
    local issuerId = issuerSrc and Bridge.GetIdentifier(issuerSrc) or nil
    local id = insert(
        'INSERT INTO codera_bank_bills (identifier, label, issuer, issuer_identifier, amount) VALUES (?, ?, ?, ?, ?)',
        { identifier, label, cleanText(issuer, 64) or 'unknown', issuerId, amount }
    )

    local receiver = sourceOf(identifier)
    if receiver then
        Bridge.Notify(receiver, fmt('New bill: %s ($%s). Pay it at any bank.', label, amount), 'inform')
    end
    return id
end

local function payBill(src, billId, accountId)
    local identifier = Bridge.GetIdentifier(src)
    local bill = billId and row('SELECT * FROM codera_bank_bills WHERE id = ? AND identifier = ? AND paid = 0', { billId, identifier })
    if not bill then return fail('That bill is already paid.') end

    local account = access(src, accountId)
    if not account then return fail('Pick an account to pay from.') end
    if balanceOf(src, account) < bill.amount or not debit(src, account, bill.amount, 'Bill payment') then
        return fail('Not enough money in this account.')
    end

    if exec('UPDATE codera_bank_bills SET paid = 1, paid_at = NOW() WHERE id = ? AND paid = 0', { bill.id }) ~= 1 then
        credit(account, bill.amount, 'Bill refund')
        return fail('That bill is already paid.')
    end

    local payer = Bridge.GetName(src)
    log(account.id, 'bill', bill.label, -bill.amount, bill.issuer, nil, identifier)
    TriggerEvent('banking:server:billPaid', bill.id, bill.amount, payer)

    local issuer = sourceOf(bill.issuer_identifier)
    if issuer then
        Bridge.Notify(issuer, fmt('%s paid your bill: %s ($%s).', payer, bill.label, bill.amount), 'success')
    end
    return okay(fmt('Paid $%s for %s.', bill.amount, bill.label))
end

local function register(name, fn)
    lib.callback.register('banking:' .. name, fn)
end

local function guarded(name, fn)
    register(name, function(source, data)
        if busy[source] then return fail('Please wait a moment.') end
        busy[source] = true
        local ok, result = pcall(fn, source, type(data) == 'table' and data or {})
        busy[source] = nil
        if not ok then
            print(fmt('%s %s failed: %s^7', TAG, name, tostring(result)))
            return fail('Something went wrong.')
        end
        if result.ok then result.overview = overview(source) end
        return result
    end)
end

register('overview', overview)

register('history', function(source, accountId)
    local account = access(source, accountId)
    return account and history(account.id) or {}
end)

register('search', function(_, query)
    if type(query) ~= 'string' then return {} end
    query = query:gsub('[%%_]', ''):sub(1, 32)
    if #query < 2 then return {} end

    local like = '%' .. query .. '%'
    local found = rows([[
        SELECT id, type, name, owner, owner_name FROM codera_bank_accounts
        WHERE owner_name LIKE ? OR (type = 'shared' AND name LIKE ?) OR id = ?
        ORDER BY type = 'personal' DESC LIMIT 8
    ]], { like, like, tonumber(query) or -1 })

    local mine = Bridge.GetIdentifier(source)
    local out = {}
    for _, item in ipairs(found) do
        table.insert(out, { id = item.id, label = labelOf(item), type = item.type, own = item.owner == mine })
    end
    return out
end)

register('members', function(source, accountId)
    local account = access(source, accountId)
    if not (account and account.type == 'shared') then return {} end
    local list = rows('SELECT identifier, name FROM codera_bank_members WHERE account_id = ? ORDER BY name', { account.id })
    table.insert(list, 1, { identifier = account.owner, name = account.owner_name, owner = true })
    return list
end)

guarded('deposit', function(src, data)
    if not nearBank(src) then return fail('You can only deposit at a bank.') end
    local account, _, identifier = access(src, data.account)
    local amount = cleanAmount(data.amount)
    if not account then return fail('Account not found.') end
    if not amount then return fail('Enter a valid amount.') end

    local short = 'You do not have that much cash.'
    if Bridge.GetMoney(src, 'cash') < amount or not Bridge.RemoveMoney(src, 'cash', amount, 'Bank deposit') then
        return fail(short)
    end
    if not credit(account, amount, 'Bank deposit') then
        Bridge.AddMoney(src, 'cash', amount, 'Bank deposit refund')
        return fail('The deposit failed.')
    end

    local comment = cleanText(data.comment, 96)
    log(account.id, 'deposit', comment or 'Cash deposit', amount, nil, comment, identifier)
    return okay(fmt('Deposited $%s.', amount))
end)

guarded('withdraw', function(src, data)
    local atm = data.atm == true
    if not atm and not nearBank(src) then return fail('You can only withdraw at a bank or ATM.') end

    local account, _, identifier = access(src, data.account)
    local amount = cleanAmount(data.amount)
    if not account then return fail('Account not found.') end
    if not amount then return fail('Enter a valid amount.') end

    if atm then
        local tier = rewards(identifier)
        if tier.withdrawnToday + amount > tier.atmLimit then
            return fail(fmt('Daily ATM limit is $%s. You can still take $%s today.', tier.atmLimit, math.max(0, tier.atmLimit - tier.withdrawnToday)))
        end
    end

    if balanceOf(src, account) < amount or not debit(src, account, amount, 'Withdrawal') then
        return fail('Not enough money in this account.')
    end

    Bridge.AddMoney(src, 'cash', amount, 'Withdrawal')
    local comment = cleanText(data.comment, 96)
    local title = comment or (atm and 'ATM cash withdrawal' or 'Cash withdrawal')
    log(account.id, 'withdraw', title, -amount, nil, comment, identifier, atm and 'atm' or 'bank')
    return okay(fmt('Withdrew $%s.', amount))
end)

guarded('transfer', function(src, data)
    local account, _, identifier = access(src, data.account)
    local target = getAccount(data.target)
    local amount = cleanAmount(data.amount)
    if not account then return fail('Account not found.') end
    if not target then return fail('That recipient does not exist.') end
    if target.id == account.id then return fail('You cannot transfer to the same account.') end
    if not amount then return fail('Enter a valid amount.') end

    if balanceOf(src, account) < amount or not debit(src, account, amount, 'Bank transfer') then
        return fail('Not enough money in this account.')
    end
    if not credit(target, amount, 'Bank transfer') then
        credit(account, amount, 'Bank transfer refund')
        return fail('The transfer failed.')
    end

    local comment = cleanText(data.comment, 96)
    local from, to = labelOf(account), labelOf(target)
    log(account.id, 'transfer', fmt('Transfer to %s', to), -amount, to, comment, identifier, data.atm == true and 'atm' or 'bank')
    log(target.id, 'transfer', fmt('Transfer from %s', from), amount, from, comment, identifier)

    local receiver = target.type == 'personal' and sourceOf(target.owner)
    if receiver and receiver ~= src then
        Bridge.Notify(receiver, fmt('You received $%s from %s.', amount, from), 'success')
    end
    return okay(fmt('Sent $%s to %s.', amount, to))
end)

guarded('openAccount', function(src, data)
    if not nearBank(src) then return fail('You can only open accounts at a bank.') end
    local identifier = Bridge.GetIdentifier(src)
    local name = cleanText(data.name, 24)
    if not identifier then return fail('Character not loaded.') end
    if not name or #name < 2 then return fail('Give the account a name.') end

    local owned = tonumber(scalar("SELECT COUNT(*) FROM codera_bank_accounts WHERE owner = ? AND type = 'shared'", { identifier })) or 0
    if owned >= Config.MaxSharedAccounts then
        return fail(fmt('You can own up to %d shared accounts.', Config.MaxSharedAccounts))
    end

    local id = freeId()
    insert(
        "INSERT INTO codera_bank_accounts (id, type, name, owner, owner_name) VALUES (?, 'shared', ?, ?, ?)",
        { id, name, identifier, Bridge.GetName(src) }
    )
    return okay(fmt('Opened %s (#%d).', name, id), { account = id })
end)

guarded('addMember', function(src, data)
    local account, role = access(src, data.account)
    local target = getAccount(data.target)
    if not account or account.type ~= 'shared' or role ~= 'owner' then return fail('Only the owner can add people.') end
    if not target or target.type ~= 'personal' then return fail('Pick a person to add.') end
    if target.owner == account.owner then return fail('You already own this account.') end

    insert('INSERT IGNORE INTO codera_bank_members (account_id, identifier, name) VALUES (?, ?, ?)', { account.id, target.owner, target.owner_name })
    return okay(fmt('%s can now use %s.', target.owner_name, account.name))
end)

guarded('removeMember', function(src, data)
    local account, role, identifier = access(src, data.account)
    if not account or account.type ~= 'shared' then return fail('Account not found.') end

    local who = data.identifier == '__self__' and identifier or data.identifier
    local leaving = who == identifier
    if role ~= 'owner' and not leaving then return fail('Only the owner can remove people.') end
    if who == account.owner then return fail('The owner cannot be removed.') end

    exec('DELETE FROM codera_bank_members WHERE account_id = ? AND identifier = ?', { account.id, tostring(who or '') })
    return okay(leaving and 'You left the account.' or 'Removed from the account.')
end)

guarded('closeAccount', function(src, data)
    local account, role = access(src, data.account)
    if not account or account.type ~= 'shared' or role ~= 'owner' then return fail('Only the owner can close this account.') end
    if (tonumber(account.balance) or 0) > 0 then return fail('Empty the account before closing it.') end

    exec('DELETE FROM codera_bank_members WHERE account_id = ?', { account.id })
    exec('DELETE FROM codera_bank_accounts WHERE id = ?', { account.id })
    return okay(fmt('Closed %s.', account.name))
end)

guarded('collectPaychecks', function(src)
    if not nearBank(src) then return fail('Collect paychecks at a bank.') end
    return collectPaychecks(src)
end)

guarded('payBill', function(src, data)
    return payBill(src, tonumber(data.bill), data.account)
end)

exports('CreateBill', createBill)

RegisterNetEvent('esx_billing:sendBill', function(target, society, label, amount)
    local src = source
    target = tonumber(target)
    if not target or not GetPlayerName(target) then return end

    local job = Bridge.GetJob(src)
    local issuer = job and job.name or tostring(society or ''):gsub('^society_', '')
    if not job or ('society_' .. job.name) ~= society and job.name ~= society then
        return Bridge.Notify(src, 'You cannot send bills for that business.', 'error')
    end

    if createBill(target, amount, label, issuer, src) then
        Bridge.Notify(src, 'Bill sent.', 'success')
    end
end)

local function onLoaded(src)
    SetTimeout(2000, function()
        if not GetPlayerName(src) then return end
        personal(src)
        applyPending(src)
    end)
end

AddEventHandler('esx:playerLoaded', onLoaded)

AddEventHandler('QBCore:Server:PlayerLoaded', function(player)
    local src = player and player.PlayerData and player.PlayerData.source
    if src then onLoaded(src) end
end)

AddEventHandler('playerDropped', function()
    busy[source] = nil
end)
