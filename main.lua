require 'movements'

local STATE_MENU = 'menu'
local STATE_PLAYING = 'playing'
local STATE_PAUSED = 'paused'
local STATE_UPGRADE = 'upgrade'
local STATE_GAME_OVER = 'gameover'

local function clamp(value, minValue, maxValue)
    return math.max(minValue, math.min(maxValue, value))
end

local function distanceBetween(x1, y1, x2, y2)
    return math.sqrt((x2 - x1) ^ 2 + (y2 - y1) ^ 2)
end

local function angleTo(x1, y1, x2, y2)
    return math.atan2(y2 - y1, x2 - x1)
end

local function randomInRange(minValue, maxValue)
    return minValue + math.random() * (maxValue - minValue)
end

local function circlesIntersect(a, b)
    return distanceBetween(a.x, a.y, b.x, b.y) < (a.radius + b.radius)
end

local function randomEdgePosition(width, height, margin)
    local side = math.random(1, 4)
    if side == 1 then
        return -margin, math.random(0, height)
    elseif side == 2 then
        return width + margin, math.random(0, height)
    elseif side == 3 then
        return math.random(0, width), -margin
    end
    return math.random(0, width), height + margin
end

local enemyDefinitions = {
    walker = { speed = 120, hp = 35, damage = 14, radius = 18, color = { 0.20, 0.85, 0.20 }, score = 1 },
    sprinter = { speed = 190, hp = 20, damage = 10, radius = 14, color = { 0.95, 0.95, 0.10 }, score = 2 },
    brute = { speed = 80, hp = 85, damage = 24, radius = 25, color = { 0.70, 0.15, 0.15 }, score = 4 },
    spitter = {
        speed = 95,
        hp = 40,
        damage = 10,
        radius = 17,
        color = { 0.15, 0.70, 0.95 },
        score = 3,
        isRanged = true,
        fireCooldown = 1.8,
    },
    charger = {
        speed = 110,
        hp = 55,
        damage = 20,
        radius = 21,
        color = { 1.00, 0.50, 0.10 },
        score = 3,
        chargeCooldown = 2.8,
        chargeDuration = 0.6,
        chargeMultiplier = 2.2,
    },
}

local weapons = {
    pistol = {
        fireCooldown = 0.25,
        bulletSpeed = 600,
        damage = 25,
        spread = 0.02,
        pellets = 1,
        maxAmmo = 12,
        reloadTime = 1.2,
        projectileScale = 1.0,
        recoilShake = 0.9,
    },
    shotgun = {
        fireCooldown = 0.72,
        bulletSpeed = 560,
        damage = 15,
        spread = 0.24,
        pellets = 6,
        maxAmmo = 6,
        reloadTime = 1.6,
        projectileScale = 1.1,
        recoilShake = 2.2,
    },
    smg = {
        fireCooldown = 0.095,
        bulletSpeed = 690,
        damage = 10,
        spread = 0.13,
        pellets = 1,
        maxAmmo = 30,
        reloadTime = 1.5,
        projectileScale = 0.8,
        recoilShake = 0.45,
    },
    rail = {
        fireCooldown = 1.25,
        bulletSpeed = 920,
        damage = 60,
        spread = 0.01,
        pellets = 1,
        maxAmmo = 4,
        reloadTime = 1.8,
        projectileScale = 1.35,
        recoilShake = 2.8,
        pierce = 2,
    },
}

local mapPresets = {
    {
        name = 'Outpost',
        tint = { 0.12, 0.13, 0.14 },
        obstacleCount = 6,
    },
    {
        name = 'Warehouse',
        tint = { 0.11, 0.11, 0.09 },
        obstacleCount = 8,
    },
    {
        name = 'Depot',
        tint = { 0.09, 0.12, 0.11 },
        obstacleCount = 7,
    },
}

local upgradePool = {
    { id = 'hp_up', title = 'Vitality', detail = '+20 max HP & heal 20' },
    { id = 'speed_up', title = 'Quickstep', detail = '+25 move speed' },
    { id = 'damage_up', title = 'Hollow Point', detail = '+20% weapon damage' },
    { id = 'reload_up', title = 'Fast Hands', detail = '-20% reload time' },
    { id = 'multishot', title = 'Shrapnel', detail = '+1 pellet for all weapons' },
    { id = 'lifesteal', title = 'Adrenaline', detail = 'Heal 2 HP per kill' },
}

function love.load()
    math.randomseed(os.time())

    sprites = {
        background = love.graphics.newImage('sprites/background.png'),
        bullet = love.graphics.newImage('sprites/bullet.png'),
        player = love.graphics.newImage('sprites/player.png'),
        zombie = love.graphics.newImage('sprites/zombie.png'),
    }

    WINDOW_WIDTH = love.graphics.getWidth()
    WINDOW_HEIGHT = love.graphics.getHeight()

    fonts = {
        menu = love.graphics.newFont(30),
        large = love.graphics.newFont(24),
        body = love.graphics.newFont(16),
        small = love.graphics.newFont(13),
    }

    game = {
        state = STATE_MENU,
        score = 0,
        bestScore = 0,
        totalKills = 0,
        wave = 1,
        enemiesToSpawn = 0,
        spawnTimer = 0,
        spawnInterval = 0.55,
        waveActive = false,
        mapIndex = 1,
        map = mapPresets[1],
        objective = nil,
        objectiveTimer = 0,
        objectiveReward = 25,
        cameraShake = 0,
        selectedUpgrades = {},
        runTokens = 0,
        unlockTokens = 0,
    }

    player = {
        x = WINDOW_WIDTH / 2,
        y = WINDOW_HEIGHT / 2,
        speed = 220,
        radius = 16,
        maxHp = 100,
        hp = 100,
        damageCooldown = 0,
        invulnTime = 0.5,
        colorFlash = 0,
        selectedWeapon = 'pistol',
        fireTimer = 0,
        reloading = false,
        reloadTimer = 0,
        ammo = {},
        damageMultiplier = 1,
        reloadMultiplier = 1,
        lifesteal = false,
    }

    for name, data in pairs(weapons) do
        player.ammo[name] = data.maxAmmo
    end

    bullets = {}
    enemies = {}
    enemyBullets = {}
    particles = {}
    obstacles = {}

    loadMetaProgress()
end

function loadMetaProgress()
    if love.filesystem.getInfo('save.lua') then
        local chunk = love.filesystem.load('save.lua')
        local ok, data = pcall(chunk)
        if ok and type(data) == 'table' then
            game.bestScore = data.bestScore or 0
            game.unlockTokens = data.unlockTokens or 0
            game.totalKills = data.totalKills or 0
        end
    end
end

function saveMetaProgress()
    local payload = string.format(
        'return {bestScore=%d, unlockTokens=%d, totalKills=%d}',
        game.bestScore,
        game.unlockTokens,
        game.totalKills
    )
    love.filesystem.write('save.lua', payload)
end

local function resetRun()
    game.score = 0
    game.wave = 1
    game.waveActive = false
    game.enemiesToSpawn = 0
    game.spawnInterval = 0.55
    game.spawnTimer = 0
    game.runTokens = 0
    game.objective = nil
    game.objectiveTimer = 0

    player.x = WINDOW_WIDTH / 2
    player.y = WINDOW_HEIGHT / 2
    player.maxHp = 100
    player.hp = player.maxHp
    player.speed = 220
    player.damageMultiplier = 1
    player.reloadMultiplier = 1
    player.lifesteal = false
    player.selectedWeapon = 'pistol'
    player.fireTimer = 0
    player.reloading = false
    player.reloadTimer = 0
    player.damageCooldown = 0
    for name, data in pairs(weapons) do
        player.ammo[name] = data.maxAmmo
    end

    bullets = {}
    enemies = {}
    enemyBullets = {}
    particles = {}
    game.selectedUpgrades = {}

    game.mapIndex = (game.mapIndex % #mapPresets) + 1
    game.map = mapPresets[game.mapIndex]
    generateObstacles(game.map)
    startWave()
end

function startWave()
    game.waveActive = true
    game.enemiesToSpawn = math.floor(7 + game.wave * 2.3)
    game.spawnInterval = clamp(0.62 - game.wave * 0.03, 0.19, 0.62)
    game.spawnTimer = 0.05
    spawnObjective()
end

function generateObstacles(map)
    obstacles = {}
    local n = map.obstacleCount
    for _ = 1, n do
        local w = math.random(80, 140)
        local h = math.random(60, 120)
        table.insert(obstacles, {
            x = math.random(40, WINDOW_WIDTH - w - 40),
            y = math.random(60, WINDOW_HEIGHT - h - 80),
            w = w,
            h = h,
        })
    end
end

function spawnObjective()
    game.objective = {
        x = math.random(100, WINDOW_WIDTH - 100),
        y = math.random(100, WINDOW_HEIGHT - 140),
        radius = 42,
        hold = 3.5,
        completed = false,
    }
    game.objectiveTimer = game.objective.hold
end

function chooseEnemyType()
    local roll = math.random()
    if game.wave < 3 then
        return roll < 0.75 and 'walker' or 'sprinter'
    elseif game.wave < 6 then
        if roll < 0.50 then
            return 'walker'
        elseif roll < 0.78 then
            return 'sprinter'
        elseif roll < 0.92 then
            return 'brute'
        end
        return 'spitter'
    end

    if roll < 0.32 then
        return 'walker'
    elseif roll < 0.56 then
        return 'sprinter'
    elseif roll < 0.77 then
        return 'brute'
    elseif roll < 0.90 then
        return 'spitter'
    end
    return 'charger'
end

function spawnEnemy()
    local enemyType = chooseEnemyType()
    local def = enemyDefinitions[enemyType]
    local x, y = randomEdgePosition(WINDOW_WIDTH, WINDOW_HEIGHT, 40)

    table.insert(enemies, {
        x = x,
        y = y,
        hp = def.hp + math.floor(game.wave * 1.6),
        maxHp = def.hp + math.floor(game.wave * 1.6),
        speed = def.speed + game.wave * 1.2,
        damage = def.damage,
        radius = def.radius,
        dead = false,
        type = enemyType,
        color = def.color,
        score = def.score,
        rangedCooldown = def.fireCooldown or 0,
        chargeCooldown = def.chargeCooldown or 0,
        chargeDuration = 0,
        chargeMultiplier = def.chargeMultiplier or 1,
    })
end

function spawnBullet(weaponName, angle)
    local weapon = weapons[weaponName]
    table.insert(bullets, {
        x = player.x,
        y = player.y,
        direction = angle,
        speed = weapon.bulletSpeed,
        damage = weapon.damage * player.damageMultiplier,
        dead = false,
        radius = 6 * weapon.projectileScale,
        life = 1.4,
        pierce = weapon.pierce or 0,
    })
end

function spawnEnemyBullet(enemy, angle)
    table.insert(enemyBullets, {
        x = enemy.x,
        y = enemy.y,
        direction = angle,
        speed = 260 + game.wave * 8,
        damage = enemy.damage,
        dead = false,
        radius = 7,
        life = 2.2,
    })
end

function addParticle(x, y, color, size, life)
    table.insert(particles, {
        x = x,
        y = y,
        vx = randomInRange(-110, 110),
        vy = randomInRange(-110, 110),
        color = { color[1], color[2], color[3], 0.95 },
        size = size,
        life = life,
        maxLife = life,
    })
end

function fireWeapon()
    local weaponName = player.selectedWeapon
    local weapon = weapons[weaponName]

    if player.reloading or player.fireTimer > 0 then
        return
    end

    if player.ammo[weaponName] <= 0 then
        player.reloading = true
        player.reloadTimer = weapon.reloadTime * player.reloadMultiplier
        return
    end

    local baseAngle = math.atan2(love.mouse.getY() - player.y, love.mouse.getX() - player.x)
    local pelletCount = weapon.pellets + (game.selectedUpgrades.multishot and 1 or 0)

    for _ = 1, pelletCount do
        local spread = randomInRange(-weapon.spread, weapon.spread)
        spawnBullet(weaponName, baseAngle + spread)
    end

    player.ammo[weaponName] = player.ammo[weaponName] - 1
    player.fireTimer = weapon.fireCooldown
    game.cameraShake = game.cameraShake + weapon.recoilShake
    for _ = 1, 4 do
        addParticle(player.x, player.y, { 1, 0.85, 0.45 }, 3, 0.18)
    end
end

function reloadWeapon()
    local weaponName = player.selectedWeapon
    local weapon = weapons[weaponName]
    if player.reloading or player.ammo[weaponName] >= weapon.maxAmmo then
        return
    end
    player.reloading = true
    player.reloadTimer = weapon.reloadTime * player.reloadMultiplier
end

function applyUpgrade(id)
    if id == 'hp_up' then
        player.maxHp = player.maxHp + 20
        player.hp = clamp(player.hp + 20, 0, player.maxHp)
    elseif id == 'speed_up' then
        player.speed = player.speed + 25
    elseif id == 'damage_up' then
        player.damageMultiplier = player.damageMultiplier * 1.20
    elseif id == 'reload_up' then
        player.reloadMultiplier = player.reloadMultiplier * 0.80
    elseif id == 'multishot' then
        game.selectedUpgrades.multishot = true
    elseif id == 'lifesteal' then
        player.lifesteal = true
    end
end

function generateUpgradeChoices()
    local choices = {}
    local seen = {}
    while #choices < 3 do
        local candidate = upgradePool[math.random(1, #upgradePool)]
        if not seen[candidate.id] then
            seen[candidate.id] = true
            table.insert(choices, candidate)
        end
    end
    game.currentChoices = choices
end

function finishWaveIfReady()
    if game.waveActive and game.enemiesToSpawn <= 0 and #enemies == 0 then
        game.waveActive = false
        game.wave = game.wave + 1
        game.state = STATE_UPGRADE
        game.runTokens = game.runTokens + 1
        game.unlockTokens = game.unlockTokens + 1
        generateUpgradeChoices()
    end
end

local function moveCircleWithObstacles(entity, dx, dy, dt)
    local nextX = entity.x + dx * entity.speed * dt
    local nextY = entity.y + dy * entity.speed * dt
    local radius = entity.radius or 12

    local blockedX = false
    local blockedY = false

    for _, obstacle in ipairs(obstacles) do
        local closestX = clamp(nextX, obstacle.x, obstacle.x + obstacle.w)
        local closestY = clamp(entity.y, obstacle.y, obstacle.y + obstacle.h)
        if distanceBetween(nextX, entity.y, closestX, closestY) < radius then
            blockedX = true
        end

        closestX = clamp(entity.x, obstacle.x, obstacle.x + obstacle.w)
        closestY = clamp(nextY, obstacle.y, obstacle.y + obstacle.h)
        if distanceBetween(entity.x, nextY, closestX, closestY) < radius then
            blockedY = true
        end
    end

    if not blockedX then
        entity.x = clamp(nextX, radius, WINDOW_WIDTH - radius)
    end
    if not blockedY then
        entity.y = clamp(nextY, radius, WINDOW_HEIGHT - radius)
    end
end

function love.update(dt)
    game.cameraShake = math.max(0, game.cameraShake - 6 * dt)
    player.colorFlash = math.max(0, player.colorFlash - dt * 3)

    if game.state == STATE_MENU or game.state == STATE_GAME_OVER then
        return
    end

    if game.state == STATE_PAUSED then
        return
    end

    if game.state == STATE_UPGRADE then
        return
    end

    local dx, dy = loadMovements()
    moveCircleWithObstacles(player, dx, dy, dt)

    if player.fireTimer > 0 then
        player.fireTimer = player.fireTimer - dt
    end

    if player.reloading then
        player.reloadTimer = player.reloadTimer - dt
        if player.reloadTimer <= 0 then
            local weaponName = player.selectedWeapon
            player.ammo[weaponName] = weapons[weaponName].maxAmmo
            player.reloading = false
        end
    elseif love.mouse.isDown(1) then
        fireWeapon()
    end

    if game.waveActive then
        game.spawnTimer = game.spawnTimer - dt
        if game.spawnTimer <= 0 and game.enemiesToSpawn > 0 then
            spawnEnemy()
            game.enemiesToSpawn = game.enemiesToSpawn - 1
            game.spawnTimer = game.spawnInterval
        end
    end

    if game.objective and not game.objective.completed then
        if distanceBetween(player.x, player.y, game.objective.x, game.objective.y) <= game.objective.radius then
            game.objectiveTimer = game.objectiveTimer - dt
            if game.objectiveTimer <= 0 then
                game.objective.completed = true
                game.score = game.score + game.objectiveReward
            end
        end
    end

    for _, enemy in ipairs(enemies) do
        local dir = angleTo(enemy.x, enemy.y, player.x, player.y)
        local baseSpeed = enemy.speed

        if enemy.type == 'charger' then
            enemy.chargeCooldown = enemy.chargeCooldown - dt
            if enemy.chargeCooldown <= 0 then
                enemy.chargeCooldown = enemyDefinitions.charger.chargeCooldown
                enemy.chargeDuration = enemyDefinitions.charger.chargeDuration
            end
            if enemy.chargeDuration > 0 then
                enemy.chargeDuration = enemy.chargeDuration - dt
                baseSpeed = baseSpeed * enemy.chargeMultiplier
            end
        end

        enemy.x = enemy.x + math.cos(dir) * baseSpeed * dt
        enemy.y = enemy.y + math.sin(dir) * baseSpeed * dt

        if enemy.type == 'spitter' then
            enemy.rangedCooldown = enemy.rangedCooldown - dt
            if enemy.rangedCooldown <= 0 and distanceBetween(enemy.x, enemy.y, player.x, player.y) > 160 then
                spawnEnemyBullet(enemy, dir)
                enemy.rangedCooldown = enemyDefinitions.spitter.fireCooldown
            end
        end

        if distanceBetween(enemy.x, enemy.y, player.x, player.y) < enemy.radius + player.radius then
            if player.damageCooldown <= 0 then
                player.hp = player.hp - enemy.damage
                player.damageCooldown = player.invulnTime
                player.colorFlash = 1
                game.cameraShake = game.cameraShake + 3
                if player.hp <= 0 then
                    game.state = STATE_GAME_OVER
                    game.bestScore = math.max(game.bestScore, game.score)
                    game.totalKills = game.totalKills + game.score
                    saveMetaProgress()
                    return
                end
            end
        end
    end

    player.damageCooldown = math.max(0, player.damageCooldown - dt)

    for _, bullet in ipairs(bullets) do
        bullet.x = bullet.x + math.cos(bullet.direction) * bullet.speed * dt
        bullet.y = bullet.y + math.sin(bullet.direction) * bullet.speed * dt
        bullet.life = bullet.life - dt
        if bullet.life <= 0 then
            bullet.dead = true
        end
    end

    for _, projectile in ipairs(enemyBullets) do
        projectile.x = projectile.x + math.cos(projectile.direction) * projectile.speed * dt
        projectile.y = projectile.y + math.sin(projectile.direction) * projectile.speed * dt
        projectile.life = projectile.life - dt
        if projectile.life <= 0 then
            projectile.dead = true
        end

        if circlesIntersect({ x = player.x, y = player.y, radius = player.radius }, projectile) then
            projectile.dead = true
            if player.damageCooldown <= 0 then
                player.hp = player.hp - projectile.damage
                player.damageCooldown = player.invulnTime
                player.colorFlash = 1
                if player.hp <= 0 then
                    game.state = STATE_GAME_OVER
                    game.bestScore = math.max(game.bestScore, game.score)
                    game.totalKills = game.totalKills + game.score
                    saveMetaProgress()
                    return
                end
            end
        end
    end

    for _, enemy in ipairs(enemies) do
        for _, bullet in ipairs(bullets) do
            if not bullet.dead and not enemy.dead then
                local hit = circlesIntersect(enemy, bullet)
                if hit then
                    enemy.hp = enemy.hp - bullet.damage
                    addParticle(enemy.x, enemy.y, enemy.color, 4, 0.35)
                    bullet.pierce = bullet.pierce - 1
                    if bullet.pierce < 0 then
                        bullet.dead = true
                    end
                    if enemy.hp <= 0 then
                        enemy.dead = true
                        game.score = game.score + enemy.score
                        game.totalKills = game.totalKills + 1
                        if player.lifesteal then
                            player.hp = clamp(player.hp + 2, 0, player.maxHp)
                        end
                        for _ = 1, 8 do
                            addParticle(enemy.x, enemy.y, enemy.color, 5, 0.45)
                        end
                    end
                end
            end
        end
    end

    for i = #bullets, 1, -1 do
        local bullet = bullets[i]
        if bullet.dead or bullet.x < -20 or bullet.x > WINDOW_WIDTH + 20 or bullet.y < -20 or bullet.y > WINDOW_HEIGHT + 20 then
            table.remove(bullets, i)
        end
    end

    for i = #enemyBullets, 1, -1 do
        local projectile = enemyBullets[i]
        if projectile.dead or projectile.x < -20 or projectile.x > WINDOW_WIDTH + 20 or projectile.y < -20 or projectile.y > WINDOW_HEIGHT + 20 then
            table.remove(enemyBullets, i)
        end
    end

    for i = #enemies, 1, -1 do
        if enemies[i].dead then
            table.remove(enemies, i)
        end
    end

    for i = #particles, 1, -1 do
        local particle = particles[i]
        particle.life = particle.life - dt
        particle.x = particle.x + particle.vx * dt
        particle.y = particle.y + particle.vy * dt
        particle.color[4] = particle.life / particle.maxLife
        if particle.life <= 0 then
            table.remove(particles, i)
        end
    end

    finishWaveIfReady()
end

local function drawHUD()
    love.graphics.setFont(fonts.body)
    love.graphics.setColor(1, 1, 1)
    love.graphics.print(('Wave %d | Score %d | Best %d'):format(game.wave, game.score, game.bestScore), 14, 10)
    love.graphics.print(('Map: %s'):format(game.map.name), 14, 30)

    local weaponName = player.selectedWeapon
    local ammo = player.ammo[weaponName]
    local maxAmmo = weapons[weaponName].maxAmmo
    local reloadLabel = player.reloading and (' RELOADING %.1f'):format(player.reloadTimer) or ''
    love.graphics.printf(('Weapon: %s  Ammo %d/%d%s'):format(weaponName, ammo, maxAmmo, reloadLabel), 0, 10, WINDOW_WIDTH - 14, 'right')

    local hpRatio = clamp(player.hp / player.maxHp, 0, 1)
    love.graphics.setColor(0.2, 0.2, 0.2, 0.8)
    love.graphics.rectangle('fill', 14, WINDOW_HEIGHT - 28, 240, 14, 4, 4)
    love.graphics.setColor(0.9 - hpRatio * 0.4, 0.3 + hpRatio * 0.6, 0.2, 0.95)
    love.graphics.rectangle('fill', 14, WINDOW_HEIGHT - 28, 240 * hpRatio, 14, 4, 4)
    love.graphics.setColor(1, 1, 1)
    love.graphics.print(('HP: %d / %d'):format(math.max(0, math.floor(player.hp)), player.maxHp), 18, WINDOW_HEIGHT - 47)

    if game.objective and not game.objective.completed then
        love.graphics.setColor(1, 0.95, 0.3)
        love.graphics.printf(('Objective: Hold zone %.1fs'):format(math.max(0, game.objectiveTimer)), 0, WINDOW_HEIGHT - 48, WINDOW_WIDTH - 14, 'right')
    elseif game.objective and game.objective.completed then
        love.graphics.setColor(0.4, 1, 0.5)
        love.graphics.printf('Objective complete! +25 score', 0, WINDOW_HEIGHT - 48, WINDOW_WIDTH - 14, 'right')
    end

    love.graphics.setColor(1, 1, 1)
end

function love.draw()
    local shakeX = randomInRange(-game.cameraShake, game.cameraShake)
    local shakeY = randomInRange(-game.cameraShake, game.cameraShake)

    love.graphics.push()
    love.graphics.translate(shakeX, shakeY)

    local tint = game.map.tint
    love.graphics.setColor(tint[1], tint[2], tint[3], 1)
    love.graphics.rectangle('fill', 0, 0, WINDOW_WIDTH, WINDOW_HEIGHT)
    love.graphics.setColor(1, 1, 1, 0.3)
    love.graphics.draw(sprites.background, 0, 0)

    for _, obstacle in ipairs(obstacles) do
        love.graphics.setColor(0.23, 0.24, 0.28, 0.95)
        love.graphics.rectangle('fill', obstacle.x, obstacle.y, obstacle.w, obstacle.h, 6, 6)
        love.graphics.setColor(0.38, 0.40, 0.45, 0.9)
        love.graphics.rectangle('line', obstacle.x, obstacle.y, obstacle.w, obstacle.h, 6, 6)
    end

    if game.objective and not game.objective.completed then
        love.graphics.setColor(0.95, 0.9, 0.35, 0.2)
        love.graphics.circle('fill', game.objective.x, game.objective.y, game.objective.radius)
        love.graphics.setColor(0.95, 0.9, 0.35)
        love.graphics.circle('line', game.objective.x, game.objective.y, game.objective.radius)
    end

    for _, bullet in ipairs(bullets) do
        love.graphics.setColor(1, 0.95, 0.8)
        love.graphics.draw(sprites.bullet, bullet.x, bullet.y, bullet.direction, 0.45 * bullet.radius / 4, nil, sprites.bullet:getWidth() / 2, sprites.bullet:getHeight() / 2)
    end

    for _, projectile in ipairs(enemyBullets) do
        love.graphics.setColor(0.2, 0.8, 1)
        love.graphics.circle('fill', projectile.x, projectile.y, projectile.radius)
    end

    for _, enemy in ipairs(enemies) do
        love.graphics.setColor(enemy.color)
        love.graphics.draw(
            sprites.zombie,
            enemy.x,
            enemy.y,
            angleTo(enemy.x, enemy.y, player.x, player.y),
            enemy.radius / 20,
            enemy.radius / 20,
            sprites.zombie:getWidth() / 2,
            sprites.zombie:getHeight() / 2
        )
        love.graphics.setColor(0.2, 0.2, 0.2, 0.8)
        love.graphics.rectangle('fill', enemy.x - 16, enemy.y - enemy.radius - 12, 32, 4)
        love.graphics.setColor(1, 0.2, 0.2)
        love.graphics.rectangle('fill', enemy.x - 16, enemy.y - enemy.radius - 12, 32 * clamp(enemy.hp / enemy.maxHp, 0, 1), 4)
    end

    for _, particle in ipairs(particles) do
        love.graphics.setColor(particle.color)
        love.graphics.circle('fill', particle.x, particle.y, particle.size)
    end

    love.graphics.setColor(1, 1 - player.colorFlash * 0.6, 1 - player.colorFlash * 0.6)
    local facing = math.atan2(love.mouse.getY() - player.y, love.mouse.getX() - player.x)
    love.graphics.draw(sprites.player, player.x, player.y, facing, nil, nil, sprites.player:getWidth() / 2, sprites.player:getHeight() / 2)

    love.graphics.pop()

    if game.state == STATE_MENU then
        love.graphics.setColor(1, 1, 1)
        love.graphics.setFont(fonts.menu)
        love.graphics.printf('Top-Down Survivor', 0, 90, WINDOW_WIDTH, 'center')
        love.graphics.setFont(fonts.body)
        love.graphics.printf('Left click shoot | 1-4 switch weapons | R reload | P pause\nClick to start', 0, 145, WINDOW_WIDTH, 'center')
        love.graphics.printf(('Best Score: %d | Tokens: %d'):format(game.bestScore, game.unlockTokens), 0, 210, WINDOW_WIDTH, 'center')
    elseif game.state == STATE_GAME_OVER then
        love.graphics.setColor(0, 0, 0, 0.55)
        love.graphics.rectangle('fill', 0, 0, WINDOW_WIDTH, WINDOW_HEIGHT)
        love.graphics.setColor(1, 0.4, 0.4)
        love.graphics.setFont(fonts.large)
        love.graphics.printf('Game Over', 0, 130, WINDOW_WIDTH, 'center')
        love.graphics.setColor(1, 1, 1)
        love.graphics.setFont(fonts.body)
        love.graphics.printf(('Score %d | Best %d\nClick to restart'):format(game.score, game.bestScore), 0, 170, WINDOW_WIDTH, 'center')
    elseif game.state == STATE_PAUSED then
        love.graphics.setColor(0, 0, 0, 0.45)
        love.graphics.rectangle('fill', 0, 0, WINDOW_WIDTH, WINDOW_HEIGHT)
        love.graphics.setColor(1, 1, 1)
        love.graphics.setFont(fonts.large)
        love.graphics.printf('Paused', 0, WINDOW_HEIGHT / 2 - 20, WINDOW_WIDTH, 'center')
    elseif game.state == STATE_UPGRADE then
        love.graphics.setColor(0, 0, 0, 0.6)
        love.graphics.rectangle('fill', 0, 0, WINDOW_WIDTH, WINDOW_HEIGHT)
        love.graphics.setColor(1, 1, 1)
        love.graphics.setFont(fonts.large)
        love.graphics.printf(('Wave %d Cleared! Choose Upgrade'):format(game.wave - 1), 0, 70, WINDOW_WIDTH, 'center')

        for i, option in ipairs(game.currentChoices or {}) do
            local w = 230
            local h = 110
            local x = 70 + (i - 1) * (w + 30)
            local y = 170
            love.graphics.setColor(0.15, 0.16, 0.19, 0.95)
            love.graphics.rectangle('fill', x, y, w, h, 8, 8)
            love.graphics.setColor(0.8, 0.8, 0.9)
            love.graphics.rectangle('line', x, y, w, h, 8, 8)
            love.graphics.setColor(1, 1, 1)
            love.graphics.setFont(fonts.body)
            love.graphics.printf(('%d) %s'):format(i, option.title), x + 10, y + 12, w - 20, 'left')
            love.graphics.setFont(fonts.small)
            love.graphics.printf(option.detail, x + 10, y + 48, w - 20, 'left')
        end

        love.graphics.setFont(fonts.body)
        love.graphics.printf('Press 1/2/3 or click a card', 0, 312, WINDOW_WIDTH, 'center')
    else
        drawHUD()
    end

    love.graphics.setColor(1, 1, 1)
end

function love.keypressed(key)
    if key == 'escape' then
        love.event.quit()
        return
    end

    if key == 'p' and game.state == STATE_PLAYING then
        game.state = STATE_PAUSED
    elseif key == 'p' and game.state == STATE_PAUSED then
        game.state = STATE_PLAYING
    end

    if key == 'r' and game.state == STATE_PLAYING then
        reloadWeapon()
    end

    if key == '1' then
        player.selectedWeapon = 'pistol'
    elseif key == '2' then
        player.selectedWeapon = 'shotgun'
    elseif key == '3' then
        player.selectedWeapon = 'smg'
    elseif key == '4' then
        player.selectedWeapon = 'rail'
    end

    if game.state == STATE_MENU and (key == 'return' or key == 'enter') then
        game.state = STATE_PLAYING
        resetRun()
    end

    if game.state == STATE_UPGRADE then
        local idx = tonumber(key)
        if idx and game.currentChoices and game.currentChoices[idx] then
            applyUpgrade(game.currentChoices[idx].id)
            game.state = STATE_PLAYING
            startWave()
        end
    end
end

function love.mousepressed(x, y, button)
    if button ~= 1 then
        return
    end

    if game.state == STATE_MENU then
        game.state = STATE_PLAYING
        resetRun()
        return
    end

    if game.state == STATE_GAME_OVER then
        game.state = STATE_PLAYING
        resetRun()
        return
    end

    if game.state == STATE_UPGRADE and game.currentChoices then
        for i, _ in ipairs(game.currentChoices) do
            local w = 230
            local h = 110
            local bx = 70 + (i - 1) * (w + 30)
            local by = 170
            if x >= bx and x <= bx + w and y >= by and y <= by + h then
                applyUpgrade(game.currentChoices[i].id)
                game.state = STATE_PLAYING
                startWave()
                break
            end
        end
    end
end
