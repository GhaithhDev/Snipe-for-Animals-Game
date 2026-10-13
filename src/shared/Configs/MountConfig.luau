local MountConfig = {}

-- Attachment marking where the rider sits, under any part of the animal
-- template. The rider follows it as that part animates (MountSeatController),
-- so one under HumanoidRootPart, which never animates, holds the rider still.
MountConfig.MOUNT_ATTACHMENT_NAME = "MountPoint"

-- Where the rider's HumanoidRootPart sits relative to the MountPoint. Shared by
-- every animal; per-animal tuning belongs on the attachment itself.
MountConfig.RIDER_SEAT_OFFSET = CFrame.new(0, 1.5, 0)

MountConfig.MOUNT_MODEL_NAME = "Mount"

-- Player attribute holding the AnimalId being ridden, nil when not riding.
MountConfig.MOUNTED_ATTRIBUTE = "MountedAnimalId"

MountConfig.RIDE_KEY = Enum.KeyCode.R
MountConfig.RIDE_TEXT = "Ride"
MountConfig.DISMOUNT_TEXT = "Dismount"

MountConfig.PROMPT_NAME = "RidePrompt"
MountConfig.PROMPT_MAX_DISTANCE = 10

-- How often the server checks whether a rider is moving, and the horizontal
-- speed (studs/s) above which the mount plays its walk animation.
MountConfig.ANIMATE_INTERVAL = 0.2
MountConfig.WALK_SPEED_THRESHOLD = 1

return MountConfig
