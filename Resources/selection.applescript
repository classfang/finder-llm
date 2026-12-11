tell application id "com.apple.finder"
    if not frontmost or (count of Finder windows) is 0 then return ""
    set win to front Finder window
    set chosen to selection
    if (count of chosen) is not 1 then return ""
    set targetPath to POSIX path of ((item 1 of chosen) as alias)
    set {x1, y1, x2, y2} to bounds of win
    return (x1 as text) & linefeed & y1 & linefeed & x2 & linefeed & y2 & linefeed & targetPath
end tell
