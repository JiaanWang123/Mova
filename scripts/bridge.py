"""Build a minimal XPC adapter from the locally pinned MIT dependency."""
from pathlib import Path
import re, sys
src, dest = map(Path, sys.argv[1:])
adapter = (src/'WallpaperExtensionConfig.swift').read_text().split('        handler.connectionPID')[0]
adapter += """        connection.exportedObject = handler
        handler.agentProxy = connection.remoteObjectProxy as? (any WallpaperExtensionProxyXPCProtocol)
        SettingsPush.register(handler)
        connection.invalidationHandler = { [weak handler] in
            if let handler { SettingsPush.unregister(handler) }
        }
        connection.resume()
        return true
    }
}
extension WallpaperXPCHandler {
"""
for line in (src/'WallpaperXPCHandler.swift').read_text().splitlines():
    if not re.match(r'    func (addChoice|removeChoice|selectedChoices|invokeContext|isChoice|download|pauseDownload|cancelDownload|resumeDownload|removeDownload|migrate|skipShuffled|canSkip|handleDebug|handleNotification)', line):
        continue
    if 'NSNumber?' in line: body = 'reply(true, nil)'
    elif 'Bool,' in line: body = 'reply(false, nil)'
    elif 'Any?, (any Error)' in line: body = 'reply(nil, nil)'
    else: body = 'reply(nil)'
    if '-> Any?' in line: body += '; return nil'
    adapter += line + ' ' + body + ' }\n'
remap = "func remapToRealXPC("
adapter += "}\n" + remap + (src/"SettingsProvider.swift").read_text().split("private " + remap)[1]
(dest/'Adapter.swift').write_text(adapter)
