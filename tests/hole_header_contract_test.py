"""Portable source contract for the tee card and the putter-only UI change."""
from pathlib import Path

app = Path(__file__).resolve().parents[1] / "GolfCaddy"
ui = (app / "Views/ContentView.swift").read_text()
model = (app / "Models/GolfModels.swift").read_text()
manager = (app / "Services/GolfCaddyManager.swift").read_text()
header = ui.split("private var holeHeaderCard: some View {",1)[1].split("private func hcpPointsForHole",1)[0]
assert 'Text("Par \\(meta.par)")' in header
assert 'Text(meta.distanceLabel)' in header
assert 'font(.system(.title2, design: .rounded).weight(.bold))' in header
assert 'font(.system(.title, design: .rounded).weight(.bold))' in header
assert 'meta.stroke_index' in header and 'meta.strokes_received' in header
assert 'caddy.selectHole(caddy.currentHoleNumber - 1)' in header
assert 'caddy.selectHole(caddy.currentHoleNumber + 1)' in header
assert 'distance_m > 0 ? "\\(distance_m) m" : "— m"' in model
assert 'case putt = "Putt"' in model and 'return .putt' in model
assert 'ForEach(GolfClub.allCases.filter { $0 != .putt })' in ui
assert 'if usedClub != .putt {\n            self.selectedClub = usedClub' in manager
assert 'club: usedClub.rawValue' in manager
assert 'closeHolePutts = recordedPuttsCount > 0 ? recordedPuttsCount : 2' in ui
assert 'holeShots.filter { $0.club == GolfClub.putt.rawValue }.count' in manager
print("iOS hole header source contract: larger Par and distance, HCP, no placeholder metres, 13 visible clubs, legacy/voice putts and closing counter: OK")
