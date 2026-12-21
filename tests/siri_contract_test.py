"""Source/package contract checks, not an iOS/Siri runtime test."""
import re
import plistlib
from pathlib import Path

root = Path(__file__).resolve().parents[1]
app = root / "GolfCaddy"
intents = (app / "Intents/GolfSiriIntents.swift").read_text()
manager = (app / "Services/GolfCaddyManager.swift").read_text()
store = (app / "Services/KeychainStore.swift").read_text()
ui = (app / "Views/ContentView.swift").read_text()
plist = plistlib.loads((app / "Resources/Info.plist").read_bytes())
assert plist["CFBundleDisplayName"] == "GolfCaddy"
assert plist["CFBundleDevelopmentRegion"] == "es"
assert "es" in plist["CFBundleLocalizations"]
assert "Golf Caddy" in [x["INAlternativeAppName"] for x in plist["INAlternativeAppNames"]]
assert "location" in plist["UIBackgroundModes"]
assert "NSSiriUsageDescription" in plist
assert "NSLocationAlwaysAndWhenInUseUsageDescription" in plist
all_intents = re.findall(r"struct (\w+): AppIntent \{", intents)
assert set(all_intents) == {"StartGolfMeasurementIntent", "StopGolfMeasurementIntent", "AddGolfShotIntent",
    "AddFairwayOrRoughShotIntent", "CloseGolfHoleIntent", "CancelGolfMeasurementIntent", "GolfMeasurementStatusIntent"}
assert intents.count("openAppWhenRun: Bool { false }") == len(all_intents)
assert intents.count("authenticationPolicy: IntentAuthenticationPolicy { .alwaysAllowed }") == len(all_intents)
phrases = [p for block in re.findall(r"phrases: \[(.*?)\]", intents, re.S) for p in re.findall(r'"([^"]+)"', block)]
assert len(phrases) == len(set(phrases)) == 36
assert all(r"\(.applicationName)" in p for p in phrases)
for phrase in ["Inicia medición en", "Marca salida en", "Empieza medición de golpe en", "Para medición en",
               "Detén medición en", "Marca bola en", "Añade golpe en", "Registra golpe en", "Apunta golpe en",
               "Cierra hoyo en", "Termina hoyo en", "Siguiente hoyo en"]:
    assert phrase + r" \(.applicationName)" in phrases
for phrase in re.findall(r'siriCommand\("[^"]+", "([^"]+)"(?:, "([^"]+)")?\)', ui):
    for item in filter(None, phrase):
        assert item.replace("GolfCaddy", r"\(.applicationName)") in phrases
assert "GolfCaddyShortcuts.updateAppShortcutParameters()" in (app / "App/GolfCaddyApp.swift").read_text()
assert "GolfCaddyShortcuts.updateAppShortcutParameters()" in ui
save = store.split("static func save(")[1].split("static func migrateForBackgroundAccess")[0]
migration = store.split("static func migrateForBackgroundAccess")[1].split("static func load")[0]
assert "SecItemUpdate" in save and "SecItemAdd" in save and "SecItemDelete" not in save
assert "SecItemUpdate" in migration and "SecItemDelete" not in migration
assert "kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly" in save and "kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly" in migration
assert 'guard UIApplication.shared.applicationState == .active else { return }' in manager
prep = manager.split("func prepareSiriForRound()")[1].split("func stopSiriPreparation()")[0]
assert "round.isActive" in prep and ".authorizedAlways" in prep and "preciseLocationEnabled" in prep
assert "locationManager.startUpdatingLocation()" in prep and "gpsStartAnchor =" not in prep
assert "if !isSiriReady { locationManager.stopUpdatingLocation() }" in manager
assert "captureStablePoint(id: id, arrival: false)" in manager and "captureStablePoint(id: id, arrival: true)" in manager
assert "CODE_SIGNING_ALLOWED: \"NO\"" in (root / "project.yml").read_text()
print("Siri source contract: seven intents, six shortcuts, 36 Spanish phrases, aliases, background/Keychain policy, GPS preparation, plist and unsigned build: OK")
