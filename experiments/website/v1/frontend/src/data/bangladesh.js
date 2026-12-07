// Map projection shared by the map data (data/bangladeshGeo.js, built by scripts/build_map_data.py),
// the road network (data/network.js) and the animation. Longitude/latitude -> SVG units.
// Keep these four numbers identical to scripts/build_map_data.py.
export const VIEW = { width: 460, height: 640 }

const LON0 = 87.8
const LAT0 = 26.85
const KX = 92
const KY = 100

export const project = ([lon, lat]) => [(lon - LON0) * KX, (LAT0 - lat) * KY]
