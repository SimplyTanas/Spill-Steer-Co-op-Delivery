--!strict
-- ReplicatedStorage/Shared/GameConfig.luau
-- Shared gameplay tuning, physics constants, Vietnamese callouts, rating weights, and course bounds.

export type CalloutId = "LEFT" | "RIGHT" | "SLOW" | "SPILL"
export type ArrowDirection = "Left" | "Right" | "Brake" | "Spill"

export type CalloutDefinition = {
	id: CalloutId,
	text: string,
	order: number,
	keybind: Enum.KeyCode,
	keyLabel: string,
	color: Color3,
	arrowDirection: ArrowDirection,
	arrowSign: number, -- -1 = left, +1 = right, 0 = warning/center
	duration: number,
	priority: number,
}

local GameConfig = {}

--// 1. Vehicle & Motorbike Physics Tuning (Real Weight Transfer, Tire Grip & Suspension)
GameConfig.MAX_SPEED = 52 -- studs/s forward top speed
GameConfig.REVERSE_MAX_SPEED = 18 -- studs/s reverse top speed
GameConfig.ACCELERATION = 42 -- studs/s^2 peak launch accel (tapers naturally with speed)
GameConfig.BRAKE_DECELERATION = 72 -- studs/s^2 normal S-brake force
GameConfig.HANDBRAKE_DECEL = 118 -- studs/s^2 Space handbrake stopping force
GameConfig.COAST_DECELERATION = 12 -- studs/s^2 rolling resistance
GameConfig.AERO_DRAG_COEFF = 0.0045 -- quadratic aerodynamic drag

GameConfig.BOOST_SPEED_MULT = 1.50 -- Shift boost top speed multiplier
GameConfig.BOOST_ACCEL_MULT = 1.65 -- Shift boost accel multiplier
GameConfig.BOOST_DRAIN_PER_SEC = 34.0 -- nitro drain/s while holding Shift
GameConfig.BOOST_REGEN_PER_SEC = 18.0 -- nitro recharge/s while off Shift

GameConfig.TIRE_LATERAL_GRIP = 9.5 -- lateral friction (1/s) keeping tires tracking on dry asphalt
GameConfig.TIRE_WET_GRIP = 3.8 -- hydroplane reduced lateral grip on road puddles
GameConfig.TIRE_BRAKE_GRIP_SCALE = 0.72 -- slight tail-slip when hard braking while turning
GameConfig.DRIFT_MIN_SPEED = 10.0 -- minimum studs/s to enter Space+Steer drift
GameConfig.DRIFT_GRIP = 2.0 -- low lateral grip during Space+Steer drift
GameConfig.DRIFT_YAW_MULT = 1.55 -- tighter tail-whip yaw rate while drifting
GameConfig.DRIFT_DECEL = 22.0 -- gentle speed bleed while holding a corner drift
GameConfig.DRIFT_EXTRA_LEAN_DEG = 8.0 -- extra bank lean angle when drifting
GameConfig.SPEED_TO_KMH = 1.45 -- visual speedometer conversion (52 studs/s ≈ 75 km/h)

GameConfig.SUSPENSION_REST_LENGTH = 2.0 -- target ground clearance from Chassis center (studs)
GameConfig.SUSPENSION_STIFFNESS = 52.0 -- Hooke spring constant (accel per stud compression)
GameConfig.SUSPENSION_DAMPING = 9.2 -- vertical velocity damping
GameConfig.CHASSIS_PITCH_ACCEL_GAIN = 0.14 -- deg nose-up per studs/s^2 acceleration (squat/dive)
GameConfig.MAX_TURN_LEAN_DEG = 24 -- realistic dynamic banking from centripetal acceleration atan(v*w/g)
GameConfig.MAX_CHASSIS_PITCH_DEG = 10 -- nose dive/squat/bump pitch limit

GameConfig.MAX_STEER_ANGLE_DEG = 34 -- front fork max steer angle (degrees)
GameConfig.STEER_SPEED_DEG_PER_SEC = 180 -- servo steering responsiveness
GameConfig.HIGH_SPEED_STEER_SCALE = 0.56 -- steer angle multiplier at MAX_SPEED

GameConfig.WHEEL_RADIUS = 1.15 -- studs
GameConfig.WHEEL_FRICTION = 1.8
GameConfig.WHEEL_FRICTION_WEIGHT = 10
GameConfig.WHEEL_ELASTICITY = 0.05
GameConfig.CHASSIS_FRICTION = 0.08
GameConfig.OUTRIGGER_FRICTION = 0.0

GameConfig.UPRIGHT_MAX_TORQUE = 600000
GameConfig.UPRIGHT_RESPONSIVENESS = 42
GameConfig.FLIP_RECOVERY_ANGLE_DEG = 60
GameConfig.RESET_UPRIGHT_HEIGHT_OFFSET = 3.5

--// 2. Tray & 2D Coupled Pho Liquid Slosh Physics ("Tô Phở")
GameConfig.SLOSH_NATURAL_FREQ = 4.6 -- rad/s broth wave pendulum frequency (~1.37s period)
GameConfig.SLOSH_DAMPING_RATIO = 0.36 -- underdamped: juicy 2-wave slosh rings, controllable
GameConfig.SLOSH_GRAVITY_EFF = 54.0 -- effective g (studs/s^2) scaling lateral/long accel into wave tilt
GameConfig.TRAY_GRAVITY_COUPLING = 1.35 -- how strongly passenger tray tilt counters inertial slosh
GameConfig.TRAY_BOUNCE_STIFFNESS = 46.0
GameConfig.TRAY_BOUNCE_DAMPER = 6.2
GameConfig.GRAVITY_LEAN_DIVISOR = 58.0 -- tunes bike banking angle atan(a_lat / div)
GameConfig.TRAY_TILT_MIN = -1.0
GameConfig.TRAY_TILT_MAX = 1.0
GameConfig.TRAY_SPRING_STIFFNESS = 6.5 -- restoring spring stiffness toward 0 (bouncy slosh)
GameConfig.TRAY_DAMPER = 2.2 -- angular velocity damping
GameConfig.PASSENGER_COUNTER_FORCE = 10.5 -- counter-inertia acceleration applied per full axis input
GameConfig.MOUSE_DELTA_SENSITIVITY = 0.012 -- converts GetMouseDelta().X into [-1, 1] axis

GameConfig.SPILL_THRESHOLD = 0.75 -- |TrayTilt| >= 0.75 causes active broth spilling
GameConfig.SPILL_RATE_PER_SEC = 18.0 -- base integrity % lost per second at threshold
GameConfig.MAX_SPILL_RATE_PER_SEC = 36.0 -- max integrity % lost per second at |TrayTilt| == 1.0
GameConfig.INTEGRITY_START = 100
GameConfig.INTEGRITY_MIN = 0

GameConfig.DISTURBANCE_GAINS = {
	HardBrake = 3.8,
	SharpTurn = 3.2,
	SpeedBump = 4.9,
	Collision = 6.4,
}

GameConfig.DISTURBANCE_THRESHOLDS = {
	HardBrakeDecel = 28.0, -- studs/s^2 negative forward acceleration
	SharpTurnLateral = 18.0, -- |speed * yawRate|
	SpeedBumpVerticalDelta = 6.5, -- studs/s vertical velocity spike
	CollisionImpulse = 18.0, -- studs/s sudden velocity delta
	CooldownSec = 0.15, -- minimum spacing per disturbance category
}

--// 3. Phone / Minimap Instability Penalty
GameConfig.PHONE_OPEN_DISTURBANCE_MULTIPLIER = 1.75 -- amplifies incoming disturbance impulses while Phone is open
GameConfig.PHONE_OPEN_DRAIN_RATE = 0.28 -- continuous outward tilt instability / balance drain rate per second while Phone is open
GameConfig.PHONE_OPEN_COUNTER_SCALE = 0.55 -- reduces passenger counter-inertia & spring stabilization effectiveness while holding Phone

--// 4. Pho Temperature Cooling
GameConfig.TEMP_START = 100 -- degrees C
GameConfig.TEMP_MIN = 40 -- degrees C floor
GameConfig.TEMP_COOL_RATE_PER_SEC = 0.5 -- degrees C lost per second during InTransit

--// 5. 1-5 Star Rating Weights & Thresholds
GameConfig.RATING_WEIGHTS = {
	Integrity = 0.50,
	Time = 0.25,
	Temperature = 0.25,
}

GameConfig.TARGET_DELIVERY_TIME_SEC = 45 -- <= 45s yields full time score (100)
GameConfig.MAX_DELIVERY_TIME_SEC = 150 -- >= 150s yields 0 time score
GameConfig.TEMP_OPTIMAL_C = 90 -- >= 90C yields full temperature score (100)

GameConfig.STAR_THRESHOLDS = {
	Five = 85, -- totalScore >= 85 -> 5 stars
	Four = 70, -- totalScore >= 70 -> 4 stars
	Three = 50, -- totalScore >= 50 -> 3 stars
	Two = 30, -- totalScore >= 30 -> 2 stars
	One = 0, -- totalScore < 30 -> 1 star
}

--// 6. Four Vietnamese Quick Callouts
GameConfig.CALLOUT_ORDER = { "LEFT", "RIGHT", "SLOW", "SPILL" } :: { CalloutId }

GameConfig.CALLOUTS = {
	LEFT = {
		id = "LEFT",
		text = "Rẽ trái!",
		order = 1,
		keybind = Enum.KeyCode.One,
		keyLabel = "1",
		color = Color3.fromRGB(56, 189, 248),
		arrowDirection = "Left",
		arrowSign = -1,
		duration = 2.2,
		priority = 2,
	},
	RIGHT = {
		id = "RIGHT",
		text = "Rẽ phải!",
		order = 2,
		keybind = Enum.KeyCode.Two,
		keyLabel = "2",
		color = Color3.fromRGB(56, 189, 248),
		arrowDirection = "Right",
		arrowSign = 1,
		duration = 2.2,
		priority = 2,
	},
	SLOW = {
		id = "SLOW",
		text = "Đi chậm lại!",
		order = 3,
		keybind = Enum.KeyCode.Three,
		keyLabel = "3",
		color = Color3.fromRGB(250, 204, 21),
		arrowDirection = "Brake",
		arrowSign = 0,
		duration = 2.2,
		priority = 3,
	},
	SPILL = {
		id = "SPILL",
		text = "Sắp đổ rồi!",
		order = 4,
		keybind = Enum.KeyCode.Four,
		keyLabel = "4",
		color = Color3.fromRGB(239, 68, 68),
		arrowDirection = "Spill",
		arrowSign = 0,
		duration = 2.5,
		priority = 4,
	},
} :: { [CalloutId]: CalloutDefinition }

GameConfig.CALLOUT_COOLDOWN_SEC = 0.5

--// 7. Course Bounds & Canonical Instance / Zone Names
GameConfig.COURSE_BOUNDS_MIN = Vector3.new(-28, -4, -290)
GameConfig.COURSE_BOUNDS_MAX = Vector3.new(118, 28, 40)

GameConfig.ZONES = {
	CourseFolder = "TestCourse",
	BikeModel = "DeliveryBike",
	PickupPart = "PickupZone",
	PickupDisplayName = "Quán Phở",
	DropoffPart = "DropoffZone",
	DropoffDisplayName = "Khách Hàng",
	SpeedBumpsFolder = "SpeedBumps",
	RoadSegmentsFolder = "RoadSegments",
	ObstaclesFolder = "Obstacles",
}

GameConfig.ZONE_INTERACT_RADIUS = 16 -- studs
GameConfig.DROPOFF_MAX_SPEED = 15 -- studs/s max speed to hand off Pho smoothly

--// 8. Input / Solo Mode Keybinds
GameConfig.KEYBINDS = {
	BalanceLeft = Enum.KeyCode.Q,
	BalanceRight = Enum.KeyCode.E,
	BalanceForward = Enum.KeyCode.Up,
	BalanceBack = Enum.KeyCode.Down,
	Interact = Enum.KeyCode.F,
	Horn = Enum.KeyCode.H,
	TogglePhone = Enum.KeyCode.M,
	ResetBike = Enum.KeyCode.R,
	SwitchSoloView = Enum.KeyCode.Tab,
	Handbrake = Enum.KeyCode.Space,
	Boost = Enum.KeyCode.LeftShift,
	Kickstand = Enum.KeyCode.K,
}

--// 9. Verified Free Creator Store Audio Assets (Audio API: AudioPlayer.Asset)
GameConfig.AUDIO = {
	Horn = "rbxassetid://124134291878251",
	CalloutLeft = "rbxassetid://120772108672568",
	CalloutRight = "rbxassetid://120772108672568",
	CalloutSlow = "rbxassetid://107978604605265",
	CalloutSpill = "rbxassetid://119962404696207",
	SpillSplash = "rbxassetid://9117941991",
	OrderAccept = "rbxassetid://76932672222714",
	DeliveryComplete = "rbxassetid://96659579913194",
}

return GameConfig
