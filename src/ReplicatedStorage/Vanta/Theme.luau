--!strict
-- Theme — every number and color the kit touches lives here.
-- Change the look without opening a single loader file.

local Theme = {}

-- identity
Theme.Wordmark = "VANTA"
Theme.Tagline = "a study in silence"
Theme.Font = Enum.Font.GothamBold
Theme.Tracking = 14 -- px between wordmark letters

-- palette
Theme.Black = Color3.fromRGB(6, 6, 8)
Theme.Text = Color3.fromRGB(240, 240, 244)
Theme.Muted = Color3.fromRGB(122, 122, 132)
Theme.Accent = Color3.fromRGB(176, 132, 255)
Theme.BarTrack = Color3.fromRGB(26, 24, 32)

-- sizing
Theme.WordmarkSize = 52
Theme.TextSize = 13
Theme.MutedSize = 12
Theme.BarWidth = 320
Theme.BarHeight = 4
Theme.RingSize = 56
Theme.RingThickness = 3

-- timing
Theme.MinBootSeconds = 1.6 -- floor: never flash past the mark
Theme.MaxBootSeconds = 20 -- ceiling: screen can't wedge waiting for a signal
Theme.PreloadCapSeconds = 4 -- ContentProvider gets this long, then we move on
Theme.FadeSeconds = 1.1

-- camera held during boot, before Custom takes over
Theme.CameraStart = CFrame.new(0, 18, 32) * CFrame.Angles(math.rad(-24), 0, 0)

-- Optional radial bloom decal id ("rbxassetid://..."). Left empty — and it
-- should stay empty unless you own the decal — the loader builds its own
-- gradient glow. Note: rbxassetid://5028857472 is used all over script UIs as
-- a 9-slice PANEL (Venyx, et al.), not a glow. It renders as a rectangle.
Theme.GlowTexture = ""

return Theme
