import plistlib, sys
from pathlib import Path
app, ext, temp, host = map(Path, sys.argv[1:])
for folder, name, bundle, kind in [(app,"Mova","local.mova.studio","APPL"),(host,"MovaProvider","local.mova.app","APPL"),(ext,"MovaWallpaper","local.mova.app.wallpaper","XPC!")]:
    info = dict(CFBundleExecutable=name, CFBundleName=name, CFBundleDisplayName="Mova",
                CFBundleIdentifier=bundle, CFBundlePackageType=kind, CFBundleVersion="3",
                CFBundleShortVersionString="0.3", LSMinimumSystemVersion="26.0")
    if folder == ext:
        info["EXAppExtensionAttributes"] = dict(EXExtensionPointIdentifier="com.apple.wallpaper")
    elif folder == host:
        info.update(LSUIElement=True,CFBundleDisplayName="Mova Provider")
    else:
        info.update(NSPrincipalClass="NSApplication",CFBundleIconFile="Mova")
    (folder/"Info.plist").write_bytes(plistlib.dumps(info))
(temp/"sandbox.plist").write_bytes(plistlib.dumps({"com.apple.security.app-sandbox": True}))
