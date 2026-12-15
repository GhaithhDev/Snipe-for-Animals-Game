local WalkSpeedConfig = {}

-- Everyone's ground speed (Humanoid.WalkSpeed), constant - the Range stat
-- never touches it. TrainingService applies it on spawn and after a training
-- dummy lock.
WalkSpeedConfig.WALK_SPEED = 50

return WalkSpeedConfig
