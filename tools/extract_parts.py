import pathlib

root = pathlib.Path(__file__).resolve().parent.parent / "lib" / "screens"

# main_screen chat handlers
ms_path = root / "main_screen.dart"
ms = ms_path.read_text(encoding="utf-8").splitlines()
chunk = "\n".join(ms[1349:1876])
(root / "main_screen_chat.part.dart").write_text(
    "part of 'main_screen.dart';\n\n"
    "extension _MainScreenChatHandlers on _MainScreenState {\n"
    + chunk
    + "\n}\n",
    encoding="utf-8",
)
ms_path.write_text("\n".join(ms[:1349] + ms[1876:]), encoding="utf-8")
print("main_screen_chat.part.dart", len(ms) - (1876 - 1349))

# map telemetry
mp_path = root / "map_screen.dart"
mp = mp_path.read_text(encoding="utf-8").splitlines()
chunk2 = "\n".join(mp[1870:2397])
(root / "map_telemetry.part.dart").write_text(
    "part of 'map_screen.dart';\n\n"
    "extension _MapScreenTelemetry on _MapScreenState {\n"
    + chunk2
    + "\n}\n",
    encoding="utf-8",
)
mp_path.write_text("\n".join(mp[:1870] + mp[2397:]), encoding="utf-8")
print("map_telemetry.part.dart", len(mp) - (2397 - 1870))
