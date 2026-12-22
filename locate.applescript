on run argv
    set targetPID to item 1 of argv
    set targetName to item 2 of argv
    tell application "Activity Monitor" to activate
    tell application "System Events" to tell process "Activity Monitor"
        repeat 30 times
            if exists text field 1 of group 2 of toolbar 1 of window 1 then exit repeat
            delay 0.1
        end repeat
        tell window 1
            set query to text field 1 of group 2 of toolbar 1
            set grid to outline 1 of scroll area 1 of group 1
            set headers to name of buttons of group 1 of grid
            set pidIndex to 0
            repeat with i from 1 to count of headers
                if item i of headers is "PID" then set pidIndex to i
            end repeat
            if pidIndex is 0 then error "Show PID in Activity Monitor"
            set value of query to targetName
            perform action "AXConfirm" of query
            delay 0.45
            repeat with attempt from 1 to 6
                if attempt is 3 then
                    tell application "System Events" to tell process "Activity Monitor"
                        set allItem to menu item "All Processes" of menu 1 of menu bar item "View" of menu bar 1
                        if exists allItem then click allItem
                    end tell
                    set value of query to targetName
                    perform action "AXConfirm" of query
                    delay 0.45
                end if
                tell grid
                    set matches to (rows whose value of text field pidIndex is targetPID)
                    if (count of matches) is 1 then
                        set hit to item 1 of matches
                        if (value of text field pidIndex of hit as text) is targetPID then
                            select hit
                            set picked to (rows whose selected is true)
                            if (count of picked) is 1 and (value of text field pidIndex of item 1 of picked as text) is targetPID then return targetPID
                        end if
                    end if
                end tell
                delay 0.2
            end repeat
            error "PID not visible"
        end tell
    end tell
end run
