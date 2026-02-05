function loadMovements()
    local x = 0
    local y = 0

    if love.keyboard.isDown('d') then
        x = x + 1
    end
    if love.keyboard.isDown('a') then
        x = x - 1
    end
    if love.keyboard.isDown('w') then
        y = y - 1
    end
    if love.keyboard.isDown('s') then
        y = y + 1
    end

    local magnitude = math.sqrt(x * x + y * y)
    if magnitude > 0 then
        x = x / magnitude
        y = y / magnitude
    end

    return x, y
end
