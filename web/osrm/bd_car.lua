-- HiWayS Bangladesh Car Routing Profile (extends OSRM standard car.lua)
-- Calibrates speeds for Bangladesh expressways, national highways (N-roads),
-- regional highways (R-roads), district/zilla roads (Z-roads), and dense city streets
-- so OSRM travel times (ETA) reflect realistic Bangladesh driving conditions.

local car = dofile("/opt/car.lua")

local base_setup = car.setup

function setup()
  local profile = base_setup()

  -- Realistic average speeds (km/h) for Bangladesh road hierarchy
  profile.speeds.highway = {
    motorway       = 75,  -- Dhaka-Mawa / Bangabandhu Expressway
    motorway_link  = 40,
    trunk          = 55,  -- National Highways (N1, N2, N4, N5, N8)
    trunk_link     = 32,
    primary        = 45,  -- Major inter-district highways
    primary_link   = 28,
    secondary      = 36,  -- Regional & district connector roads
    secondary_link = 24,
    tertiary       = 28,  -- Upazila / town roads
    tertiary_link  = 20,
    unclassified   = 22,
    residential    = 18,  -- Dense urban/neighborhood lanes
    living_street  = 12,
    service        = 14,
  }

  -- Bangladesh river ferries (Paturia-Daulatdia, Chandpur, etc.)
  profile.speeds.route = {
    ferry = 8,
  }

  -- Slightly higher turn penalty to prefer smoother highway corridors over zig-zagging side streets
  profile.turn_penalty = 9.0
  profile.u_turn_penalty = 25.0

  return profile
end

process_node = car.process_node
process_way = car.process_way
process_turn = car.process_turn

return {
  setup = setup,
  process_way = process_way,
  process_node = process_node,
  process_turn = process_turn,
}
